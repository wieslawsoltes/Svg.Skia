import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.Part03.cs, src/Svg.Animation/Animation/SvgAnimationController.cs — base values changed by script

  SVG 1.1 §19.5 (DOM animation example): an animation runs on the *current* base value, so a
  base value a script changes while the animation runs feeds the next frame. The controller keeps
  each animated attribute's base value on its `AnimationBinding`, read when the binding is built.
  `SKSvg.DispatchJavaScriptEvent` used to re-render after a mutating handler without rebuilding the
  bindings, so `to`, `by` and additive animations kept the old base value (#643). It now calls
  `RefreshBindings` first. That call rebuilds the bindings from the source document but keeps the
  clock and the recorded begin/end and event instances, which live on the controller.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgScriptBaseValueRefresh

/-- One animated attribute: the base value captured on its binding and a `to` target. -/
structure Binding where
  base : Int
  toValue : Int
  deriving DecidableEq

/-- The controller: bindings plus timing state recorded by events (kept across a refresh). -/
structure Controller where
  bindings : List Binding
  timingInstances : List Nat
  deriving DecidableEq

/-- A `to` animation at progress `p/q` (integer model of `base + (to - base) * p / q`). -/
def toFrame (b : Binding) (p q : Int) : Int := b.base + (b.toValue - b.base) * p / q

/-- `RefreshBindings`: re-read every base value from the (possibly mutated) source document. -/
def refresh (c : Controller) (dom : List Int) : Controller :=
  { c with bindings := (c.bindings.zip dom).map fun (b, v) => { b with base := v } }

/-- `DispatchJavaScriptEvent` after a handler: refresh only when the mutation version moved. -/
def afterHandler (c : Controller) (dom : List Int) (mutated : Bool) : Controller :=
  if mutated then refresh c dom else c

/-- The old behaviour: re-render with the bindings as they were. -/
def afterHandlerStale (c : Controller) (_dom : List Int) (_mutated : Bool) : Controller := c

/-- After a mutating handler, the binding carries the base value the script wrote. -/
theorem mutated_handler_reads_new_base (b : Binding) (t : List Nat) (v : Int) :
    afterHandler ⟨[b], t⟩ [v] true = ⟨[{ b with base := v }], t⟩ := rfl

/-- So the next frame of a `to` animation interpolates from the new base value. -/
theorem to_frame_uses_new_base (b : Binding) (t : List Nat) (v p q : Int) :
    (afterHandler ⟨[b], t⟩ [v] true).bindings.map (toFrame · p q) = [v + (b.toValue - v) * p / q] := rfl

/-- The regression test's numbers: base 0 → 100 by script, `to` 200, halfway → 150 (was 100). -/
theorem regression_example :
    (afterHandler ⟨[⟨0, 200⟩], []⟩ [100] true).bindings.map (toFrame · 1 2) = [150] ∧
    (afterHandlerStale ⟨[⟨0, 200⟩], []⟩ [100] true).bindings.map (toFrame · 1 2) = [100] := by
  decide

/-- A refresh keeps the clock-side timing instances (begin/end and event instances). -/
theorem refresh_keeps_timing (c : Controller) (dom : List Int) : (refresh c dom).timingInstances = c.timingInstances := rfl

/-- A handler that changed nothing leaves the controller untouched (early return). -/
theorem unmutated_handler_no_refresh (c : Controller) (dom : List Int) : afterHandler c dom false = c := rfl

/-- Refreshing against an unchanged document changes nothing. -/
theorem refresh_unchanged_dom_is_identity (c : Controller) :
    refresh c (c.bindings.map Binding.base) = c := by
  cases c with
  | mk bs t =>
    simp only [refresh, Controller.mk.injEq, and_true]
    induction bs with
    | nil => rfl
    | cons b bs ih => simp [ih]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.Model.Part03.cs"
  let r := ["animate.DOMAnimationExample#1", "animate.DOMAnimationExample"]
  [ ⟨``mutated_handler_reads_new_base, .impl, s, f, "L309-L322", r,
      "A mutating script handler rebuilds the animation bindings, re-reading base values (#643)."⟩,
    ⟨``to_frame_uses_new_base, .impl, s, f, "L309-L322", r,
      "The next to-animation frame interpolates from the base value the script wrote."⟩,
    ⟨``regression_example, .impl, s, f, "L309-L322", r,
      "Base 0→100 under to=200 at 50%: 150 after the fix, 100 before."⟩,
    ⟨``unmutated_handler_no_refresh, .perf, s, f, "L304-L307", [],
      "Handlers that mutate nothing skip the binding rebuild."⟩,
    ⟨``refresh_keeps_timing, .impl, "Svg.Animation/SvgAnimationController",
      "src/Svg.Animation/Animation/SvgAnimationController.cs", "L312-L327", r,
      "RefreshBindings keeps the clock and recorded timing instances."⟩,
    ⟨``refresh_unchanged_dom_is_identity, .impl, "Svg.Animation/SvgAnimationController",
      "src/Svg.Animation/Animation/SvgAnimationController.cs", "L312-L327", r,
      "Refreshing against an unchanged document leaves the base values as they were."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgScriptBaseValueRefresh
