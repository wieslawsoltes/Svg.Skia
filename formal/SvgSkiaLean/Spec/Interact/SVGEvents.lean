import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.2 `SVGLoad`: required versus optional external resources

  `SVGLoad` is triggered only when every referenced external resource that is *required* has
  been loaded, parsed and is ready to render; optional resources need not be ready.
-/

namespace SvgSkiaLean.Spec.Interact.SVGEvents

structure Resource where
  required : Bool
  ready : Bool
  deriving DecidableEq, Repr

def loadFires (rs : List Resource) : Bool := rs.all fun r => !r.required || r.ready

theorem load_waits_for_required (rs : List Resource) (h : loadFires rs = true) :
    ∀ r ∈ rs, r.required = true → r.ready = true := by
  intro r hr hreq
  simp only [loadFires, List.all_eq_true] at h
  have := h r hr
  simp_all

/-- Marking every optional resource as not ready never delays `SVGLoad`. -/
theorem optional_resources_irrelevant (rs : List Resource) :
    loadFires (rs.map fun r => if r.required then r else { r with ready := false }) = loadFires rs := by
  simp only [loadFires, List.all_map]
  apply List.all_congr rfl
  intro r
  by_cases h : r.required <;> simp [h]

theorem load_example :
    loadFires [⟨true, true⟩, ⟨false, false⟩] = true ∧ loadFires [⟨true, false⟩, ⟨false, true⟩] = false := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:interact.html#SVGEvents"
  [ ⟨``load_waits_for_required, .spec, "Spec/Interact", a, "-", ["interact.SVGEvents#1"],
      "SVGLoad fires only once every required external resource is ready."⟩,
    ⟨``optional_resources_irrelevant, .spec, "Spec/Interact", a, "-", ["interact.SVGEvents#2"],
      "Optional external resources do not have to be ready for SVGLoad."⟩,
    ⟨``load_example, .spec, "Spec/Interact", a, "-", ["interact.SVGEvents#1", "interact.SVGEvents#2"],
      "A pending required resource blocks SVGLoad; a pending optional one does not."⟩ ]

end SvgSkiaLean.Spec.Interact.SVGEvents
