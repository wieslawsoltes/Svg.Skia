import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.Model.Part03.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgModelPart03Depth

/-- `ReplaceAnimationController`: `(subscribed, disposed, scriptHostTarget)`. -/
def replaceController {C : Type} (existing new : Option C) (hasRuntime : Bool) :
    Option C × List C × Option (Option C) :=
  (new, existing.toList, if hasRuntime then some new else none)

theorem replace_controller_spec {C : Type} (old new : Option C) (rt : Bool) :
    (replaceController old new rt).1 = new ∧ (replaceController old new rt).2.1 = old.toList ∧
    ((replaceController old new rt).2.2 = some new ↔ rt = true) := by
  cases rt <;> simp [replaceController]

/-- Replacing twice disposes exactly the controller installed in between. -/
theorem replace_controller_chain {C : Type} (old mid new : Option C) (rt : Bool) :
    (replaceController (replaceController old mid rt).1 new rt).2.1 = mid.toList := rfl

/-- `NormalizeAnimationEventElement`. -/
theorem normalize_event_element_spec {E : Type} (normalize : E → E) (e : Option E) :
    (e.map normalize).isNone = e.isNone := by
  cases e <;> rfl

/-- Script `beginElement` / `endElement`: `(scheduled, timelineNotified)`. -/
def scheduleFromScript (scheduled : Bool) : Bool × Bool := (scheduled, scheduled)

theorem begin_element_spec (s : Bool) :
    (scheduleFromScript s).2 = true ↔ (scheduleFromScript s).1 = true := by simp [scheduleFromScript]

theorem end_element_spec (s : Bool) :
    (scheduleFromScript s).1 = s ∧ ((scheduleFromScript s).2 = false → s = false) := by
  simp [scheduleFromScript]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.Model.Part03"
  let f := "src/Svg.Skia/SKSvg.Model.Part03.cs"
  [ ⟨``replace_controller_spec, .impl, s, f, "L46-L64", [], "Replacing the controller disposes the old one, subscribes the new one and rewires the script host."⟩,
    ⟨``replace_controller_chain, .impl, s, f, "L46-L64", [], "Each installed controller is disposed by the next replacement."⟩,
    ⟨``normalize_event_element_spec, .impl, s, f, "L429-L432", [], "Normalizing keeps null elements null and others present."⟩,
    ⟨``begin_element_spec, .impl, s, f, "L501-L510", [], "Script beginElement notifies the timeline exactly when scheduled."⟩,
    ⟨``end_element_spec, .impl, s, f, "L512-L521", [], "Script endElement notifies the timeline exactly when scheduled."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgModelPart03Depth
