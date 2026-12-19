import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.cs — `direction` / `unicode-bidi` resolution.

  `ResolveDirection`: a declared `direction` wins (`rtl` → RTL, anything else → LTR); otherwise
  an RTL writing mode decides. `ResolveUnicodeBidi`: undeclared → `Normal`.
  `NeedsVisualOrdering`: empty text never; override/plaintext modes, mixed strong directions or
  explicit controls always.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiDirectionResolution

inductive Direction | ltr | rtl
  deriving DecidableEq, Repr

inductive BidiMode | normal | embed | isolate | bidiOverride | isolateOverride | plaintext
  deriving DecidableEq, Repr

/-- `declared = some isRtlKeyword` when `direction` is declared. -/
def resolveDirection (declared : Option Bool) (rtlWritingMode : Bool) : Direction :=
  match declared with
  | some isRtl => if isRtl then .rtl else .ltr
  | none => if rtlWritingMode then .rtl else .ltr

def resolveUnicodeBidi (declared : Option BidiMode) : BidiMode := declared.getD .normal

def needsVisualOrdering (textEmpty : Bool) (mode : BidiMode) (mixed controls : Bool) : Bool :=
  if textEmpty then false
  else (mode == .bidiOverride || mode == .isolateOverride || mode == .plaintext) || mixed || controls

theorem declared_direction_overrides_writing_mode (isRtl w1 w2 : Bool) :
    resolveDirection (some isRtl) w1 = resolveDirection (some isRtl) w2 := rfl

theorem undeclared_follows_writing_mode : resolveDirection none true = .rtl ∧ resolveDirection none false = .ltr :=
  ⟨rfl, rfl⟩

theorem undeclared_unicode_bidi_normal : resolveUnicodeBidi none = .normal := rfl

theorem empty_text_never_reordered (m : BidiMode) (a b : Bool) : needsVisualOrdering true m a b = false := rfl

theorem override_always_reordered (a b : Bool) : needsVisualOrdering false .bidiOverride a b = true := by
  simp [needsVisualOrdering]

theorem plain_ltr_text_not_reordered : needsVisualOrdering false .normal false false = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  [
    ⟨``declared_direction_overrides_writing_mode, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.cs", "L124-L137", ["property.direction"],
      "A declared direction takes precedence over writing-mode."⟩,
    ⟨``undeclared_follows_writing_mode, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.cs", "L124-L137",
      ["property.direction", "text.SettingInlineProgressionDirection", "text.SettingInlineProgressionDirection#1"],
      "Without direction, writing-mode decides the inline direction."⟩,
    ⟨``undeclared_unicode_bidi_normal, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.cs", "L139-L148", ["property.unicode-bidi"],
      "unicode-bidi defaults to normal."⟩,
    ⟨``empty_text_never_reordered, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.cs", "L150-L161", ["text.RelationshipWithBiDirectionality"],
      "Empty text needs no visual reordering."⟩,
    ⟨``override_always_reordered, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.cs", "L150-L161", ["property.unicode-bidi"],
      "bidi-override text is always visually reordered."⟩,
    ⟨``plain_ltr_text_not_reordered, .perf, s, "src/Svg.SceneGraph/SvgTextBidiResolver.cs", "L150-L161", ["text.RelationshipWithBiDirectionality"],
      "Plain unidirectional text skips the bidi reordering pass."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiDirectionResolution
