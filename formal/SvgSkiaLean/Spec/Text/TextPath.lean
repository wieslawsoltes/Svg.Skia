import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.13 Text on a path (`textPath`)

  The path is conceptually straightened: the glyph at advance position `a` (from the initial
  current text position) has its *midpoint-on-the-path* at distance
  `startOffset + a + advance/2`. Percent `startOffset` values are relative to the total path
  length. Glyphs whose midpoint lies off either end of the path are not rendered.
  `method = align | stretch` (default `align`), `spacing = exact | auto` (default `exact`).
-/

namespace SvgSkiaLean.Spec.Text.TextPath

/-- Resolve `startOffset`: a length, or a percentage of the path length. -/
def resolveStartOffset (pathLength : Rat) (value : Rat) (isPercent : Bool) : Rat :=
  if isPercent then value / 100 * pathLength else value

/-- Midpoint distance along the path of each glyph (advances given in order). -/
def midpoints : Rat → List Rat → List Rat
  | _, [] => []
  | pos, a :: as => (pos + a / 2) :: midpoints (pos + a) as

/-- Rendered iff the midpoint lies on the path `[0, L]`. -/
def glyphRendered (L mid : Rat) : Bool := decide (0 ≤ mid ∧ mid ≤ L)

theorem start_offset_rules (L v : Rat) :
    resolveStartOffset L 0 true = 0 ∧ resolveStartOffset L 100 true = L ∧
    resolveStartOffset L 50 true = L / 2 ∧ resolveStartOffset L v false = v := by
  simp only [resolveStartOffset]; refine ⟨?_, ?_, ?_, ?_⟩ <;> simp <;> grind

/-- Each glyph's midpoint is the start offset plus the preceding advances plus half its own. -/
theorem midpoint_formula (s a b c : Rat) :
    midpoints s [a, b, c] = [s + a / 2, s + a + b / 2, s + a + b + c / 2] := by
  simp [midpoints]

/-- Glyphs that fall off either end are dropped: a 10-unit glyph starting at offset 96 on a
    100-unit path is not rendered; one at offset 90 is. -/
theorem off_path_glyphs :
    (midpoints 96 [10]).map (glyphRendered 100) = [false] ∧
    (midpoints 90 [10]).map (glyphRendered 100) = [true] ∧
    (midpoints (-6) [10]).map (glyphRendered 100) = [false] := by
  simp only [midpoints, List.map_cons, List.map_nil, glyphRendered, List.cons.injEq, and_true]
  refine ⟨?_, ?_, ?_⟩ <;> simp only [decide_eq_true_eq, decide_eq_false_iff_not] <;> grind

/-- `startOffset` shifts every midpoint by the same amount. -/
theorem start_offset_translates (s d : Rat) (as : List Rat) :
    midpoints (s + d) as = (midpoints s as).map (· + d) := by
  induction as generalizing s with
  | nil => rfl
  | cons a as ih =>
    simp only [midpoints, List.map_cons]
    rw [show s + d + a = (s + a) + d by grind, ih]
    congr 1; grind

/-- `SVGTextPathElement` method / spacing constants and defaults. -/
def methodTypes : List (String × Nat) := [("align", 1), ("stretch", 2)]
def spacingTypes : List (String × Nat) := [("auto", 1), ("exact", 2)]
def defaultMethod : String := "align"
def defaultSpacing : String := "exact"

theorem text_path_constants :
    methodTypes.lookup defaultMethod = some 1 ∧ spacingTypes.lookup defaultSpacing = some 2 := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#TextPathElement"
  let ids := ["text.TextPathElement", "element.textPath", "text.InterfaceSVGTextPathElement"]
  [ ⟨``start_offset_rules, .spec, s, a, "-", ids ++ ["attribute.startOffset"],
      "startOffset percentages are relative to the path length."⟩,
    ⟨``midpoint_formula, .spec, s, "spec:text.html#TextpathLayoutRules", "-",
      ["text.TextPathElement#4", "text.TextpathLayoutRules", "text.TextOnAPath", "text.TextOnAPathIntroduction"],
      "Glyph midpoints on the path are offset + preceding advances + half the advance."⟩,
    ⟨``off_path_glyphs, .spec, s, "spec:text.html#TextpathLayoutRules", "-",
      ["text.TextpathLayoutRules"], "Glyphs whose midpoint is off the path are not rendered."⟩,
    ⟨``start_offset_translates, .spec, s, a, "-", ids ++ ["attribute.startOffset"],
      "startOffset shifts all glyph midpoints uniformly."⟩,
    ⟨``text_path_constants, .spec, s, a, "-",
      ids ++ ["attribute.method", "attribute.spacing", "attribute.xlink:href"],
      "TEXTPATH_METHODTYPE/SPACINGTYPE constants; defaults align and exact."⟩ ]

end SvgSkiaLean.Spec.Text.TextPath
