import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part05.cs — duration constraints and sampling

  * `ComputeConstrainedTotalDuration` / `ParseRepeatDuration`: the active duration is cut at an
    explicit end and clamped by `min`/`max` (SMIL 3 §5.4.5; a `min` greater than `max` ignores both).
    `none` stands for an indefinite duration.
  * `TryResolveAnimatedValue` / `TryResolveTransformValue`: the sampling pipeline (no values or
    invalid `keyTimes`/`keySplines` → no effect; one value or `discrete` → discrete; otherwise
    interpolate, with a 50% switch for non-interpolable values, except to-animations which jump to `to`).
  * `animateMotion`: motion source precedence (`mpath` > `path` > values), point selection,
    tangents, accumulation, generated path data and transform strings (SVG 1.1 §19.2.12).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerSampling

/-! ## Duration constraints -/

def minD (left : Option Nat) (right : Nat) : Option Nat := some (match left with | some l => min l right | none => right)
def maxD (left : Option Nat) (right : Nat) : Option Nat := left.map (max · right)

inductive Mode | none | indefinite | finite (d : Nat)
  deriving DecidableEq, Repr

/-- `ParseRepeatDuration`: blank → none; `indefinite`; a non-negative clock value → finite. -/
def parseRepeatDuration (blank isIndefinite : Bool) (clock : Option Int) : Mode :=
  if blank then .none else if isIndefinite then .indefinite
  else match clock with | some c => if 0 ≤ c then .finite c.toNat else .none | none => .none

theorem negative_repeat_duration_ignored (c : Int) (h : c < 0) : parseRepeatDuration false false (some c) = .none := by
  simp [parseRepeatDuration]; omega

theorem repeat_duration_keywords : parseRepeatDuration true true none = .none ∧ parseRepeatDuration false true none = .indefinite := ⟨rfl, rfl⟩

def constrained (total : Option Nat) (explicitEnd : Option Nat) (begin : Nat) (mn mx : Mode) : Option Nat :=
  let t := match explicitEnd with | some e => if e > begin then minD total (e - begin) else total | none => total
  match mn, mx with
  | .finite a, .finite b => if a > b then t else minD (maxD t a) b
  | .finite a, _ => maxD t a
  | _, .finite b => minD t b
  | _, _ => t

/-- With consistent finite `min ≤ max`, a finite duration lands in `[min, max]`. -/
theorem constrained_in_bounds (t a b begin : Nat) (h : a ≤ b) :
    ∃ d, constrained (some t) none begin (.finite a) (.finite b) = some d ∧ a ≤ d ∧ d ≤ b := by
  refine ⟨min (max t a) b, ?_, ?_, ?_⟩
  · simp [constrained, minD, maxD]; omega
  · omega
  · omega

/-- `min > max`: both are ignored. -/
theorem inconsistent_min_max_ignored (t : Option Nat) (a b begin : Nat) (h : a > b) :
    constrained t none begin (.finite a) (.finite b) = t := by
  simp [constrained, h]

/-- An explicit end after `begin` caps the duration. -/
theorem explicit_end_caps (t e begin : Nat) (h : e > begin) :
    constrained (some t) (some e) begin .none .none = some (min t (e - begin)) := by
  simp [constrained, minD, h]

/-- An indefinite duration stays indefinite under `min`. -/
theorem indefinite_min_stays (a begin : Nat) : constrained none none begin (.finite a) .none = none := rfl

/-! ## Sampling pipeline -/

inductive Calc | discrete | linear | paced | spline
  deriving DecidableEq, Repr

inductive Outcome | noEffect | discreteValue | interpolated | fallback
  deriving DecidableEq, Repr

/-- `TryResolveAnimatedValue` / `TryResolveTransformValue` control flow. -/
def sample (count : Nat) (timingValid : Bool) (mode : Calc) (interpolable : Bool) : Outcome :=
  if count = 0 ∨ !timingValid then .noEffect
  else if count = 1 ∨ mode = .discrete then .discreteValue
  else if interpolable then .interpolated else .fallback

theorem no_values_no_effect (v : Bool) (c : Calc) (i : Bool) : sample 0 v c i = .noEffect := by simp [sample]

theorem invalid_timing_no_effect (n : Nat) (c : Calc) (i : Bool) : sample n false c i = .noEffect := by simp [sample]

theorem single_value_is_discrete (c : Calc) (i : Bool) : sample 1 true c i = .discreteValue := by simp [sample]

theorem discrete_never_interpolates (n : Nat) (h : 0 < n) (i : Bool) : sample n true .discrete i = .discreteValue := by
  simp [sample]; omega

/-- `ResolveNonInterpolableFallbackValue` (progress in percent). -/
def fallbackValue {α : Type} (fromV toV : α) (progress : Nat) : α := if progress ≥ 50 then toV else fromV

theorem fallback_switches_at_half {α : Type} (a b : α) :
    fallbackValue a b 49 = a ∧ fallbackValue a b 50 = b := ⟨rfl, rfl⟩

/-- `IsToOnlyAnimation`. -/
def toOnly (valuesBlank fromBlank byBlank toBlank : Bool) : Bool := valuesBlank && fromBlank && byBlank && !toBlank

theorem to_only_requires_to (a b c : Bool) : toOnly a b c true = false := by cases a <;> cases b <;> cases c <;> rfl

/-- To-animations of non-interpolable values jump to `to` instead of switching at 50%. -/
def nonInterpolable {α : Type} (isToOnly : Bool) (fromV toV : α) (progress : Nat) : α :=
  if isToOnly then toV else fallbackValue fromV toV progress

theorem to_only_jumps {α : Type} (a b : α) (p : Nat) : nonInterpolable true a b p = b := rfl

/-! ## animateMotion -/

inductive Source | mpath | path | values | none
  deriving DecidableEq, Repr

/-- `ResolveMotionSource`: `mpath` > `path` > values. -/
def motionSource (hasMpath hasPath : Bool) (pointCount : Nat) : Source :=
  if hasMpath then .mpath else if hasPath then .path else if pointCount = 0 then .none else .values

theorem mpath_wins (p : Bool) (n : Nat) : motionSource true p n = .mpath := rfl

theorem path_beats_values (n : Nat) : motionSource false true n = .path := rfl

/-- `TryResolveMotionValue`: no source or invalid `keyPoints` → no effect. -/
def motionApplies (src : Source) (keyPointsValid pointFound : Bool) : Bool := src != .none && keyPointsValid && pointFound

theorem no_source_no_motion (k p : Bool) : motionApplies .none k p = false := rfl

/-- `TryResolveMotionPoint`: `keyPoints`, `paced`, or fewer than two points use the path. -/
def usesPath (hasKeyPoints paced : Bool) (pointCount : Nat) : Bool := hasKeyPoints || paced || pointCount ≤ 1

theorem key_points_use_path (p : Bool) (n : Nat) : usesPath true p n = true := rfl

/-- `TryResolveMotionPointOnPath`: distance along the path, progress clamped to `[0, 100]` %. -/
def pathDistance (length progress : Int) : Int := length * (max 0 (min 100 progress)) / 100

theorem path_distance_bounded (len p : Int) (hl : 0 ≤ len) : 0 ≤ pathDistance len p ∧ pathDistance len p ≤ len := by
  unfold pathDistance
  have h0 : 0 ≤ max 0 (min 100 p) := by omega
  have h1 : max 0 (min 100 p) ≤ 100 := by omega
  constructor
  · exact Int.ediv_nonneg (Int.mul_nonneg hl h0) (by decide)
  · have : len * max 0 (min 100 p) ≤ len * 100 := Int.mul_le_mul_of_nonneg_left h1 hl
    have := Int.ediv_le_ediv (by decide : (0 : Int) < 100) this
    simpa using this

/-- `TryResolveMotionPointFromValues`: a single point is the position. -/
def valuesPoint (points : List (Int × Int)) : Option (Int × Int) := if points.length = 1 then points.head? else none

theorem single_point_position (p : Int × Int) : valuesPoint [p] = some p := rfl

/-- `TryResolveMotionAccumulationOffset`: `end − start`, applied `k` times per iteration. -/
def accumulateMotion (k : Int) (start stop pos : Int × Int) : Int × Int :=
  (pos.1 + (stop.1 - start.1) * k, pos.2 + (stop.2 - start.2) * k)

theorem closed_path_no_drift (k : Int) (s p : Int × Int) : accumulateMotion k s s p = p := by
  simp [accumulateMotion]

/-- `ResolveDiscreteMotionIndex`. -/
def discreteMotionIndex (count : Nat) (scaledFloor : Int) : Nat :=
  if count ≤ 1 then 0 else min (count - 1) scaledFloor.toNat

theorem discrete_motion_index_valid (c : Nat) (f : Int) (h : 0 < c) : discreteMotionIndex c f < c := by
  unfold discreteMotionIndex; split <;> omega

/-- `ResolveMotionTangent`: the segment direction, `(1, 0)` for a degenerate segment. -/
def tangent (points : List (Int × Int)) (start : Nat) : Int × Int :=
  if points.length ≤ 1 then (1, 0)
  else
    let i := min (points.length - 2) start
    let a := points.getD i (0, 0)
    let b := points.getD (i + 1) (0, 0)
    if b.1 - a.1 = 0 ∧ b.2 - a.2 = 0 then (1, 0) else (b.1 - a.1, b.2 - a.2)

theorem tangent_nonzero (ps : List (Int × Int)) (i : Nat) : tangent ps i ≠ (0, 0) := by
  unfold tangent; split
  · simp
  · simp only; split
    · simp
    · rename_i h1
      intro h; simp only [Prod.mk.injEq] at h; exact h1 ⟨by omega, by omega⟩

/-- `ResolveMotionCoordinatePoints` without `values`: `[from or (0,0), to or from + by]`. -/
def coordinatePoints (from_ to by_ : Option (Int × Int)) : List (Int × Int) :=
  let s := from_.getD (0, 0)
  match to with
  | some t => [s, t]
  | none => match by_ with | some b => [s, (s.1 + b.1, s.2 + b.2)] | none => [s]

theorem by_motion_relative (b : Int × Int) : coordinatePoints none none (some b) = [(0, 0), b] := by
  simp [coordinatePoints]

theorem to_overrides_by (f t b : Option (Int × Int)) (t' : Int × Int) (ht : t = some t') :
    coordinatePoints f t b = [f.getD (0, 0), t'] := by subst ht; rfl

/-- `CreateMotionPathData`: one `M` then an `L` per further point. -/
def pathCommands (n : Nat) : List Char := if n = 0 then [] else 'M' :: List.replicate (n - 1) 'L'

theorem path_commands_count (n : Nat) : (pathCommands n).length = n := by
  unfold pathCommands; split <;> simp <;> omega

/-- `TryCreateTransformString` arity: empty fails; translate/scale take 1–2 numbers, rotate 1 or 3. -/
inductive TType | translate | scale | rotate | skewX | skewY
  deriving DecidableEq, Repr

def emittedArity (t : TType) (n : Nat) : Option Nat :=
  if n = 0 then none
  else match t with
    | .translate | .scale => some (if n > 1 then 2 else 1)
    | .rotate => some (if n > 2 then 3 else 1)
    | .skewX | .skewY => some 1

theorem transform_string_needs_values (t : TType) : emittedArity t 0 = none := by simp [emittedArity]

theorem rotate_with_center (n : Nat) (h : 2 < n) : emittedArity .rotate n = some 3 := by
  simp [emittedArity]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part05.cs"
  [ ⟨``constrained_in_bounds, .impl, s, f, "L16-L51", ["animate.TimingAttributes"],
      "min/max clamp a finite active duration into [min, max]."⟩,
    ⟨``inconsistent_min_max_ignored, .impl, s, f, "L16-L51", ["animate.TimingAttributes"],
      "min greater than max ignores both constraints."⟩,
    ⟨``explicit_end_caps, .impl, s, f, "L16-L51", ["animate.TimingAttributes"],
      "An explicit end caps the active duration."⟩,
    ⟨``indefinite_min_stays, .impl, s, f, "L16-L51", [],
      "An indefinite duration stays indefinite under min."⟩,
    ⟨``negative_repeat_duration_ignored, .impl, s, f, "L58-L75", ["animate.TimingAttributes"],
      "Negative repeatDur/min/max clock values are ignored."⟩,
    ⟨``repeat_duration_keywords, .impl, s, f, "L58-L75", [],
      "Blank values are absent; indefinite is recognised."⟩,
    ⟨``no_values_no_effect, .impl, s, f, "L77-L135", ["animate.ValueAttributes"],
      "Without values an animation has no effect."⟩,
    ⟨``invalid_timing_no_effect, .impl, s, f, "L77-L135", ["animate.ValueAttributes"],
      "Invalid keyTimes/keySplines disable the animation."⟩,
    ⟨``single_value_is_discrete, .impl, s, f, "L150-L201", ["animate.ValueAttributes"],
      "A single value is applied as is."⟩,
    ⟨``discrete_never_interpolates, .impl, s, f, "L150-L201", ["animate.AnimationAttributesAndProperties"],
      "calcMode=discrete never interpolates."⟩,
    ⟨``to_only_requires_to, .impl, s, f, "L137-L143", [],
      "A to-only animation needs a to value."⟩,
    ⟨``fallback_switches_at_half, .impl, s, f, "L145-L148", ["animate.AnimationAttributesAndProperties"],
      "Non-interpolable values switch at 50% progress."⟩,
    ⟨``to_only_jumps, .impl, s, f, "L77-L135", [],
      "Non-interpolable to-animations take the to value."⟩,
    ⟨``no_source_no_motion, .impl, s, f, "L203-L246", ["animate.AnimateMotionElement"],
      "animateMotion without a path or values has no effect."⟩,
    ⟨``mpath_wins, .impl, s, f, "L248-L270", ["animate.AnimateMotionElement#1"],
      "mpath takes precedence over path and values."⟩,
    ⟨``path_beats_values, .impl, s, f, "L248-L270", ["animate.AnimateMotionElement#1"],
      "path takes precedence over values."⟩,
    ⟨``key_points_use_path, .impl, s, f, "L304-L315", ["animate.AnimateMotionElement"],
      "keyPoints sample along the path."⟩,
    ⟨``path_distance_bounded, .impl, s, f, "L317-L342", ["animate.AnimateMotionElement"],
      "The sampled distance stays on the path."⟩,
    ⟨``single_point_position, .impl, s, f, "L344-L387", [],
      "A single motion point is the position."⟩,
    ⟨``closed_path_no_drift, .impl, s, f, "L389-L401", ["animate.AdditionAttributes"],
      "Accumulating a closed motion does not drift."⟩,
    ⟨``discrete_motion_index_valid, .impl, s, f, "L409-L437", [],
      "Discrete motion picks a valid point."⟩,
    ⟨``tangent_nonzero, .impl, s, f, "L439-L456", ["animate.AnimateMotionElement"],
      "The motion tangent is never zero (auto-rotate stays defined)."⟩,
    ⟨``by_motion_relative, .impl, s, f, "L458-L518", ["animate.AnimateMotionElement"],
      "A by-only motion starts at the origin."⟩,
    ⟨``to_overrides_by, .impl, s, f, "L458-L518", [],
      "to overrides by for motion points."⟩,
    ⟨``path_commands_count, .impl, s, f, "L525-L537", [],
      "Generated motion path data has one command per point."⟩,
    ⟨``transform_string_needs_values, .impl, s, f, "L574-L595", ["animate.AnimateTransformElement"],
      "A transform string needs at least one number."⟩,
    ⟨``rotate_with_center, .impl, s, f, "L574-L595", ["animate.AnimateTransformElement"],
      "Three or more rotate numbers keep the centre."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerSampling
