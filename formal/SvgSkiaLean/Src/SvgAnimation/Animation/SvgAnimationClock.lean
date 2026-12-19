import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationClock.cs, SvgAnimationFrameState.cs, SvgNativeCompositionScene.cs — document clock.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationClock

/-- `Seek` clamps negative times to zero. -/
def seek (t : Int) : Int := if t < 0 then 0 else t

/-- `AdvanceBy` with saturation at `[0, Max]`. -/
def advance (max cur d : Int) : Int :=
  if 0 ≤ d then (if d ≥ max - cur then max else cur + d) else (if d ≤ -cur then 0 else cur + d)

theorem seek_nonneg (t : Int) : 0 ≤ seek t := by unfold seek; split <;> omega

theorem advance_in_range (max cur d : Int) (h0 : 0 ≤ cur) (h1 : cur ≤ max) :
    0 ≤ advance max cur d ∧ advance max cur d ≤ max := by
  unfold advance; split <;> split <;> omega

/-- Advancing by non-negative steps is monotone (time never goes backwards). -/
theorem advance_monotone (max cur d : Int) (hd : 0 ≤ d) (h1 : cur ≤ max) : cur ≤ advance max cur d := by
  unfold advance; simp [hd]; split <;> omega

/-- Saturating advances compose: two steps equal one combined step when no saturation occurs. -/
theorem advance_compose (max cur a b : Int) (ha : 0 ≤ a) (hb : 0 ≤ b) (h : cur + a + b < max) :
    advance max (advance max cur a) b = advance max cur (a + b) := by
  unfold advance; simp [ha, hb]; split <;> split <;> split <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationClock"
  [
    ⟨``seek_nonneg, .impl, s, "src/Svg.Animation/Animation/SvgAnimationClock.cs", "L19-L33", ["animate.Introduction"],
      "Clock time is never negative."⟩,
    ⟨``advance_in_range, .impl, s, "src/Svg.Animation/Animation/SvgAnimationClock.cs", "L35-L52", [],
      "Clock advances saturate within [0, MaxValue]."⟩,
    ⟨``advance_monotone, .impl, s, "src/Svg.Animation/Animation/SvgAnimationFrameState.cs", "L1-L162", ["animate.TimingAttributes"],
      "Non-negative advances never move time backwards."⟩,
    ⟨``advance_compose, .impl, s, "src/Svg.Animation/Animation/SvgNativeCompositionScene.cs", "L1-L68", [],
      "Unsaturated clock advances compose additively."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationClock
