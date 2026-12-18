import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — conditional processing & references

  `PassesConditionalProcessing` = `requiredFeatures ∧ requiredExtensions ∧ systemLanguage`
  (each `true` when absent, `false` when present but empty). `MatchesSystemLanguage` accepts an
  exact (case-insensitive) match or a requested *prefix* followed by `-` (`en` ⊑ `en-US`).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgService

/-- Attribute state: absent, or a list of whitespace/comma separated tokens. -/
def testAttr (supported : String → Bool) : Option (List String) → Bool
  | none => true
  | some [] => false
  | some toks => toks.all supported

def passes (f e l : Bool) : Bool := f && e && l

/-- `switch`-free elements render iff all three conditional attributes pass. -/
theorem conditional_is_conjunction (f e l : Bool) : passes f e l = true ↔ f = true ∧ e = true ∧ l = true := by
  cases f <;> cases e <;> cases l <;> simp [passes]

theorem absent_attribute_passes (sup : String → Bool) : testAttr sup none = true := rfl

/-- An empty `requiredFeatures=""` (or extensions / language) evaluates to false (SVG 1.1 §5.8.5). -/
theorem empty_attribute_fails (sup : String → Bool) : testAttr sup (some []) = false := rfl

/-- `requiredExtensions` with no registered extensions fails for every non-empty list. -/
theorem no_extensions_registered_fails (toks : List String) (h : toks ≠ []) :
    testAttr (fun _ => false) (some toks) = false := by
  cases toks with
  | nil => exact absurd rfl h
  | cons t ts => simp [testAttr]

/-- Language matching on lower-cased tags (`systemLanguageTag` vs requested). -/
def matchesLanguage (sys req : List Char) : Bool :=
  !req.isEmpty && (sys == req || (req.length < sys.length && sys.take req.length == req && sys[req.length]? == some '-'))

theorem language_exact (t : List Char) (h : t ≠ []) : matchesLanguage t t = true := by
  cases t with
  | nil => exact absurd rfl h
  | cons c cs => simp [matchesLanguage]

/-- Prefix rule: `en` matches `en-us`, `en` does not match `eng`. -/
theorem language_prefix_rule :
    matchesLanguage "en-us".toList "en".toList = true ∧ matchesLanguage "eng".toList "en".toList = false := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  [ ⟨``conditional_is_conjunction, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L51-L57", ["struct.ConditionalProcessing", "struct.ConditionalProcessingOverview"],
      "Conditional processing is the conjunction of the three test attributes."⟩,
    ⟨``absent_attribute_passes, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L480-L486", ["struct.ConditionalProcessingRequiredFeaturesAttribute", "attribute.requiredFeatures"],
      "An absent test attribute evaluates to true."⟩,
    ⟨``empty_attribute_fails, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L480-L496", ["struct.ConditionalProcessingRequiredExtensionsAttribute", "attribute.requiredExtensions"],
      "An empty test attribute evaluates to false."⟩,
    ⟨``no_extensions_registered_fails, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L509-L538", ["struct.ConditionalProcessingRequiredExtensionsAttribute"],
      "With no supported extensions any requiredExtensions list fails."⟩,
    ⟨``language_exact, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L67-L84", ["struct.ConditionalProcessingSystemLanguageAttribute", "attribute.systemLanguage"],
      "A language tag matches itself."⟩,
    ⟨``language_prefix_rule, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L67-L84", ["struct.ConditionalProcessingSystemLanguageAttribute"],
      "A requested language matches system tags it prefixes up to a hyphen only."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgService
