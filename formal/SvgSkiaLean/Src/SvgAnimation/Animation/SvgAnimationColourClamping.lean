import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part06.cs, Part08.cs, Part02.cs — colour clamping, accumulation, animatable attributes

  **Late clamping** (animate.AnimateColorElement#1, implnote.RangeClamping#1). The spec asks user
  agents to clamp colour values as late as possible, because intermediate values may be out of
  range. In Svg.Skia every colour contribution is non-negative, so it makes no difference that
  components are clamped after each interpolation, accumulation and additive step:
  - parsing clamps components to 0–255, as Chrome does: `by="rgb(-150,0,0)"` contributes nothing;
  - interpolating between in-range values stays in range;
  - accumulation adds a non-negative end value or `by` offset;
  - `additive="sum"` adds a non-negative value.

  With non-negative steps, clamping after each step equals clamping once at presentation
  (`early_equals_late`). Chrome shows the same result: accumulation beyond 255 is clamped at
  presentation to `rgb(255,160,0)`.

  **SMIL accumulation** (fixed here, Chrome-verified). Iteration `i` shows `f(t) + i·f(end)`.
  Svg.Skia used to add `i·(end − start)`, so `from="10" to="50"` repeated 3 times ended at 130
  instead of Chrome's 150. `TryApplyAccumulation` and `TryApplyTransformAccumulation` now add the
  end value, and the `by` offset for `by`-only animations, which build on the base value.

  **Animatable attributes** (animate.TargetAttributes#2). `IsNonAnimatableAttribute` drops
  animations of `id`, `xml:*`, conditional-processing attributes, `version`/`baseProfile`/... and
  event handlers, as Chrome does. `style` is not animatable either (SVG 1.1 and Chrome agree), so an
  animation of `style` is ignored.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationColourClamping

def clamp (x : Nat) : Nat := min 255 x

/-- Clamping after every non-negative step. -/
def early (start : Nat) (steps : List Nat) : Nat := steps.foldl (fun acc s => clamp (acc + s)) (clamp start)

/-- Clamping once, at presentation time. -/
def late (start : Nat) (steps : List Nat) : Nat := clamp (start + steps.sum)

/-- With non-negative contributions, clamping early equals clamping as late as possible. -/
theorem early_equals_late (start : Nat) (steps : List Nat) : early start steps = late start steps := by
  unfold early late
  induction steps generalizing start with
  | nil => simp
  | cons s rest ih =>
    simp only [List.foldl_cons, List.sum_cons]
    have h : clamp (clamp start + s) = clamp (start + s) := by unfold clamp; omega
    rw [h, ih (start + s)]
    unfold clamp; omega

/-- Chrome's accumulation probe: (100,40,0) four times clamps to (255,160,0). -/
theorem accumulation_probe : late 0 [100, 100, 100, 100] = 255 ∧ late 0 [40, 40, 40, 40] = 160 := by decide

/-- SMIL accumulation: f(t) + i * increment, where the increment is the end value (or the by
    offset when the animation builds on the base value). -/
def accumulate (buildsOnBase : Bool) (start finish current : Int) (i : Nat) : Int :=
  current + i * (if buildsOnBase then finish - start else finish)

theorem from_to_accumulates_end_value : accumulate false 10 50 50 2 = 150 := by decide
theorem mid_iteration_value : accumulate false 10 50 30 2 = 130 := by decide
theorem by_only_accumulates_offset : accumulate true 10 50 50 2 = 130 := by decide

/-- Non-animatable attributes yield no binding. -/
def nonAnimatable : List String :=
  ["id", "xml:base", "xml:lang", "xml:space", "lang", "requiredFeatures", "requiredExtensions",
   "systemLanguage", "externalResourcesRequired", "version", "baseProfile", "contentScriptType",
   "contentStyleType", "zoomAndPan", "style"]

def binds (attr : String) : Bool := !nonAnimatable.contains attr

theorem id_not_animated : binds "id" = false := by decide
theorem system_language_not_animated : binds "systemLanguage" = false := by decide
theorem class_animated : binds "class" = true := by decide
theorem style_not_animated : binds "style" = false := by decide

/-- Event handler attributes: "on" followed by ASCII lower-case letters only. -/
def isEventHandler (name : List Char) : Bool :=
  match name with
  | 'o' :: 'n' :: rest => !rest.isEmpty && rest.all (fun c => 'a' ≤ c && c ≤ 'z')
  | _ => false

theorem onclick_is_event_handler : isEventHandler "onclick".toList = true := by decide
theorem opacity_is_not_event_handler : isEventHandler "opacity".toList = false := by decide
theorem on_prefix_with_capitals_kept : isEventHandler "onX".toList = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let r := ["animate.AnimateColorElement#1", "implnote.RangeClamping#1"]
  [ ⟨``early_equals_late, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part08.cs", "L146-L156", r,
      "Per-step clamping of non-negative colour contributions equals clamping as late as possible."⟩,
    ⟨``accumulation_probe, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs", "L294-L359", r,
      "Accumulation beyond 255 is clamped once, as in Chrome."⟩,
    ⟨``from_to_accumulates_end_value, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs", "L294-L359",
      ["animate.AdditionAttributes"], "accumulate=sum builds on the end value (SMIL, Chrome)."⟩,
    ⟨``mid_iteration_value, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs", "L294-L359",
      ["animate.AdditionAttributes"], "Mid-iteration: f(t) + i * f(end) (Chrome)."⟩,
    ⟨``by_only_accumulates_offset, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs", "L361-L400",
      ["animate.AdditionAttributes"], "by-only animations accumulate the by offset (Chrome)."⟩,
    ⟨``id_not_animated, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L433-L450",
      ["animate.TargetAttributes#2"], "Animations of id are dropped, as in Chrome."⟩,
    ⟨``system_language_not_animated, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L433-L450",
      ["animate.TargetAttributes#2"], "Animations of conditional-processing attributes are dropped, as in Chrome."⟩,
    ⟨``onclick_is_event_handler, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L452-L463",
      ["animate.TargetAttributes#2"], "Event handler attributes (on + lower-case letters) are not animated."⟩,
    ⟨``opacity_is_not_event_handler, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L452-L463",
      ["animate.TargetAttributes#2"], "Ordinary attributes starting with o are not mistaken for handlers."⟩,
    ⟨``style_not_animated, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L433-L440",
      ["animate.TargetAttributes#2"], "An animation of the style attribute is ignored (SVG 1.1 and Chrome)."⟩,
    ⟨``class_animated, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L433-L450",
      ["animate.TargetAttributes#2"], "class remains animatable (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationColourClamping
