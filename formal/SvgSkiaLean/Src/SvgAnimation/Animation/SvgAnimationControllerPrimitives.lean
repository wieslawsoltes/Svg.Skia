import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerApply

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part09.cs (+ Part03 leftover) — primitives

  Additive transform composition (`CombineTransformValue`: base then animated, SVG 1.1 §19.2.10
  `additive="sum"` on `animateTransform` post-multiplies), base-value resolution, pointer event type
  mapping, access-key normalisation, attribute string conversion, saturating `Multiply`,
  `Min/MaxDuration` with indefinite durations, `ClampIterationIndex`, `Clamp01`, and disposal guards.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPrimitives

open SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerApply

/-- `CombineTransformValue` on trimmed values (`none` = blank). -/
def combine (base anim : Option String) : String :=
  match anim with
  | none => ""
  | some a => match base with | some b => b ++ " " ++ a | none => a

theorem combine_blank_animation (b : Option String) : combine b none = "" := rfl

theorem combine_without_base (a : String) : combine none (some a) = a := rfl

theorem combine_base_first (a b : String) : combine (some b) (some a) = b ++ " " ++ a := rfl

/-- `ResolveCurrentComposedBaseValue`: the composed value wins over the binding's base. -/
def composedBase (current fallback : Option String) : Option String := current <|> fallback

theorem composed_wins (c : String) (f : Option String) : composedBase (some c) f = some c := rfl

/-- `TryResolveAdditiveBaseValue`: succeeds only with a non-blank base. -/
def additiveBase (current fallback : Option String) : Option String := composedBase current fallback

theorem no_base_no_additive : additiveBase none none = none := rfl

/-- `ToTimingEventType`: pointer events map one-to-one. -/
inductive Pointer | move | press | release | enter | leave | wheel | click
  deriving DecidableEq, Repr

def timingCode : Pointer → Nat
  | .move => 0 | .press => 1 | .release => 2 | .enter => 3 | .leave => 4 | .wheel => 5 | .click => 6

theorem timing_event_injective (a b : Pointer) (h : timingCode a = timingCode b) : a = b := by
  cases a <;> cases b <;> simp_all [timingCode]

/-- `TryNormalizeAccessKey`: trimmed, upper-cased, non-empty. -/
def normalizeAccessKey (trimmedUpper : String) (blank : Bool) : Option String :=
  if blank ∨ trimmedUpper.isEmpty then none else some trimmedUpper

theorem blank_access_key_rejected (s : String) : normalizeAccessKey s true = none := by
  simp [normalizeAccessKey]

/-- `ConvertAttributeValueToString`: null stays null, strings pass through. -/
def toStr (v : Option (Sum String Nat)) (show_ : Nat → String) : Option String :=
  v.map fun | .inl s => s | .inr n => show_ n

theorem null_attribute_null (f : Nat → String) : toStr none f = none := rfl

theorem string_attribute_verbatim (s : String) (f : Nat → String) : toStr (some (.inl s)) f = some s := rfl

/-- `Multiply`: non-positive factors or durations give 0; overflow saturates at `max`. -/
def multiply (maxTicks dur : Nat) (factor : Int) : Nat :=
  if factor ≤ 0 ∨ dur = 0 then 0 else min maxTicks (dur * factor.toNat)

theorem multiply_saturates (m d : Nat) (f : Int) : multiply m d f ≤ m := by
  unfold multiply; split <;> omega

theorem multiply_nonpositive (m d : Nat) (f : Int) (h : f ≤ 0) : multiply m d f = 0 := by
  simp [multiply, h]

/-- `MinDuration` / `MaxDuration` with `none` = indefinite. -/
def minDuration (l : Option Nat) (r : Nat) : Option Nat := some ((l.map (min · r)).getD r)
def maxDuration (l : Option Nat) (r : Nat) : Option Nat := l.map (max · r)

theorem min_with_indefinite (r : Nat) : minDuration none r = some r := rfl

theorem max_with_indefinite (r : Nat) : maxDuration none r = none := rfl

theorem min_le (l r : Nat) : ∃ m, minDuration (some l) r = some m ∧ m ≤ l ∧ m ≤ r := ⟨min l r, by simp [minDuration], by omega, by omega⟩

theorem max_ge (l r : Nat) : ∃ m, maxDuration (some l) r = some m ∧ l ≤ m ∧ r ≤ m := ⟨max l r, by simp [maxDuration], by omega, by omega⟩

/-- `ClampIterationIndex` into `[0, int.MaxValue]`. -/
def clampIteration (maxInt : Nat) (i : Int) : Nat := if i ≤ 0 then 0 else min maxInt i.toNat

theorem clamp_iteration_bounds (m : Nat) (i : Int) : clampIteration m i ≤ m := by
  unfold clampIteration; split <;> omega

/-- `Clamp01` (scaled to `[0, 100]`). -/
def clamp01 (v : Int) : Int := if v < 0 then 0 else if v > 100 then 100 else v

theorem clamp01_range (v : Int) : 0 ≤ clamp01 v ∧ clamp01 v ≤ 100 := by
  unfold clamp01; split <;> (try split) <;> omega

theorem clamp01_idempotent (v : Int) : clamp01 (clamp01 v) = clamp01 v := by
  unfold clamp01; split <;> (try split) <;> simp <;> omega

/-- `ThrowIfDisposed`: operations proceed only on a live controller. -/
def guard (disposed : Bool) : Except Unit Unit := if disposed then .error () else .ok ()

theorem disposed_throws : guard true = .error () := rfl

/-- `TryResolveCurrentInterval`: an active interval is reported active, a frozen one only with
    `fill="freeze"` (otherwise the animation has no effect). -/
theorem current_interval_cases (a f : Bool) :
    currentState true a f = (if a then .active else if f then .frozen else .none) := by
  cases a <;> cases f <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part09.cs"
  [ ⟨``combine_blank_animation, .impl, s, f, "L16-L29", ["animate.AdditionAttributes"],
      "A blank animated transform composes to nothing."⟩,
    ⟨``combine_without_base, .impl, s, f, "L16-L29", ["animate.AdditionAttributes"],
      "Without a base value the animated transform is used alone."⟩,
    ⟨``combine_base_first, .impl, s, f, "L16-L29", ["animate.AnimateTransformElement"],
      "additive=sum appends the animated transform after the base transform."⟩,
    ⟨``composed_wins, .impl, s, f, "L31-L39", ["animate.AdditionAttributes"],
      "The composed (lower-priority) value is the additive base."⟩,
    ⟨``no_base_no_additive, .impl, s, f, "L41-L60", ["animate.AdditionAttributes"],
      "Without a base value additive animation adds nothing."⟩,
    ⟨``timing_event_injective, .impl, s, f, "L73-L86", ["animate.TimingAttributes#1"],
      "Pointer event types map one-to-one to timing events."⟩,
    ⟨``blank_access_key_rejected, .impl, s, f, "L98-L108", ["animate.TimingAttributes#1"],
      "Blank access keys are rejected."⟩,
    ⟨``null_attribute_null, .impl, s, f, "L137-L149", [],
      "A null attribute value converts to null."⟩,
    ⟨``string_attribute_verbatim, .impl, s, f, "L137-L149", [],
      "String attribute values convert verbatim."⟩,
    ⟨``multiply_saturates, .impl, s, f, "L161-L175", [],
      "Duration multiplication saturates instead of overflowing."⟩,
    ⟨``multiply_nonpositive, .impl, s, f, "L161-L175", [],
      "Non-positive factors give a zero duration."⟩,
    ⟨``min_with_indefinite, .impl, s, f, "L177-L185", ["animate.TimingAttributes"],
      "The minimum with an indefinite duration is the finite one."⟩,
    ⟨``min_le, .impl, s, f, "L177-L185", [],
      "MinDuration is a lower bound of both operands."⟩,
    ⟨``max_with_indefinite, .impl, s, f, "L187-L195", ["animate.TimingAttributes"],
      "The maximum with an indefinite duration stays indefinite."⟩,
    ⟨``max_ge, .impl, s, f, "L187-L195", [],
      "MaxDuration is an upper bound of both operands."⟩,
    ⟨``clamp_iteration_bounds, .impl, s, f, "L197-L207", [],
      "Iteration indexes are clamped into the int range."⟩,
    ⟨``clamp01_range, .impl, s, f, "L209-L222", [],
      "Clamp01 stays in [0, 1]."⟩,
    ⟨``clamp01_idempotent, .impl, s, f, "L209-L222", [],
      "Clamp01 is idempotent."⟩,
    ⟨``disposed_throws, .impl, s, f, "L224-L230", [],
      "A disposed controller rejects operations."⟩,
    ⟨``current_interval_cases, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L364-L387", ["animate.TimingAttributes#3"],
      "The current interval is active, frozen (fill=freeze) or absent."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPrimitives
