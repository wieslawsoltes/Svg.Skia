import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.Part01.cs — conditional processing and element kinds

  `requiredFeatures` and `systemLanguage` follow SVG 1.1 §5.8.4-§5.8.5: a missing attribute is
  true, an empty one is false; every feature must be supported; a language matches when it is
  equal to the user language or is a prefix of it followed by `-` (case-insensitive).
  `PassesConditionalProcessing` combines the three tests unless they are ignored.
  `IsContainerElement` / `IsKnownElement` classify element kinds.

  Strings are character lists; attribute splitting yields the token list.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceConditionalProcessing

/-! ## HasRequiredFeatures (L19-L46) -/

/-- `attr = none`: attribute missing; `some (raw, tokens)`: its value and its tokens. -/
def hasRequiredFeatures (supported : String → Bool) : Option (String × List String) → Bool
  | none => true
  | some (raw, tokens) => if raw = "" then false else if tokens = [] then false else tokens.all supported

theorem features_missing_true (s : String → Bool) : hasRequiredFeatures s none = true := rfl

theorem features_empty_false (s : String → Bool) (ts : List String) : hasRequiredFeatures s (some ("", ts)) = false := rfl

theorem features_unsupported_false (s : String → Bool) (raw : String) (ts : List String) (t : String)
    (hr : raw ≠ "") (ht : t ∈ ts) (hs : s t = false) : hasRequiredFeatures s (some (raw, ts)) = false := by
  have : ts ≠ [] := List.ne_nil_of_mem ht
  simp only [hasRequiredFeatures, hr, this, ite_false]
  exact List.all_eq_false.mpr ⟨t, ht, by simp [hs]⟩

/-! ## Language tags (L114-L169) -/

def lower (s : List Char) : List Char := s.map Char.toLower

def underscoreToHyphen (s : List Char) : List Char := s.map fun c => if c = '_' then '-' else c

def isBlank (s : List Char) : Bool := s.all Char.isWhitespace

/-- `MatchesSystemLanguage` (L152-L169). -/
def matchesLanguage (sys req : List Char) : Bool :=
  if isBlank req then false
  else
    let r := underscoreToHyphen req
    lower sys == lower r ||
      (decide (r.length < sys.length) && (lower sys).take r.length == lower r && sys[r.length]? == some '-')

theorem language_matches_examples :
    matchesLanguage "en-US".toList "en".toList = true ∧ matchesLanguage "en-US".toList "EN-us".toList = true ∧
    matchesLanguage "en-US".toList "en_US".toList = true ∧ matchesLanguage "en-US".toList "e".toList = false ∧
    matchesLanguage "en-US".toList "en-GB".toList = false ∧ matchesLanguage "en-US".toList "".toList = false := by
  decide

/-- An exact (case-insensitive) match always matches. -/
theorem language_matches_self (s : List Char) (h : isBlank s = false) (hu : '_' ∉ s) : matchesLanguage s s = true := by
  have : underscoreToHyphen s = s := by
    unfold underscoreToHyphen
    conv => rhs; rw [← List.map_id s]
    apply List.map_congr_left
    intro c hc; have : c ≠ '_' := fun e => hu (e ▸ hc); simp [this]
  simp [matchesLanguage, h, this]

/-- `GetSystemLanguageTag` (L144-L150). -/
def systemLanguageTag (name : List Char) : Option (List Char) :=
  if isBlank name then none else some (underscoreToHyphen name)

theorem language_tag_examples :
    systemLanguageTag "".toList = none ∧ systemLanguageTag "en_US".toList = some "en-US".toList := by decide

/-- `TryGetCultureInfo` (L114-L124): unknown culture names give `null`. -/
def tryGetCulture {α : Type} (lookup : String → Option α) (name : String) : Option α := lookup name

theorem culture_unknown {α : Type} (l : String → Option α) (n : String) (h : l n = none) : tryGetCulture l n = none := h

/-- `GetCurrentSystemLanguageTag` (L126-L134): the override wins (even with an invariant,
    blank name); otherwise the installed UI culture, defaulting to `en-US`. -/
def currentLanguageTag (override : Option (List Char)) (installed : List Char) : Option (List Char) :=
  match override with
  | some o => systemLanguageTag o
  | none => some ((systemLanguageTag installed).getD "en-US".toList)

theorem current_tag_default : currentLanguageTag none [] = some "en-US".toList := by decide

theorem current_tag_invariant_override (i : List Char) : currentLanguageTag (some []) i = none := by
  simp [currentLanguageTag, systemLanguageTag, isBlank]

/-! ## HasSystemLanguage (L79-L112) -/

def hasSystemLanguage (sysTag : Option (List Char)) : Option (String × List (List Char)) → Bool
  | none => true
  | some (raw, langs) =>
    if raw = "" then false
    else if langs = [] then false
    else match sysTag with
      | none => false
      | some t => if isBlank t then false else langs.any (matchesLanguage t)

theorem system_language_missing (t : Option (List Char)) : hasSystemLanguage t none = true := rfl

theorem system_language_empty (t : Option (List Char)) (ls : List (List Char)) :
    hasSystemLanguage t (some ("", ls)) = false := rfl

theorem system_language_examples :
    hasSystemLanguage (some "en-US".toList) (some ("fr, en", ["fr".toList, "en".toList])) = true ∧
    hasSystemLanguage (some "en-US".toList) (some ("fr", ["fr".toList])) = false ∧
    hasSystemLanguage none (some ("en", ["en".toList])) = false := by decide

/-! ## PassesConditionalProcessing (L136-L142) -/

def passes (ignFeatures ignExtensions ignLanguage features extensions language : Bool) : Bool :=
  (ignFeatures || features) && (ignExtensions || extensions) && (ignLanguage || language)

theorem passes_all_ignored (f e l : Bool) : passes true true true f e l = true := rfl

theorem passes_needs_each (f e l : Bool) : passes false false false f e l = (f && e && l) := by
  cases f <;> cases e <;> cases l <;> rfl

/-! ## IsContainerElement (L171-L188) and IsKnownElement (L190-L210) -/

inductive El where
  | a | defs | missingGlyph | glyph | g | marker | mask | pattern | svg | switch | symbol
  | circle | ellipse | image | line | path | polyline | polygon | rect | text | use | other
  deriving DecidableEq

def isContainer : El → Bool
  | .a | .defs | .missingGlyph | .glyph | .g | .marker | .mask | .pattern | .svg | .switch | .symbol => true
  | _ => false

def isKnown : El → Bool
  | .a | .circle | .ellipse | .svg | .g | .image | .line | .path | .polyline | .polygon | .rect
  | .switch | .text | .use => true
  | _ => false

theorem container_examples :
    isContainer .g = true ∧ isContainer .pattern = true ∧ isContainer .use = false ∧
    isContainer .rect = false ∧ isContainer .other = false := by decide

theorem known_examples :
    isKnown .use = true ∧ isKnown .text = true ∧ isKnown .marker = false ∧ isKnown .defs = false ∧
    isKnown .other = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  let f := "src/Svg.Model/Services/SvgService.Part01.cs"
  [ ⟨``features_missing_true, .impl, s, f, "L19-L46", ["struct.ConditionalProcessingRequiredFeaturesAttribute"], "Missing requiredFeatures is true."⟩,
    ⟨``features_empty_false, .impl, s, f, "L19-L46", ["struct.ConditionalProcessingRequiredFeaturesAttribute"], "Empty requiredFeatures is false."⟩,
    ⟨``features_unsupported_false, .impl, s, f, "L19-L46", ["struct.ConditionalProcessingRequiredFeaturesAttribute"], "Any unsupported feature fails."⟩,
    ⟨``system_language_missing, .impl, s, f, "L79-L112", ["struct.ConditionalProcessingSystemLanguageAttribute"], "Missing systemLanguage is true."⟩,
    ⟨``system_language_empty, .impl, s, f, "L79-L112", ["struct.ConditionalProcessingSystemLanguageAttribute"], "Empty systemLanguage is false."⟩,
    ⟨``system_language_examples, .impl, s, f, "L79-L112", ["struct.ConditionalProcessingSystemLanguageAttribute"], "Any listed language may match."⟩,
    ⟨``culture_unknown, .impl, s, f, "L114-L124", ["struct.ConditionalProcessingSystemLanguageAttribute"], "Unknown cultures are null."⟩,
    ⟨``current_tag_default, .impl, s, f, "L126-L134", ["struct.ConditionalProcessingSystemLanguageAttribute"], "The default language is en-US."⟩,
    ⟨``current_tag_invariant_override, .impl, s, f, "L126-L134", ["struct.ConditionalProcessingSystemLanguageAttribute"], "An invariant override has no tag."⟩,
    ⟨``passes_all_ignored, .impl, s, f, "L136-L142", ["struct.ConditionalProcessing"], "Ignored tests always pass."⟩,
    ⟨``passes_needs_each, .impl, s, f, "L136-L142", ["struct.ConditionalProcessing"], "All three tests must pass."⟩,
    ⟨``language_tag_examples, .impl, s, f, "L144-L150", ["struct.ConditionalProcessingSystemLanguageAttribute"], "Culture names become hyphenated tags."⟩,
    ⟨``language_matches_examples, .impl, s, f, "L152-L169", ["struct.ConditionalProcessingSystemLanguageAttribute"], "Prefix matches need a hyphen."⟩,
    ⟨``language_matches_self, .impl, s, f, "L152-L169", ["struct.ConditionalProcessingSystemLanguageAttribute"], "A language matches itself."⟩,
    ⟨``container_examples, .impl, s, f, "L171-L188", ["struct.Groups"], "Container element kinds."⟩,
    ⟨``known_examples, .impl, s, f, "L190-L210", ["struct.Groups"], "Known element kinds."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceConditionalProcessing
