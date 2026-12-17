import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.6 Accessing the background image

  `enable-background: new` starts a background canvas initialised to transparent black; every
  child is painted into it *in addition to* the target canvas. Where no background is
  available, `BackgroundImage`/`BackgroundAlpha` silently yield transparent black (Svg.Skia:
  `GetTransparentBlackImage` in SvgSceneFilterContext.cs).
-/

namespace SvgSkiaLean.Spec.Filters.AccessingBackgroundImage

/-- Paint every operation onto both the target and the background canvas. -/
def paintBoth {C : Type} (ops : List (C → C)) (target background : C) : C × C :=
  (ops.foldl (fun c op => op c) target, ops.foldl (fun c op => op c) background)

/-- Background input seen by a filter: the accumulated background, or transparent black. -/
def backgroundInput {C : Type} (transparent : C) (available : Bool) (bg : C) : C :=
  if available then bg else transparent

theorem background_canvas_rules {C : Type} (transparent target : C) (ops : List (C → C)) :
    (paintBoth ops target transparent).2 = ops.foldl (fun c op => op c) transparent ∧
    (paintBoth ops target transparent).1 = ops.foldl (fun c op => op c) target ∧
    paintBoth [] target transparent = (target, transparent) ∧
    backgroundInput transparent false (paintBoth ops target transparent).2 = transparent := by
  simp [paintBoth, backgroundInput]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``background_canvas_rules, .spec, "Spec/Filters", "spec:filters.html#AccessingBackgroundImage",
      "-", ["filters.AccessingBackgroundImage#2", "filters.AccessingBackgroundImage#3",
            "property.enable-background"],
      "enable-background:new paints children into a transparent background canvas too."⟩ ]

end SvgSkiaLean.Spec.Filters.AccessingBackgroundImage
