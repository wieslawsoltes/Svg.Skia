import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.cs — timing instances, pointer events and
  `keyPoints`

  SVG 1.1 §19.2.8 / §19.2.12 / §16.3:
  * `begin` defines when an element begins: an offset value is a begin instance at that time; an
    event value adds an instance at the event time plus its offset;
  * when an event that an animation's `begin`/`end` listens to is dispatched, the corresponding
    instance time must be resolved (and acted upon);
  * `keyPoints` gives, for each `keyTimes` entry, how far along the motion path the element is.

  `ResolveTimingInstancesDetailed`: a non-event spec yields `ResolvedTimingInstance(spec.Offset)`;
  a pointer/access-key spec yields `eventTime + spec.Offset` for every recorded event time.
  `RecordPointerEvent(element, type, t)` records `max(t, 0)` under the element/event key only when
  some animation depends on that key (`_pointerEventDependencies`).
  `ResolveMotionProgress` (`keyPoints`, linear/spline) picks the segment with
  `ResolveInterpolatedSegment` (first `index` with `progress <= keyTimes[index + 1]`, local
  progress `(progress - start) / (end - start)` clamped to `[0, 1]`) and returns
  `Lerp(keyPoints[start], keyPoints[end], local)`; the distance is that fraction of the path
  length.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationTimingInstances

/-! ## Begin/end instances -/

/-- A begin/end spec: a plain offset, or an event on some key with an offset. -/
inductive Spec | offset (o : Rat) | event (key : Nat) (o : Rat)

/-- `ResolveTimingInstancesDetailed` for one spec. -/
def instancesOf (recorded : Nat → List Rat) : Spec → List Rat
  | .offset o => [o]
  | .event k o => (recorded k).map (· + o)

def instances (recorded : Nat → List Rat) (specs : List Spec) : List Rat :=
  specs.flatMap (instancesOf recorded)

/-- An offset `begin` value is a begin instance at exactly that time. -/
theorem offset_begin_instance (recorded : Nat → List Rat) (o : Rat) :
    o ∈ instances recorded [.offset o] := by simp [instances, instancesOf]

/-- `RecordPointerEvent`: record `max(t, 0)` when the key is a dependency, else ignore. -/
def record (deps : Nat → Bool) (recorded : Nat → List Rat) (key : Nat) (t : Rat) : Nat → List Rat :=
  fun k => if k = key ∧ deps key then recorded k ++ [if t < 0 then 0 else t] else recorded k

/-- Dispatching an event an animation listens to resolves a new instance time `t + offset`. -/
theorem event_resolves_instance (deps : Nat → Bool) (recorded : Nat → List Rat) (key : Nat)
    (t o : Rat) (ht : 0 ≤ t) (hd : deps key = true) (rest : List Spec) :
    t + o ∈ instances (record deps recorded key t) (.event key o :: rest) := by
  have : ¬ t < 0 := by grind
  simp [instances, instancesOf, record, hd, this]

/-- Events no animation listens to do not change any instance list. -/
theorem unlistened_event_ignored (deps : Nat → Bool) (recorded : Nat → List Rat) (key : Nat)
    (t : Rat) (hd : deps key = false) : record deps recorded key t = recorded := by
  funext k; simp [record, hd]

/-! ## keyPoints -/

def clamp01 (x : Rat) : Rat := if x < 0 then 0 else if x > 1 then 1 else x

def lerp (a b t : Rat) : Rat := a + (b - a) * t

/-- One `keyTimes` segment with its `keyPoints`. -/
structure Seg where
  t0 : Rat
  t1 : Rat
  p0 : Rat
  p1 : Rat

def interp (p : Rat) (s : Seg) : Rat :=
  lerp s.p0 s.p1 (if s.t1 > s.t0 then clamp01 ((p - s.t0) / (s.t1 - s.t0)) else 0)

/-- The segment search of `ResolveInterpolatedSegment` followed by the `Lerp` of
    `ResolveMotionProgress`. -/
def motionFraction (p : Rat) : List Seg → Rat
  | [] => 0
  | [s] => interp p s
  | s :: rest => if p ≤ s.t1 then interp p s else motionFraction p rest

/-- At the end time of the segment that is reached, the element is at that segment's end key
    point (the keyPoints value of the corresponding keyTimes entry). -/
theorem at_key_time_end (s : Seg) (rest : List Seg) (h : s.t0 < s.t1) :
    motionFraction s.t1 (s :: rest) = s.p1 := by
  have hc : clamp01 ((s.t1 - s.t0) / (s.t1 - s.t0)) = 1 := by
    have hne : s.t1 - s.t0 ≠ 0 := by grind
    have : (s.t1 - s.t0) / (s.t1 - s.t0) = 1 := by grind
    rw [this]; simp only [clamp01]; decide
  cases rest <;> simp [motionFraction, interp, h, hc, lerp] <;> grind

/-- At the start time of a segment the element is at its start key point. -/
theorem at_key_time_start (s : Seg) (rest : List Seg) (h : s.t0 < s.t1) :
    motionFraction s.t0 (s :: rest) = s.p0 := by
  have hle : s.t0 ≤ s.t1 := by grind
  have hc : clamp01 ((s.t0 - s.t0) / (s.t1 - s.t0)) = 0 := by
    have : (s.t0 - s.t0) / (s.t1 - s.t0) = 0 := by grind
    rw [this]; simp only [clamp01]; decide
  cases rest <;> simp [motionFraction, interp, h, hle, hc, lerp] <;> grind

/-- Past a segment's end time, the next segment is used. -/
theorem later_segment (p : Rat) (s s' : Seg) (rest : List Seg) (h : s.t1 < p) :
    motionFraction p (s :: s' :: rest) = motionFraction p (s' :: rest) := by
  have : ¬ p ≤ s.t1 := by grind
  simp [motionFraction, this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  [ ⟨``offset_begin_instance, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L412-L416",
      ["animate.TimingAttributes#1", "attribute.begin"],
      "An offset begin value is a begin instance at that time."⟩,
    ⟨``event_resolves_instance, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part01.cs", "L168-L185",
      ["interact.event-processing#2", "animate.TimingAttributes#1"],
      "A dispatched event an animation listens to resolves the instance time t + offset."⟩,
    ⟨``unlistened_event_ignored, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part01.cs", "L168-L185", ["interact.event-processing", "interact.event-processing#2"],
      "Events that no begin/end value listens to are ignored."⟩,
    ⟨``at_key_time_end, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part05.cs", "L268-L298",
      ["animate.AnimateMotionElement#1", "attribute.keyPoints"],
      "At a keyTimes entry the element is at the corresponding keyPoints fraction."⟩,
    ⟨``at_key_time_start, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs", "L403-L450", ["animate.AnimateMotionElement#1"],
      "At a segment's start keyTime the element is at the segment's start key point."⟩,
    ⟨``later_segment, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs", "L428-L450", ["animate.AnimateMotionElement#1"],
      "Progress past a keyTime moves on to the next keyTimes/keyPoints segment."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationTimingInstances
