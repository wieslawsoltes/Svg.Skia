import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PaintingService.Part02.cs — text paint, language and font size

  `SetPaintText` fills the text paint: inherited language (`xml:lang` before `lang`, `_` to `-`),
  CSS OpenType properties only when some ancestor declares them (`initial`/default values are
  dropped, `inherit`/`unset` look further up), SVG 1.1 `kerning` lengths disable auto kerning
  (§10.11), text alignment from `text-anchor` and direction (ignored for vertical text), and the
  resolved font size: absolute lengths as they are, `%`/`em` relative to the parent font size,
  `ex` as half an `em`, 12 at the root (§10.10 font-size).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingTextPaint

def lower (s : List Char) : List Char := s.map Char.toLower

def blank (s : List Char) : Bool := s.all Char.isWhitespace

/-! ## IsVerticalWritingModeValue (L12-L19), ToFontStyleSlant (L31-L39) -/

def verticalWritingMode (v : List Char) : Bool :=
  lower v == "tb".toList || lower v == "tb-rl".toList || lower v == "vertical-rl".toList || lower v == "vertical-lr".toList

theorem vertical_writing_mode_examples :
    verticalWritingMode "TB-RL".toList = true ∧ verticalWritingMode "vertical-lr".toList = true ∧
    verticalWritingMode "lr-tb".toList = false := by decide

inductive Style where
  | normal | italic | oblique | inherit
  deriving DecidableEq

inductive Slant where
  | upright | italic | oblique
  deriving DecidableEq

def toSlant : Style → Slant
  | .oblique => .oblique
  | .italic => .italic
  | _ => .upright

theorem slant_map : toSlant .italic = .italic ∧ toSlant .oblique = .oblique ∧ toSlant .inherit = .upright := ⟨rfl, rfl, rfl⟩

/-! ## Language (L123-L165) -/

/-- `TryGetTextLanguage`: non-blank `xml:lang`, then `lang`, then a namespaced `…:lang`. -/
def ownLanguage (xmlLang lang nsLang : Option (List Char)) : Option (List Char) :=
  match xmlLang.filter (!blank ·), lang.filter (!blank ·), nsLang.filter (!blank ·) with
  | some l, _, _ => some l
  | none, some l, _ => some l
  | none, none, l => l

theorem xml_lang_wins (a b : List Char) (c : Option (List Char)) (h : blank a = false) :
    ownLanguage (some a) (some b) c = some a := by
  have : Option.filter (fun x => !blank x) (some a) = some a := by simp [Option.filter, h]
  simp only [ownLanguage, this]

theorem blank_xml_lang_skipped : ownLanguage (some " ".toList) (some "fr".toList) none = some "fr".toList := by decide

def hyphenate (s : List Char) : List Char := s.map fun c => if c = '_' then '-' else c

/-- `ResolveInheritedTextLanguage`: the nearest element with a language (trim omitted). -/
def inheritedLanguage : List (Option (List Char)) → Option (List Char)
  | [] => none
  | some l :: _ => some (hyphenate l)
  | none :: rest => inheritedLanguage rest

theorem inherited_language_examples :
    inheritedLanguage [none, some "en_GB".toList] = some "en-GB".toList ∧ inheritedLanguage [none, none] = none := by
  decide

/-! ## OpenType paint properties (L199-L248) -/

def hasOpenTypeProperty (mayHave : Bool) (flags : List Bool) : Bool := mayHave && flags.any id

theorem open_type_requires_declarations (fs : List Bool) : hasOpenTypeProperty false fs = false := rfl

/-- `ResolveInheritedTextPaintProperty`: walk own cascaded values up the ancestors. -/
def inheritedPaintProperty (dflt : List Char) : List (Option (List Char)) → Option (List Char)
  | [] => none
  | none :: rest => inheritedPaintProperty dflt rest
  | some v :: rest =>
    if blank v || lower v == "inherit".toList || lower v == "unset".toList then inheritedPaintProperty dflt rest
    else if lower v == "initial".toList || lower v == lower dflt then none
    else some v

theorem paint_property_examples :
    inheritedPaintProperty "normal".toList [some "inherit".toList, some "\"liga\" 0".toList] = some "\"liga\" 0".toList ∧
    inheritedPaintProperty "auto".toList [some "AUTO".toList, some "none".toList] = none ∧
    inheritedPaintProperty "auto".toList [some "initial".toList] = none := by decide

/-! ## SetPaintText (L60-L121) -/

structure TextPaint where
  features : Option (List Char)
  kerning : Option (List Char)
  ligatures : Option (List Char)
  alignRight : Bool
  deriving DecidableEq

/-- `alignRight` stands for start-anchored right-to-left text (end-anchored LTR is symmetric). -/
def setPaintText (openType : Bool) (features kerning ligatures : Option (List Char)) (svgKerningLength : Bool)
    (vertical rtl : Bool) : TextPaint :=
  let (f, k, l) := if openType then (features, kerning, ligatures) else (none, none, none)
  let k := if k.isNone && svgKerningLength then some "none".toList else k
  ⟨f, k, l, if vertical then false else rtl⟩

theorem paint_text_no_open_type (f k l : Option (List Char)) (v r : Bool) :
    (setPaintText false f k l false v r).features = none ∧ (setPaintText false f k l false v r).kerning = none := by
  simp [setPaintText]

theorem paint_text_svg_kerning (f l : Option (List Char)) (o v r : Bool) :
    (setPaintText o f none l true v r).kerning = some "none".toList := by
  cases o <;> simp [setPaintText]

theorem paint_text_css_kerning_wins (f l : Option (List Char)) (k : List Char) (v r : Bool) :
    (setPaintText true f (some k) l true v r).kerning = some k := by simp [setPaintText]

theorem paint_text_vertical_ignores_direction (o : Bool) (f k l : Option (List Char)) (sk : Bool) :
    (setPaintText o f k l sk true true).alignRight = false := by simp [setPaintText]

/-! ## Font size (L253-L344) -/

inductive Size where
  | absolute (v : Rat)
  | percent (v : Rat)
  | em (v : Rat)
  | ex (v : Rat)

/-- `ResolveFontSize` over the ancestor chain (element first); `none` when no font-size is
    specified. Deeper than 256 levels, or past the root, the size is 12. -/
def fontSize : Nat → List (Option Size) → Rat
  | _, [] => 12
  | depth, s :: parents =>
    if depth > 256 then 12
    else match s with
      | none => fontSize (depth + 1) parents
      | some (.absolute v) => v
      | some (.percent v) => fontSize (depth + 1) parents * v / 100
      | some (.em v) => fontSize (depth + 1) parents * v
      | some (.ex v) => fontSize (depth + 1) parents * (1 / 2) * v
termination_by _ l => l.length

theorem font_size_root_default : fontSize 0 [none] = 12 ∧ fontSize 0 [] = 12 := by
  simp [fontSize]

theorem font_size_relative :
    fontSize 0 [some (.percent 150), some (.absolute 20)] = 30 ∧ fontSize 0 [some (.em 2), none, some (.absolute 10)] = 20 ∧
    fontSize 0 [some (.ex 1), some (.absolute 10)] = 5 := by
  simp [fontSize]; decide +kernel

/-- `ResolveParentFontSize`: the parent's size, 12 without a parent. -/
def parentFontSize (depth : Nat) (parents : List (Option Size)) : Rat := fontSize (depth + 1) parents

theorem parent_font_size_none (d : Nat) : parentFontSize d [] = 12 := by simp [parentFontSize, fontSize]

theorem font_size_depth_cutoff (s : Option Size) (rest : List (Option Size)) : fontSize 257 (s :: rest) = 12 := by
  rw [fontSize.eq_def]; simp

/-- `TryParseFontSizeUnit`: blank values fail; parsed values are cached (the cache is cleared
    once it exceeds 512 entries). -/
def parseFontSize {α : Type} (parse : List Char → Option α) (cache : List (List Char × α)) (v : List Char) :
    Option α × List (List Char × α) :=
  if blank v then (none, cache)
  else match cache.lookup v with
    | some u => (some u, cache)
    | none =>
      match parse v with
      | none => (none, cache)
      | some u => let c := (v, u) :: cache; (some u, if c.length > 512 then [] else c)

