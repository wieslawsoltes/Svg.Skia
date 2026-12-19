import SvgSkiaLean.Spec.Struct.ExternalResourcesRequired

/-!
  # SVG 1.1 Chapter 5 Document structure: §5.9 overview

  The chapter's §5.9 ("Specifying whether external resources are required for proper
  rendering") reduces to one dichotomy: a document whose required resources are all ready
  loads, starts its timeline and renders progressively; otherwise none of these happen.
-/

namespace SvgSkiaLean.Spec.Struct.Chapter

open SvgSkiaLean.Spec.Struct.ExternalResourcesRequired

theorem required_resources_gate_rendering (anyERR : Bool) (rs : List Res) :
    (svgLoadFires anyERR rs = timelineBegins anyERR rs) ∧
    (progressiveRendering anyERR rs = true ↔
      ∀ r ∈ rs, required anyERR r = true → r.status = .ready) := by
  refine ⟨rfl, ?_⟩
  simp only [progressiveRendering, allRequiredReady, List.all_eq_true, Bool.or_eq_true,
    Bool.not_eq_true', beq_iff_eq]
  constructor
  · intro h r hr hreq; rcases h r hr with h1 | h1
    · simp [h1] at hreq
    · exact h1
  · intro h r hr
    cases hq : required anyERR r
    · exact Or.inl rfl
    · exact Or.inr (h r hr hq)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``required_resources_gate_rendering, .spec, "Spec/Struct", "spec:struct.html#Chapter", "-",
      ["struct.Chapter#1", "struct.ExternalResourcesRequired#1"],
      "Rendering, SVGLoad and the timeline proceed exactly when all required resources are ready."⟩ ]

end SvgSkiaLean.Spec.Struct.Chapter
