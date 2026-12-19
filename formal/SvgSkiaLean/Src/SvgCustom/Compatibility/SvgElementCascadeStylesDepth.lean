import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgElement.CascadeStyles.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementCascadeStylesDepth

/-- `AddCompatibilityStyle`: presentation attributes (`presAttr`) are stored at specificity 1;
    a later value at the same specificity replaces the earlier one. -/
def normalizeSpecificity (presAttr s : Int) : Int := if s = presAttr then 1 else s

def addStyle (presAttr : Int) (rules : Int → Option String) (s : Int) (v : String) : Int → Option String :=
  fun k => if k = normalizeSpecificity presAttr s then some v else rules k

theorem add_style_spec (presAttr : Int) (rules : Int → Option String) (s : Int) (v : String) :
    addStyle presAttr rules s v (normalizeSpecificity presAttr s) = some v ∧
    (∀ k, k ≠ normalizeSpecificity presAttr s → addStyle presAttr rules s v k = rules k) := by
  refine ⟨by simp [addStyle], fun k hk => by simp [addStyle, hk]⟩

theorem pres_attr_specificity (presAttr : Int) : normalizeSpecificity presAttr presAttr = 1 := by
  simp [normalizeSpecificity]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElement.CascadeStyles"
  let f := "src/Svg.Custom/Compatibility/SvgElement.CascadeStyles.cs"
  [ ⟨``add_style_spec, .impl, s, f, "L9-L23", [], "A style rule replaces only the value at its own specificity."⟩,
    ⟨``pres_attr_specificity, .impl, s, f, "L9-L23", [], "Presentation attributes cascade at specificity 1."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementCascadeStylesDepth
