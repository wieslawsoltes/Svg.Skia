import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Paths.PathData

/-!
  # SVG 1.1 §8.3.2–8.3.8 — path command rules

  Relative ≡ absolute-with-offset, `H`/`V` ≡ `L`, the `S`/`T` reflection rules, closepath
  current-point rules, implicit `lineto` after `moveto`, and exact Bézier facts
  (endpoint interpolation, quadratic → cubic degree elevation).
-/

namespace SvgSkiaLean.Spec.Paths.PathRules
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Paths.PathData

/-- A relative command equals the absolute command with the current point added. -/
theorem relative_is_absolute_offset (st : St) (x y : Rat) :
    step st (.lineTo true x y) = step st (.lineTo false (st.cur.x + x) (st.cur.y + y)) ∧
    step st (.moveTo true x y) = step st (.moveTo false (st.cur.x + x) (st.cur.y + y)) ∧
    step st (.smoothQuad true x y) = step st (.smoothQuad false (st.cur.x + x) (st.cur.y + y)) := by
  simp [step, resolve]

/-- A leading relative `m` is treated as absolute (the initial current point is the origin). -/
theorem leading_relative_moveto (x y : Rat) (rest : List Cmd) :
    normalizePath (.moveTo true x y :: rest) = normalizePath (.moveTo false x y :: rest) := by
  simp [normalizePath, run, step, resolve, St.init, Rat.zero_add]

/-- `H x` ≡ `L x cy` and `V y` ≡ `L cx y` (absolute and relative). -/
theorem h_v_are_lines (st : St) (v : Rat) :
    step st (.hLineTo false v) = step st (.lineTo false v st.cur.y) ∧
    step st (.hLineTo true v) = step st (.lineTo true v 0) ∧
    step st (.vLineTo false v) = step st (.lineTo false st.cur.x v) ∧
    step st (.vLineTo true v) = step st (.lineTo true 0 v) := by
  simp [step, resolve, Rat.add_zero]

/-- `S`: the first control point is the reflection of the previous `C`/`S` second control
    point about the current point; the current point is their midpoint. -/
theorem smooth_cubic_reflection (st : St) (c : Point) (h : st.lastCubic = some c)
    (rel : Bool) (x2 y2 x y : Rat) :
    ∃ c2 p, (step st (.smoothCubic rel x2 y2 x y)).2 = .cubic (reflect c st.cur) c2 p ∧
      (reflect c st.cur).x + c.x = 2 * st.cur.x ∧ (reflect c st.cur).y + c.y = 2 * st.cur.y := by
  refine ⟨resolve st rel x2 y2, resolve st rel x y, by simp [step, h], ?_, ?_⟩ <;>
    simp only [reflect] <;> grind

/-- `S` not preceded by `C`/`S`: the first control point is the current point. -/
theorem smooth_cubic_no_previous (st : St) (h : st.lastCubic = none) (rel : Bool)
    (x2 y2 x y : Rat) :
    ∃ c2 p, (step st (.smoothCubic rel x2 y2 x y)).2 = .cubic st.cur c2 p := by
  exact ⟨resolve st rel x2 y2, resolve st rel x y, by simp [step, h]⟩

/-- Only `C`/`S` leave a cubic control to reflect; any other command clears it. -/
theorem cubic_control_tracking (st : St) (rel : Bool) (x y : Rat) :
    (step st (.lineTo rel x y)).1.lastCubic = none ∧
    (step st (.quad rel x y x y)).1.lastCubic = none ∧
    (step st .close).1.lastCubic = none ∧
    (step st (.cubic rel x y x y x y)).1.lastCubic = some (resolve st rel x y) := by
  simp [step]

/-- `T`: control point is the reflection of the previous `Q`/`T` control, else the current
    point; `T` after `T` reuses the *computed* control point. -/
theorem smooth_quad_reflection (st : St) (rel : Bool) (x y : Rat) :
    (∀ q, st.lastQuad = some q →
      (step st (.smoothQuad rel x y)).2 = .quad (reflect q st.cur) (resolve st rel x y)) ∧
    (st.lastQuad = none →
      (step st (.smoothQuad rel x y)).2 = .quad st.cur (resolve st rel x y)) ∧
    (step st (.smoothQuad rel x y)).1.lastQuad = some ((step st (.smoothQuad rel x y)).2 |>
      fun s => match s with | .quad c _ => c | _ => st.cur) := by
  refine ⟨fun q hq => by simp [step, hq], fun hq => by simp [step, hq], ?_⟩
  cases h : st.lastQuad <;> simp [step, h]

/-- Closepath sets the current point to the subpath's initial point; a following command
    other than moveto continues from that same initial point. -/
theorem closepath_rules (st : St) (rel : Bool) (x y : Rat) :
    (step st .close).1.cur = st.start ∧ (step st .close).1.start = st.start ∧
    (step (step st .close).1 (.lineTo rel x y)).1.start = st.start ∧
    (step (step st .close).1 (.moveTo rel x y)).1.start = resolve (step st .close).1 rel x y := by
  simp [step]

/-- Implicit linetos after a moveto keep the moveto's relativity. -/
theorem implicit_lineto (rel : Bool) (x y : Rat) (rest : List (Rat × Rat)) :
    expandMoveTo rel ((x, y) :: rest) =
      .moveTo rel x y :: rest.map (fun q => .lineTo rel q.1 q.2) ∧
    (expandMoveTo rel ((x, y) :: rest)).length = rest.length + 1 := by
  simp [expandMoveTo]

/-- Cubic Bézier point at parameter `t`. -/
def cubicAt (p0 c1 c2 p3 : Point) (t : Rat) : Point :=
  let u := 1 - t
  ⟨u * u * u * p0.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p3.x,
   u * u * u * p0.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p3.y⟩

/-- Quadratic Bézier point at parameter `t`. -/
def quadAt (p0 c p2 : Point) (t : Rat) : Point :=
  let u := 1 - t
  ⟨u * u * p0.x + 2 * u * t * c.x + t * t * p2.x, u * u * p0.y + 2 * u * t * c.y + t * t * p2.y⟩

/-- Exact degree elevation of a quadratic to a cubic (used for `normalizedPathSegList`,
    which contains only `M`, `L`, `C`, `z`). -/
def quadToCubic (p0 c p2 : Point) : Point × Point :=
  (⟨p0.x + 2 / 3 * (c.x - p0.x), p0.y + 2 / 3 * (c.y - p0.y)⟩,
   ⟨p2.x + 2 / 3 * (c.x - p2.x), p2.y + 2 / 3 * (c.y - p2.y)⟩)

theorem quad_to_cubic_exact (p0 c p2 : Point) (t : Rat) :
    cubicAt p0 (quadToCubic p0 c p2).1 (quadToCubic p0 c p2).2 p2 t = quadAt p0 c p2 t := by
  simp only [cubicAt, quadAt, quadToCubic, Point.mk.injEq]; constructor <;> grind

/-- Curves start at the current point and end at the given end point. -/
theorem bezier_endpoints (p0 c1 c2 p3 : Point) :
    cubicAt p0 c1 c2 p3 0 = p0 ∧ cubicAt p0 c1 c2 p3 1 = p3 ∧
    quadAt p0 c1 p3 0 = p0 ∧ quadAt p0 c1 p3 1 = p3 := by
  obtain ⟨_, _⟩ := p0; obtain ⟨_, _⟩ := p3
  simp only [cubicAt, quadAt, Point.mk.injEq]
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩, ⟨?_, ?_⟩, ⟨?_, ?_⟩⟩ <;> grind

/-- The derivative at `t = 0` points from the start to the first control point
    (`3(c1 - p0)`), which is what the `S` reflection makes continuous. -/
theorem cubic_start_tangent (p0 c1 c2 p3 : Point) (t : Rat) :
    (cubicAt p0 c1 c2 p3 t).x - p0.x =
      t * (3 * (c1.x - p0.x)) + t * t * (3 * (p0.x - 2 * c1.x + c2.x)) +
        t * t * t * (p3.x - p0.x + 3 * (c1.x - c2.x)) := by
  simp only [cubicAt]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Paths"
  let g := "spec:paths.html#PathDataGeneralInformation"
  [ ⟨``relative_is_absolute_offset, .spec, s, g, "-",
      ["paths.PathDataGeneralInformation", "paths.PathData", "attribute.d"],
      "Relative commands equal absolute ones with the current point added."⟩,
    ⟨``leading_relative_moveto, .spec, s, "spec:paths.html#PathDataMovetoCommands", "-",
      ["paths.PathDataMovetoCommands"], "A leading relative moveto is treated as absolute."⟩,
    ⟨``h_v_are_lines, .spec, s, "spec:paths.html#PathDataLinetoCommands", "-",
      ["paths.PathDataLinetoCommands"], "H and V are horizontal/vertical linetos."⟩,
    ⟨``smooth_cubic_reflection, .spec, s, "spec:paths.html#PathDataCubicBezierCommands", "-",
      ["paths.PathDataCubicBezierCommands", "paths.PathDataCurveCommands"],
      "S reflects the previous C/S second control point about the current point."⟩,
    ⟨``smooth_cubic_no_previous, .spec, s, "spec:paths.html#PathDataCubicBezierCommands", "-",
      ["paths.PathDataCubicBezierCommands"],
      "S without a preceding C/S uses the current point as first control."⟩,
    ⟨``cubic_control_tracking, .spec, s, "spec:paths.html#PathDataCubicBezierCommands", "-",
      ["paths.PathDataCubicBezierCommands", "paths.PathDataCurveCommands"],
      "Only C/S record a cubic control point for reflection."⟩,
    ⟨``smooth_quad_reflection, .spec, s, "spec:paths.html#PathDataQuadraticBezierCommands", "-",
      ["paths.PathDataQuadraticBezierCommands"],
      "T reflects the previous Q/T control (else current point); chained T reuse it."⟩,
    ⟨``closepath_rules, .spec, s, "spec:paths.html#PathDataClosePathCommand", "-",
      ["paths.PathDataClosePathCommand"],
      "Z returns to the subpath start; a non-moveto after Z continues the same subpath start."⟩,
    ⟨``implicit_lineto, .spec, s, "spec:paths.html#PathDataMovetoCommands", "-",
      ["paths.PathDataMovetoCommands"],
      "Extra moveto coordinate pairs are implicit linetos with the same relativity."⟩,
    ⟨``quad_to_cubic_exact, .spec, s, "spec:paths.html#InterfaceSVGPathElement", "-",
      ["paths.InterfaceSVGPathElement", "paths.PathDataQuadraticBezierCommands",
       "paths.PathElement", "element.path"],
      "Quadratic curves elevate exactly to cubics (normalizedPathSegList uses only M L C z)."⟩,
    ⟨``bezier_endpoints, .spec, s, "spec:paths.html#PathDataCurveCommands", "-",
      ["paths.PathDataCurveCommands", "paths.Introduction", "paths.Chapter"],
      "Bezier segments interpolate the current point and the end point."⟩,
    ⟨``cubic_start_tangent, .spec, s, "spec:paths.html#PathDataCubicBezierCommands", "-",
      ["paths.PathDataCubicBezierCommands"],
      "The start tangent of a cubic is 3(c1 - p0)."⟩ ]

end SvgSkiaLean.Spec.Paths.PathRules
