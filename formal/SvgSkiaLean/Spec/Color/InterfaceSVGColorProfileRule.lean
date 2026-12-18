import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.10 `SVGColorProfileRule`: conditional requirement

  Support for `SVGColorProfileRule` is required only of user agents that support styling with
  CSS: the set of required DOM interfaces is a function of the user agent's capabilities.
-/

namespace SvgSkiaLean.Spec.Color.InterfaceSVGColorProfileRule

inductive Iface | svgColorProfileElement | svgColorProfileRule | svgStylable
  deriving DecidableEq, Repr

structure Caps where
  css : Bool
  deriving DecidableEq, Repr

def requiredIfaces (c : Caps) : List Iface :=
  [.svgColorProfileElement, .svgStylable] ++ (if c.css then [.svgColorProfileRule] else [])

def conforms (c : Caps) (implemented : List Iface) : Bool :=
  (requiredIfaces c).all (· ∈ implemented)

theorem rule_required_iff_css (c : Caps) :
    Iface.svgColorProfileRule ∈ requiredIfaces c ↔ c.css = true := by
  cases c with | mk css => cases css <;> simp [requiredIfaces]

theorem non_css_agent_need_not_implement (impl : List Iface)
    (h : conforms ⟨true⟩ impl = true) :
    conforms ⟨false⟩ impl = true ∧ conforms ⟨false⟩ (impl.filter (· ≠ .svgColorProfileRule)) = true := by
  simp only [conforms, requiredIfaces, List.all_eq_true] at h ⊢
  refine ⟨fun x hx => h x (by simp at hx ⊢; grind), fun x hx => ?_⟩
  simp at hx
  rcases hx with rfl | rfl
  · simpa using h .svgColorProfileElement (by simp)
  · simpa using h .svgStylable (by simp)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:color.html#InterfaceSVGColorProfileRule"
  [ ⟨``rule_required_iff_css, .spec, "Spec/Color", a, "-", ["color.InterfaceSVGColorProfileRule#1"],
      "SVGColorProfileRule is required exactly for user agents that support CSS styling."⟩,
    ⟨``non_css_agent_need_not_implement, .spec, "Spec/Color", a, "-",
      ["color.InterfaceSVGColorProfileRule#1"],
      "A non-CSS user agent conforms without implementing SVGColorProfileRule."⟩ ]

end SvgSkiaLean.Spec.Color.InterfaceSVGColorProfileRule
