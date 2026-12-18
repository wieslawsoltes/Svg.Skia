import SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserTokens

/-!
  # src/Svg.Animation/Animation/SvgAnimationParser.cs — motion values, units and number lists

  Models of `TryParseMotionCoordinatePair`, `TryParseMotionCoordinate`, `TryResolveMotionRotation`,
  `ToMotionCoordinate`, `ToViewportDimension`, `TryParseSvgUnit`, `ParseNumberList`,
  `TryParseNumberListSegment` and `TryParseSplineSegment`.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserMotion

open SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserTokens

def coordinateSeparators : List Char := [',', ' ', '\t', '\r', '\n']

/-- `TryParseMotionCoordinatePair`: exactly two coordinate tokens. -/
def pairTokens (l : List Char) : Option (List Char × List Char) :=
  match tokens coordinateSeparators l with
  | [x, y] => some (x, y)
  | _ => none

theorem pair_tokens_exactly_two (l : List Char) (x y : List Char) (h : pairTokens l = some (x, y)) :
    tokens coordinateSeparators l = [x, y] := by
  unfold pairTokens at h
  split at h <;> simp_all

theorem pair_vectors :
    pairTokens "10,20".toList = some (['1', '0'], ['2', '0']) ∧ pairTokens "10 20 30".toList = none ∧
    pairTokens "10".toList = none := by decide

inductive UnitType | user | px | inch | cm | mm | pc | pt | percent | em | ex
  deriving DecidableEq, Repr

/-- `ToViewportDimension` (`ppi` = owner document's points per inch; `%` yields 0). -/
def viewportDimension (ppi : Rat) : UnitType → Rat → Rat
  | .inch, v => v * ppi
  | .cm, v => v / (254 / 100) * ppi
  | .mm, v => v / (254 / 10) * ppi
  | .pc, v => v * 12 / 72 * ppi
  | .pt, v => v / 72 * ppi
  | .percent, _ => 0
  | _, v => v

/-- `ToMotionCoordinate`: like `ToViewportDimension`, but `%` resolves against the viewBox (or,
    when that is zero, the viewport) dimension and falls back to the raw value. -/
def motionCoordinate (ppi viewBoxDim viewportDim : Rat) : UnitType → Rat → Rat
  | .percent, v =>
    let d := if viewBoxDim = 0 then viewportDim else viewBoxDim
    if d = 0 then v else d * v / 100
  | u, v => viewportDimension ppi u v

/-- Absolute units agree: `1in = 2.54cm = 25.4mm = 6pc = 72pt`, for every resolution. -/
theorem absolute_units_consistent (ppi : Rat) :
    viewportDimension ppi .inch 1 = viewportDimension ppi .cm (254 / 100) ∧
    viewportDimension ppi .inch 1 = viewportDimension ppi .mm (254 / 10) ∧
    viewportDimension ppi .inch 1 = viewportDimension ppi .pc 6 ∧
    viewportDimension ppi .inch 1 = viewportDimension ppi .pt 72 := by
  simp [viewportDimension]; grind

/-- Absolute units are linear in the value. -/
theorem viewport_dimension_linear (ppi : Rat) (u : UnitType) (a b : Rat) (hu : u ≠ .percent) :
    viewportDimension ppi u (a + b) = viewportDimension ppi u a + viewportDimension ppi u b := by
  cases u <;> simp [viewportDimension] at hu ⊢ <;> grind

theorem viewport_percent_zero (ppi v : Rat) : viewportDimension ppi .percent v = 0 := rfl

/-- `ToMotionCoordinate` agrees with `ToViewportDimension` on every non-percentage unit. -/
theorem motion_matches_viewport (ppi vb vp : Rat) (u : UnitType) (v : Rat) (hu : u ≠ .percent) :
    motionCoordinate ppi vb vp u v = viewportDimension ppi u v := by
  cases u <;> simp [motionCoordinate] at hu ⊢

/-- Percentages resolve against the viewBox dimension, then the viewport, else the raw value. -/
theorem motion_percent (ppi vb vp v : Rat) :
    motionCoordinate ppi vb vp .percent v =
      (if vb ≠ 0 then vb * v / 100 else if vp ≠ 0 then vp * v / 100 else v) := by
  by_cases hb : vb = 0 <;> by_cases hp : vp = 0 <;> simp [motionCoordinate, hb, hp]

/-- `TryResolveMotionRotation`: `auto`, `auto-reverse` (+180°) or a non-zero number of degrees. -/
inductive Rotate | auto | autoReverse | angle (deg : Rat) | invalid

def resolveRotation (tangentAngle : Rat) : Rotate → Option Rat
  | .auto => some tangentAngle
  | .autoReverse => some (tangentAngle + 180)
  | .angle d => if d ≠ 0 then some d else none
  | .invalid => none

theorem auto_reverse_is_auto_plus_half_turn (t : Rat) :
    resolveRotation t .autoReverse = (resolveRotation t .auto).map (· + 180) := rfl

/-- A zero angle yields no rotation transform (identity). -/
theorem zero_angle_no_rotation (t : Rat) : resolveRotation t (.angle 0) = none := by simp [resolveRotation]

/-- `TryParseSplineSegment`: exactly four control values. -/
def splineSegment (values : Option (List Rat)) : Option (Rat × Rat × Rat × Rat) :=
  match values with | some [a, b, c, d] => some (a, b, c, d) | _ => none

theorem spline_needs_four (v : Option (List Rat)) (s : Rat × Rat × Rat × Rat) (h : splineSegment v = some s) :
    v = some [s.1, s.2.1, s.2.2.1, s.2.2.2] := by
  unfold splineSegment at h; split at h
  · simp at h; subst h; rfl
  · simp at h

/-- `TryParseNumberListSegment` succeeds only with a non-empty list; `ParseNumberList` turns
    parse errors into the empty list. -/
def numberListSegment (parsed : Option (List Rat)) : Option (List Rat) :=
  match parsed with | some (x :: xs) => some (x :: xs) | _ => none

def parseNumberList (parsed : Option (List Rat)) : List Rat := parsed.getD []

theorem number_segment_nonempty (p : Option (List Rat)) (l : List Rat) (h : numberListSegment p = some l) : l ≠ [] := by
  unfold numberListSegment at h; split at h
  · simp at h; subst h; simp
  · simp at h

theorem number_list_error_empty : parseNumberList none = [] := rfl

/-- `TryParseSvgUnit` / `TryParseMotionCoordinate`: a converter exception means failure. -/
def guarded {α : Type} (attempt : Option α) : Option α := attempt

theorem guarded_failure {α : Type} : guarded (none : Option α) = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationParser"
  let f := "src/Svg.Animation/Animation/SvgAnimationParser.cs"
  [ ⟨``pair_tokens_exactly_two, .impl, s, f, "L320-L348", ["animate.AnimateMotionElement", "attribute.values"],
      "TryParseMotionCoordinatePair accepts exactly two coordinate tokens."⟩,
    ⟨``motion_matches_viewport, .impl, s, f, "L350-L370", ["types.BasicDataTypes"],
      "TryParseMotionCoordinate converts units like ToViewportDimension except for percentages."⟩,
    ⟨``auto_reverse_is_auto_plus_half_turn, .impl, s, f, "L372-L395", ["animate.AnimateMotionElement", "attribute.rotate"],
      "rotate=auto-reverse is the auto angle plus 180 degrees."⟩,
    ⟨``zero_angle_no_rotation, .impl, s, f, "L372-L395", ["animate.AnimateMotionElement"],
      "A zero rotate angle yields no rotation."⟩,
    ⟨``guarded_failure, .impl, s, f, "L397-L414", [], "TryParseSvgUnit fails on converter errors."⟩,
    ⟨``number_list_error_empty, .impl, s, f, "L416-L432", [], "ParseNumberList yields an empty list on parse errors."⟩,
    ⟨``number_segment_nonempty, .impl, s, f, "L434-L452", ["animate.ValueAttributes"],
      "TryParseNumberListSegment only succeeds with a non-empty list."⟩,
    ⟨``spline_needs_four, .impl, s, f, "L454-L465", ["animate.ValueAttributes", "attribute.keySplines"],
      "TryParseSplineSegment requires exactly four control values."⟩,
    ⟨``motion_percent, .impl, s, f, "L719-L753", ["animate.AnimateMotionElement", "coords.Units"],
      "ToMotionCoordinate resolves percentages against the viewBox, then the viewport."⟩,
    ⟨``absolute_units_consistent, .impl, s, f, "L820-L841", ["coords.Units"],
      "ToViewportDimension: 1in = 2.54cm = 25.4mm = 6pc = 72pt for every resolution."⟩,
    ⟨``viewport_dimension_linear, .impl, s, f, "L820-L841", ["coords.Units"],
      "ToViewportDimension is linear for absolute units."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserMotion
