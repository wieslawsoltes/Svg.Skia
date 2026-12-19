import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgOrientConverter.cs, src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs, Part44.cs — angle unit case

  SVG 1.1 §4.2 (types.BasicDataTypes#1): an `<angle>` in a style sheet or a `style` attribute
  follows CSS2, where the unit identifiers are case-insensitive (`~"deg" | ~"grad" | ~"rad"`). In an
  attribute they are lower-case only (types.BasicDataTypes#4). `TryParseAngle(text, ignoreUnitCase)`
  matches units with `OrdinalIgnoreCase` when asked. The text compiler asks for it only when the
  winning `glyph-orientation-vertical` value is a CSS declaration (`GetInheritedTextAttribute` with
  `fromStyleSheet`). Marker `orient`, an attribute, keeps the lower-case rule; Chrome rejects
  `orient="45DEG"` as well. The model reads the text reversed, so suffix dispatch is a prefix match.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgAngleUnitCase

inductive Unit | none | deg | grad | rad | turn
  deriving DecidableEq, Repr

/-- Suffix dispatch on the reversed text (`grad` tested before `rad`). -/
def dispatchRev : List Char → Unit
  | 'd' :: 'a' :: 'r' :: 'g' :: _ => .grad
  | 'g' :: 'e' :: 'd' :: _ => .deg
  | 'd' :: 'a' :: 'r' :: _ => .rad
  | 'n' :: 'r' :: 'u' :: 't' :: _ => .turn
  | _ => .none

/-- `TryParseAngle(text, ignoreUnitCase)`: `OrdinalIgnoreCase` folds case before the suffix test. -/
def unitOf (ignoreUnitCase : Bool) (s : List Char) : Unit :=
  dispatchRev (if ignoreUnitCase then s.reverse.map Char.toLower else s.reverse)

/-- Where the winning value came from. -/
inductive Origin | styleSheet | presentationAttribute
  deriving DecidableEq

/-- `GetVerticalGlyphRotationDegrees`: CSS declarations parse units case-insensitively. -/
def glyphOrientationUnit (o : Origin) (s : List Char) : Unit := unitOf (o == .styleSheet) s

theorem css_upper_deg : glyphOrientationUnit .styleSheet ['9', '0', 'D', 'E', 'G'] = .deg := by decide
theorem css_mixed_grad : glyphOrientationUnit .styleSheet ['1', '0', '0', 'G', 'r', 'a', 'd'] = .grad := by decide
theorem css_upper_rad : glyphOrientationUnit .styleSheet ['1', 'R', 'A', 'D'] = .rad := by decide

/-- Presentation attributes keep the lower-case rule: `90DEG` has no recognised unit. -/
theorem attribute_upper_not_recognised : glyphOrientationUnit .presentationAttribute ['9', '0', 'D', 'E', 'G'] = .none := by decide

/-- Lower-case units are recognised from either origin. -/
theorem lower_case_both_origins :
    glyphOrientationUnit .styleSheet ['9', '0', 'd', 'e', 'g'] = .deg ∧
    glyphOrientationUnit .presentationAttribute ['9', '0', 'd', 'e', 'g'] = .deg := by decide

/-- Case folding never turns a lower-case match into a different unit. -/
theorem fold_agrees_on_lower (s : List Char) (h : s.map Char.toLower = s) : unitOf true s = unitOf false s := by
  simp only [unitOf, ite_true, Bool.false_eq_true, ite_false, List.map_reverse, h]

/-- Unit scale to degrees (radians symbolic): the same in both modes once the unit is known. -/
def scaleNum : Unit → Nat × Nat
  | .grad => (9, 10) | .turn => (360, 1) | _ => (1, 1)

theorem upper_grad_scales_like_lower :
    scaleNum (unitOf true ['1', '0', '0', 'G', 'R', 'A', 'D']) = scaleNum (unitOf false ['1', '0', '0', 'g', 'r', 'a', 'd']) := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Painting"
  let f := "src/Svg.Custom/Painting/SvgOrientConverter.cs"
  let t := "Svg.SceneGraph/SvgSceneTextCompiler"
  let r := ["types.BasicDataTypes#1", "types.BasicDataTypes"]
  [ ⟨``css_upper_deg, .impl, s, f, "L53-L88", r, "With ignoreUnitCase, DEG is recognised as degrees."⟩,
    ⟨``css_mixed_grad, .impl, s, f, "L53-L88", r, "With ignoreUnitCase, Grad is recognised as gradians."⟩,
    ⟨``css_upper_rad, .impl, s, f, "L53-L88", r, "With ignoreUnitCase, RAD is recognised as radians."⟩,
    ⟨``fold_agrees_on_lower, .impl, s, f, "L43-L88", r, "Case folding agrees with the strict parser on lower-case text."⟩,
    ⟨``upper_grad_scales_like_lower, .impl, s, f, "L53-L88", r, "An upper-case unit scales like its lower-case form."⟩,
    ⟨``attribute_upper_not_recognised, .impl, t, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs", "L21-L43",
      ["types.BasicDataTypes#4", "types.BasicDataTypes#1"], "Presentation-attribute glyph-orientation keeps lower-case units."⟩,
    ⟨``lower_case_both_origins, .impl, t, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part44.cs", "L307-L340", r,
      "GetInheritedTextAttribute reports whether the winning value is a CSS declaration."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgAngleUnitCase
