import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.DomLists

/-!
  # SVG 1.1 §19.4 Animation DOM: `ElementTimeControl`, `TimeEvent`, `SVGAnimationElement`

  * `beginElement()` ≡ `beginElementAt(0)`: the element begins at `now + offset` (an
    `indefinite`-begin element can only be started this way); `endElement()` likewise;
  * `getSimpleDuration()` raises `NOT_SUPPORTED_ERR` for an indefinite simple duration;
  * `TimeEvent.detail` is the repeat iteration for `repeatEvent`;
  * script-based (DOM) animation writes `baseVal`; without SMIL animation the presentation value
    (`animVal`) follows it immediately.
-/

namespace SvgSkiaLean.Spec.Animate.Dom
open SvgSkiaLean.Spec.Types.DomLists

structure TimeState where
  now : Rat
  begins : List Rat
  ends : List Rat

def beginElementAt (s : TimeState) (offset : Rat) : TimeState := { s with begins := (s.now + offset) :: s.begins }
def beginElement (s : TimeState) : TimeState := beginElementAt s 0
def endElementAt (s : TimeState) (offset : Rat) : TimeState := { s with ends := (s.now + offset) :: s.ends }

theorem begin_element_rules (s : TimeState) (o : Rat) :
    (beginElementAt s o).begins.head? = some (s.now + o) ∧
    beginElement s = beginElementAt s 0 ∧ (endElementAt s o).ends.head? = some (s.now + o) := by
  simp [beginElementAt, beginElement, endElementAt]

/-- `getSimpleDuration`: `none` models `NOT_SUPPORTED_ERR` (indefinite). -/
def getSimpleDuration (dur : Option Rat) : Option Rat := dur

/-- `getCurrentTime - getStartTime` is the elapsed active time. -/
def elapsed (now start : Rat) : Rat := now - start

theorem animation_element_queries (d n st : Rat) :
    getSimpleDuration none = none ∧ getSimpleDuration (some d) = some d ∧
    elapsed n st + st = n := by
  simp only [getSimpleDuration, elapsed]; refine ⟨trivial, trivial, ?_⟩; grind

/-- `repeatEvent` detail = iteration number reached. -/
def repeatDetail (d t : Rat) : Int := (t / d).floor

theorem repeat_detail_example (d : Rat) (hd : 0 < d) : repeatDetail d (2 * d) = 2 := by
  simp only [repeatDetail]
  have : 2 * d / d = ((2 : Int) : Rat) := by grind
  rw [this, Rat.floor_intCast]

/-- Script-driven animation: each write sets `baseVal`; with no SMIL animation the displayed
    value is the latest write. -/
theorem dom_animation_visible (v w : Rat) :
    ((Animated.mk v none).setBase w).animVal = w := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  [ ⟨``begin_element_rules, .spec, s, "spec:animate.html#InterfaceElementTimeControl", "-",
      ["animate.InterfaceElementTimeControl", "animate.DOMInterfaces"],
      "beginElementAt/endElementAt schedule at now + offset; beginElement = beginElementAt(0)."⟩,
    ⟨``animation_element_queries, .spec, s, "spec:animate.html#InterfaceSVGAnimationElement", "-",
      ["animate.InterfaceSVGAnimationElement"],
      "getSimpleDuration raises for indefinite durations; elapsed time is now - start."⟩,
    ⟨``repeat_detail_example, .spec, s, "spec:animate.html#InterfaceTimeEvent", "-",
      ["animate.InterfaceTimeEvent", "attribute.onrepeat"],
      "TimeEvent.detail of a repeat event is the iteration reached."⟩,
    ⟨``dom_animation_visible, .spec, s, "spec:animate.html#DOMAnimationExample", "-",
      ["animate.DOMAnimationExample"],
      "Script animation writes baseVal; without SMIL animation animVal follows."⟩ ]

end SvgSkiaLean.Spec.Animate.Dom
