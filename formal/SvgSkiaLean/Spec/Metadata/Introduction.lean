import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §21.1 Metadata: introduction

  Metadata standards emerge over time; content creators should track them and include metadata
  that conforms to them. Conformance of a metadata block is relative to the set of known
  standards (vocabulary namespaces): adopting new standards never invalidates conforming
  content, and content using an emerging vocabulary conforms once that standard is tracked.
-/

namespace SvgSkiaLean.Spec.Metadata.Introduction

/-- Metadata statements as (vocabulary namespace, property). -/
abbrev Statement := String × String

def conformsTo (standards : List String) (md : List Statement) : Bool :=
  md.all fun s => standards.contains s.1

theorem tracking_standards_monotone (std std' : List String) (md : List Statement)
    (hs : ∀ x ∈ std, x ∈ std') (h : conformsTo std md = true) : conformsTo std' md = true := by
  simp only [conformsTo, List.all_eq_true, List.contains_iff_mem] at h ⊢
  exact fun s hm => hs _ (h s hm)

theorem emerging_standard_adopted (std : List String) (md : List Statement) (ns p : String)
    (h : conformsTo std md = true) :
    conformsTo (ns :: std) ((ns, p) :: md) = true ∧
    (ns ∉ std → conformsTo std ((ns, p) :: md) = false) := by
  refine ⟨?_, fun hn => by simp [conformsTo, hn]⟩
  simp only [conformsTo, List.all_eq_true, List.contains_iff_mem] at h ⊢
  intro s hs
  rcases List.mem_cons.mp hs with rfl | hs
  · simp
  · exact List.mem_cons_of_mem _ (h s hs)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:metadata.html#Introduction"
  [ ⟨``tracking_standards_monotone, .spec, "Spec/Metadata", a, "-", ["metadata.Introduction#1"],
      "Tracking more metadata standards keeps conforming content conforming."⟩,
    ⟨``emerging_standard_adopted, .spec, "Spec/Metadata", a, "-", ["metadata.Introduction#1"],
      "Metadata in an emerging vocabulary conforms once that standard is tracked."⟩ ]

end SvgSkiaLean.Spec.Metadata.Introduction