theorem parse_font_size_blank {α : Type} (p : List Char → Option α) (c : List (List Char × α)) :
    parseFontSize p c [] = (none, c) := rfl

theorem parse_font_size_cache_bounded {α : Type} (p : List Char → Option α) (c : List (List Char × α)) (v : List Char)
    (h : c.length ≤ 512) : (parseFontSize p c v).2.length ≤ 512 := by
  unfold parseFontSize
  split
  · exact h
  · split
    · exact h
    · split
      · exact h
      · simp only; split
        · simp
        · simp_all

/-- `TryResolveSpecifiedFontSizeUnit`: the computed `font-size` when it parses. -/
def specifiedFontSize {α : Type} (computed : Option (List Char)) (parse : List Char → Option α) : Option α :=
  computed.bind fun v => if blank v then none else parse v

theorem specified_font_size_missing {α : Type} (p : List Char → Option α) : specifiedFontSize none p = none := rfl

/-- `IsFinite`, with floats seen as finite rationals or the special values. -/
inductive F where
  | finite (v : Rat)
  | nan | posInf | negInf

def isFinite : F → Bool
  | .finite _ => true
  | _ => false

theorem is_finite_examples (v : Rat) :
    isFinite (.finite v) = true ∧ isFinite .nan = false ∧ isFinite .posInf = false := ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  let f := "src/Svg.Model/Services/PaintingService.Part02.cs"
  [ ⟨``vertical_writing_mode_examples, .impl, s, f, "L12-L19", ["property.writing-mode"], "tb and vertical-* are vertical."⟩,
    ⟨``slant_map, .impl, s, f, "L31-L39", ["property.font-style"], "font-style maps to slants."⟩,
    ⟨``paint_text_no_open_type, .impl, s, f, "L60-L121", ["text.SpacingProperties"], "No declarations clear OpenType settings."⟩,
    ⟨``paint_text_svg_kerning, .impl, s, f, "L60-L121", ["text.SpacingProperties"], "kerning lengths disable auto kerning."⟩,
    ⟨``paint_text_css_kerning_wins, .impl, s, f, "L60-L121", ["text.SpacingProperties"], "CSS font-kerning wins."⟩,
    ⟨``paint_text_vertical_ignores_direction, .impl, s, f, "L60-L121", ["property.writing-mode"], "Vertical text ignores direction."⟩,
    ⟨``inherited_language_examples, .impl, s, f, "L123-L134", ["struct.LangSpaceAttrs"], "The nearest language applies."⟩,
    ⟨``xml_lang_wins, .impl, s, f, "L136-L165", ["struct.LangSpaceAttrs"], "xml:lang wins over lang."⟩,
    ⟨``blank_xml_lang_skipped, .impl, s, f, "L136-L165", ["struct.LangSpaceAttrs"], "Blank languages are skipped."⟩,
    ⟨``open_type_requires_declarations, .impl, s, f, "L199-L216", ["text.SpacingProperties"], "OpenType needs declarations."⟩,
    ⟨``paint_property_examples, .impl, s, f, "L218-L248", ["text.SpacingProperties"], "inherit looks up; defaults drop."⟩,
    ⟨``font_size_root_default, .impl, s, f, "L253-L289", ["property.font-size"], "The root font size is 12."⟩,
    ⟨``font_size_relative, .impl, s, f, "L253-L289", ["property.font-size"], "% and em use the parent size."⟩,
    ⟨``font_size_depth_cutoff, .impl, s, f, "L253-L289", ["property.font-size"], "Deep chains stop at 12."⟩,
    ⟨``specified_font_size_missing, .impl, s, f, "L291-L301", ["property.font-size"], "No computed value, no size."⟩,
    ⟨``parse_font_size_blank, .impl, s, f, "L303-L331", ["property.font-size"], "Blank sizes do not parse."⟩,
    ⟨``parse_font_size_cache_bounded, .impl, s, f, "L303-L331", ["property.font-size"], "The size cache stays bounded."⟩,
    ⟨``parent_font_size_none, .impl, s, f, "L333-L341", ["property.font-size"], "Without a parent the size is 12."⟩,
    ⟨``is_finite_examples, .impl, s, f, "L343-L344", ["types.BasicDataTypes"], "NaN and infinities are not finite."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingTextPaint
