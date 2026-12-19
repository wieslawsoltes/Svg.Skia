import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/GeometryHitTestService.Part01.cs — path flattening

  `FlattenPath` turns path commands into point contours for hit testing. `MoveTo` finalizes the
  open contour and starts a new one; drawing commands without a current point start a contour
  at their end point; `Close` finalizes the contour as closed and moves the current point back
  to the contour start; `AddRect`/`AddOval`/`AddPoly`… add a separate contour. Curves are
  sampled with step counts clamped by `ClampSteps` (SVG 1.1 §8.3 path data, §16.6 hit-testing).

  Points of the command model are integers and `NearlyEquals` is equality: the laws are about
  contour bookkeeping, not float tolerance. Curve laws use rationals.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestFlattening

abbrev Pt := Int × Int

/-- Local state of `FlattenPath`. -/
structure St where
  contours : List (List Pt × Bool)
  cur : Option (List Pt)
  current : Pt
  start : Pt
  hasCur : Bool
  deriving DecidableEq

/-- `FinalizeContour` (L23-L31): only non-empty contours are kept. -/
def finalize (closed : Bool) (st : St) : St :=
  match st.cur with
  | some (p :: ps) => { st with contours := st.contours ++ [(p :: ps, closed)], cur := none }
  | _ => { st with cur := none }

def begin (p : Pt) (st : St) : St := { st with cur := some [p], start := p, current := p, hasCur := true }

/-- `EnsureContour` (L41-L49). -/
def ensure (st : St) : St :=
  if !st.hasCur then st else { st with cur := some (st.cur.getD [st.current]) }

/-- `AddPoint` (L51-L70): repeated points are skipped. -/
def addPoint (p : Pt) (st : St) : St :=
  let st := ensure st
  let c := match st.cur with
    | some (q :: qs) => if (q :: qs).getLast (by simp) = p then q :: qs else (q :: qs) ++ [p]
    | _ => [p]
  { st with cur := some c, current := p, hasCur := true }

/-- Path commands; `curve` is a quad/cubic/arc with its end point and sampled points;
    `shape` is `AddRect`/`AddRoundRect`/`AddOval`/`AddCircle`/`AddPoly`. -/
inductive Cmd where
  | moveTo (p : Pt)
  | lineTo (p : Pt)
  | curve (e : Pt) (samples : List Pt)
  | close
  | shape (p : Pt) (ps : List Pt) (closed : Bool) (current start : Pt)

def step (st : St) : Cmd → St
  | .moveTo p => begin p (finalize false st)
  | .lineTo p => if !st.hasCur then begin p st else addPoint p st
  | .curve e samples =>
    if !st.hasCur then begin e st
    else let st := ensure st; { st with cur := some (st.cur.getD [] ++ samples), current := e }
  | .close =>
    match st.cur with
    | some _ => { finalize true st with current := st.start, hasCur := true }
    | none => st
  | .shape p ps closed c s =>
    let st := finalize false st
    { st with contours := st.contours ++ [(p :: ps, closed)], current := c, start := s, hasCur := true }

def init : St := ⟨[], none, (0, 0), (0, 0), false⟩

/-- `FlattenPath` (L10-L200). -/
def flatten (cmds : List Cmd) : List (List Pt × Bool) := (finalize false (cmds.foldl step init)).contours

theorem flatten_nil : flatten [] = [] := rfl

def ok (st : St) : Prop := ∀ c ∈ st.contours, c.1 ≠ []

theorem finalize_ok (b : Bool) (st : St) (h : ok st) : ok (finalize b st) := by
  unfold finalize ok at *
  split <;> simp_all <;> grind

theorem step_ok (st : St) (c : Cmd) (h : ok st) : ok (step st c) := by
  have := finalize_ok
  cases c <;> simp only [step] <;> (try split) <;> simp_all [ok, begin, addPoint, ensure] <;> grind [ok]

theorem foldl_ok (cmds : List Cmd) (st : St) (h : ok st) : ok (cmds.foldl step st) := by
  induction cmds generalizing st with
  | nil => exact h
  | cons c cs ih => exact ih _ (step_ok st c h)

/-- Every flattened contour has at least one point. -/
theorem flatten_contours_nonempty (cmds : List Cmd) : ∀ c ∈ flatten cmds, c.1 ≠ [] :=
  finalize_ok false _ (foldl_ok cmds init (by simp [ok, init]))

theorem finalize_drops_empty (b : Bool) (st : St) (h : st.cur = none ∨ st.cur = some []) :
    (finalize b st).contours = st.contours ∧ (finalize b st).cur = none := by
  rcases h with h | h <;> simp [finalize, h]

theorem ensure_without_current (st : St) (h : st.hasCur = false) : ensure st = st := by
  simp [ensure, h]

theorem ensure_starts_at_current (st : St) (h : st.hasCur = true) (hc : st.cur = none) :
    (ensure st).cur = some [st.current] := by simp [ensure, h, hc]

theorem add_point_last (p : Pt) (st : St) : ∃ c, (addPoint p st).cur = some c ∧ c.getLast? = some p := by
  simp only [addPoint]
  generalize ensure st = s
  match h : s.cur with
  | some (q :: qs) =>
    by_cases e : (q :: qs).getLast (by simp) = p
    · refine ⟨q :: qs, by simp [e], ?_⟩
      rw [List.getLast?_eq_some_getLast (by simp)]; simp only [e]
    · exact ⟨q :: qs ++ [p], by simp [e], List.getLast?_concat⟩
  | some [] => exact ⟨[p], by simp, by simp⟩
  | none => exact ⟨[p], by simp, by simp⟩

theorem add_point_idem (p : Pt) (st : St) (h : st.hasCur = true) (c : List Pt) (hc : st.cur = some c)
    (hl : c.getLast? = some p) : addPoint p st = { st with current := p } := by
  cases c with
  | nil => simp at hl
  | cons q qs =>
    have e : (q :: qs).getLast (by simp) = p := by
      rw [List.getLast?_eq_some_getLast (by simp)] at hl; simpa using hl
    cases st; simp_all [addPoint, ensure]

/-- Adding the same point twice adds it once. -/
theorem add_point_twice (p : Pt) (st : St) : addPoint p (addPoint p st) = addPoint p st := by
  obtain ⟨c, hc, hl⟩ := add_point_last p st
  rw [add_point_idem p _ (by simp [addPoint]) c hc hl]
  simp [addPoint]

/-- Close returns to the contour start: the next line starts a new open contour there. -/
theorem flatten_close_then_line :
    flatten [.moveTo (0, 0), .lineTo (4, 0), .lineTo (4, 4), .close, .lineTo (0, 9)] =
      [([(0, 0), (4, 0), (4, 4)], true), ([(0, 0), (0, 9)], false)] := by decide
theorem flatten_line_without_move :
    flatten [.lineTo (1, 1), .lineTo (2, 2)] = [([(1, 1), (2, 2)], false)] := by decide
theorem flatten_duplicate_line_skipped :
    flatten [.moveTo (1, 1), .lineTo (1, 1), .lineTo (3, 1)] = [([(1, 1), (3, 1)], false)] := by decide
theorem flatten_shape_separate :
    flatten [.moveTo (0, 0), .lineTo (1, 0), .shape (5, 5) [(6, 5), (6, 6)] true (6, 6) (5, 5)] =
      [([(0, 0), (1, 0)], false), ([(5, 5), (6, 5), (6, 6)], true)] := by decide

/-! ## Contour builders and samplers -/

/-- `CreatePolygonContour` (L215-L224): copies the points one by one. -/
def copyLoop : List Pt → List Pt → List Pt
  | acc, [] => acc
  | acc, p :: ps => copyLoop (acc ++ [p]) ps

theorem copy_loop_eq (acc ps : List Pt) : copyLoop acc ps = acc ++ ps := by
  induction ps generalizing acc with
  | nil => simp [copyLoop]
  | cons p ps ih => simp [copyLoop, ih]

theorem polygon_contour_copies (ps : List Pt) (closed : Bool) : (copyLoop [] ps, closed) = (ps, closed) := by
  simp [copy_loop_eq]

/-- `ClampSteps` (L442-L455). -/
def clampSteps (v lo hi : Int) : Int := if v < lo then lo else if v > hi then hi else v

theorem clamp_steps_range (v lo hi : Int) (h : lo ≤ hi) : lo ≤ clampSteps v lo hi ∧ clampSteps v lo hi ≤ hi := by
  unfold clampSteps; split <;> (try split) <;> omega
theorem clamp_steps_inside (v lo hi : Int) (h1 : lo ≤ v) (h2 : v ≤ hi) : clampSteps v lo hi = v := by
  unfold clampSteps; split <;> (try split) <;> omega

/-- `CreateRoundRectContour` (L226-L251): radii clamp to half the extents; a zero radius
    degenerates to the four-corner rectangle. -/
def clampRadius (r half : Rat) : Rat := min (max r (-r)) half

theorem clamp_radius_range (r half : Rat) (h : 0 ≤ half) : 0 ≤ clampRadius r half ∧ clampRadius r half ≤ half := by
  unfold clampRadius; rw [Rat.min_def, Rat.max_def]; split <;> split <;> grind

def roundRectPointCount (rx ry half_w half_h : Rat) (arcPoints : Nat) : Nat :=
  if clampRadius rx half_w ≤ 0 || clampRadius ry half_h ≤ 0 then 4 else 2 + 3 + arcPoints

theorem round_rect_zero_radius (ry hw hh : Rat) (n : Nat) (h : 0 ≤ hw) : roundRectPointCount 0 ry hw hh n = 4 := by
  have := clamp_radius_range 0 hw h
  simp [roundRectPointCount]; grind [clampRadius]

/-- `CreateEllipseContour` (L253-L271): `ClampSteps(raw, 24, 128)` samples at `i / steps`. -/
def ellipseFractions (raw : Int) : List Rat :=
  let n := (clampSteps raw 24 128).toNat
  (List.range n).map fun (i : Nat) => (i : Rat) / n

theorem ellipse_point_count (raw : Int) :
    24 ≤ (ellipseFractions raw).length ∧ (ellipseFractions raw).length ≤ 128 := by
  have := clamp_steps_range raw 24 128 (by decide)
  simp [ellipseFractions]; omega

abbrev QPt := Rat × Rat

def evalQuad (p0 p1 p2 : QPt) (t : Rat) : QPt :=
  let mt := 1 - t
  (mt * mt * p0.1 + 2 * mt * t * p1.1 + t * t * p2.1, mt * mt * p0.2 + 2 * mt * t * p1.2 + t * t * p2.2)

def evalCubic (p0 p1 p2 p3 : QPt) (t : Rat) : QPt :=
  let mt := 1 - t
  (mt * mt * mt * p0.1 + 3 * (mt * mt) * t * p1.1 + 3 * mt * (t * t) * p2.1 + t * t * t * p3.1,
   mt * mt * mt * p0.2 + 3 * (mt * mt) * t * p1.2 + 3 * mt * (t * t) * p2.2 + t * t * t * p3.2)

/-- `AppendQuadratic`/`AppendCubic` sample `t = i / steps` for `i = 1..steps`. -/
def samples (steps : Nat) : List Rat := (List.range steps).map fun i => ((i + 1 : Nat) : Rat) / steps

/-- `AppendQuadratic` (L273-L281): `ClampSteps(raw, 8, 96)` samples ending at the end point. -/
theorem one_sub (x : Rat) : (1 : Rat) - 1 = 0 ∧ (1 : Rat) - 0 = 1 ∧ 0 * x = 0 ∧ 1 * x = x := by
  refine ⟨by decide +kernel, by decide +kernel, by simp, by simp⟩

theorem quadratic_ends_at_p2 (p0 p1 p2 : QPt) : evalQuad p0 p1 p2 1 = p2 ∧ evalQuad p0 p1 p2 0 = p0 := by
  have := one_sub 0
  simp [evalQuad, this, Rat.zero_add, Rat.add_zero]

theorem quadratic_sample_count (raw : Int) :
    8 ≤ (samples (clampSteps raw 8 96).toNat).length ∧ (samples (clampSteps raw 8 96).toNat).length ≤ 96 := by
  have := clamp_steps_range raw 8 96 (by decide)
  simp [samples]; omega

/-- `AppendCubic` (L283-L292). -/
theorem cubic_ends_at_p3 (p0 p1 p2 p3 : QPt) : evalCubic p0 p1 p2 p3 1 = p3 ∧ evalCubic p0 p1 p2 p3 0 = p0 := by
  have := one_sub 0
  simp [evalCubic, this, Rat.zero_add, Rat.add_zero]

theorem cubic_last_sample : samples 8 = [1/8, 2/8, 3/8, 4/8, 5/8, 6/8, 7/8, 1] := by decide +kernel

/-- `AppendArc` (L294-L321): without arc parameters only the end point is added; otherwise
    `ClampSteps(raw, 6, 128)` points. -/
def appendArcCount (hasParams : Bool) (raw : Int) : Nat :=
  if hasParams then (clampSteps raw 6 128).toNat else 1

theorem append_arc_degenerate (raw : Int) : appendArcCount false raw = 1 := rfl

theorem append_arc_count (raw : Int) : 6 ≤ appendArcCount true raw ∧ appendArcCount true raw ≤ 128 := by
  have := clamp_steps_range raw 6 128 (by decide)
  simp [appendArcCount]; omega

/-- `AppendEllipseArc` (L323-L339): a sample equal to the last point is skipped. -/
def appendSkip (pts : List QPt) : List QPt → List QPt
  | [] => pts
  | c :: cs => appendSkip (if pts.getLast? = some c then pts else pts ++ [c]) cs

theorem append_skip_length (pts cs : List QPt) : (appendSkip pts cs).length ≤ pts.length + cs.length := by
  induction cs generalizing pts with
  | nil => simp [appendSkip]
  | cons c cs ih =>
    simp only [appendSkip, List.length_cons]
    split
    · have := ih pts; omega
    · have := ih (pts ++ [c]); simp at this; omega

theorem append_skip_duplicate (pts : List QPt) (c : QPt) (h : pts.getLast? = some c) : appendSkip pts [c] = pts := by
  simp [appendSkip, h]

/-- `NearlyEquals` (L493-L497): per-axis difference at most 0.001. -/
def nearlyEquals (a b : QPt) : Bool :=
  decide (a.1 - b.1 ≤ 1 / 1000 ∧ b.1 - a.1 ≤ 1 / 1000) && decide (a.2 - b.2 ≤ 1 / 1000 ∧ b.2 - a.2 ≤ 1 / 1000)

theorem nearly_equals_refl_symm (a b : QPt) : nearlyEquals a a = true ∧ nearlyEquals a b = nearlyEquals b a := by
  constructor
  · have : (0 : Rat) ≤ 1 / 1000 := by decide +kernel
    simp [nearlyEquals, Rat.sub_self, this]
  · simp only [nearlyEquals]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/GeometryHitTestService"
  let f := "src/Svg.Model/Services/GeometryHitTestService.Part01.cs"
  [ ⟨``flatten_nil, .impl, s, f, "L10-L200", ["interact.hit-testing"], "No commands flatten to no contours."⟩,
    ⟨``flatten_contours_nonempty, .impl, s, f, "L10-L200", ["interact.hit-testing"], "Every flattened contour has a point."⟩,
    ⟨``flatten_close_then_line, .impl, s, f, "L10-L200", ["paths.PathDataClosePathCommand"], "Close returns to the contour start."⟩,
    ⟨``flatten_line_without_move, .impl, s, f, "L10-L200", ["paths.PathDataLinetoCommands"], "A leading line starts a contour."⟩,
    ⟨``flatten_shape_separate, .impl, s, f, "L10-L200", ["paths.PathData"], "Added shapes are separate contours."⟩,
    ⟨``finalize_ok, .impl, s, f, "L23-L31", ["interact.hit-testing"], "Finalizing keeps contours non-empty."⟩,
    ⟨``finalize_drops_empty, .impl, s, f, "L23-L31", ["interact.hit-testing"], "Empty contours are dropped."⟩,
    ⟨``ensure_without_current, .impl, s, f, "L41-L49", ["paths.PathData"], "No current point, no contour."⟩,
    ⟨``ensure_starts_at_current, .impl, s, f, "L41-L49", ["paths.PathData"], "A contour starts at the current point."⟩,
    ⟨``add_point_last, .impl, s, f, "L51-L70", ["paths.PathData"], "An added point ends the contour."⟩,
    ⟨``add_point_twice, .impl, s, f, "L51-L70", ["paths.PathData"], "Repeated points are added once."⟩,
    ⟨``flatten_duplicate_line_skipped, .impl, s, f, "L51-L70", ["paths.PathDataLinetoCommands"], "Zero-length lines add no point."⟩,
    ⟨``polygon_contour_copies, .impl, s, f, "L215-L224", ["shapes.PolygonElement"], "Polygon contours copy the points."⟩,
    ⟨``clamp_radius_range, .impl, s, f, "L226-L251", ["shapes.RectElement"], "Corner radii clamp to half extents."⟩,
    ⟨``round_rect_zero_radius, .impl, s, f, "L226-L251", ["shapes.RectElement"], "Zero radius gives four corners."⟩,
    ⟨``ellipse_point_count, .impl, s, f, "L253-L271", ["shapes.EllipseElement"], "Ellipses use 24 to 128 points."⟩,
    ⟨``quadratic_ends_at_p2, .impl, s, f, "L273-L281", ["paths.PathDataQuadraticBezierCommands"], "Quadratic samples end at the end point."⟩,
    ⟨``quadratic_sample_count, .impl, s, f, "L273-L281", ["paths.PathDataQuadraticBezierCommands"], "Quadratics use 8 to 96 samples."⟩,
    ⟨``cubic_ends_at_p3, .impl, s, f, "L283-L292", ["paths.PathDataCubicBezierCommands"], "Cubic samples end at the end point."⟩,
    ⟨``cubic_last_sample, .impl, s, f, "L283-L292", ["paths.PathDataCubicBezierCommands"], "The last sample is t = 1."⟩,
    ⟨``append_arc_degenerate, .impl, s, f, "L294-L321", ["implnote.ArcOutOfRangeParameters"], "Degenerate arcs add the end point."⟩,
    ⟨``append_arc_count, .impl, s, f, "L294-L321", ["paths.PathDataEllipticalArcCommands"], "Arcs use 6 to 128 samples."⟩,
    ⟨``append_skip_length, .impl, s, f, "L323-L339", ["shapes.RectElement"], "Ellipse arcs add at most their samples."⟩,
    ⟨``append_skip_duplicate, .impl, s, f, "L323-L339", ["shapes.RectElement"], "Repeated arc samples are skipped."⟩,
    ⟨``clamp_steps_range, .impl, s, f, "L442-L455", ["interact.hit-testing"], "Step counts stay within bounds."⟩,
    ⟨``clamp_steps_inside, .impl, s, f, "L442-L455", ["interact.hit-testing"], "In-range step counts are kept."⟩,
    ⟨``nearly_equals_refl_symm, .impl, s, f, "L493-L497", ["interact.hit-testing"], "NearlyEquals is reflexive and symmetric."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestFlattening
