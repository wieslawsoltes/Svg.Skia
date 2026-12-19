import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Animation/SvgAnimationElement.Serialization.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationElementSerializationDepth

/-- `WriteAttributes` with a SMIL `fill`: buffered attributes minus any `fill`, then exactly one
    `fill="freeze|remove"` XML attribute. -/
def writeAttrs (attrs : List (String × String)) (freeze : Bool) : List (String × String) :=
  attrs.filter (fun a => a.1 != "fill") ++ [("fill", if freeze then "freeze" else "remove")]

theorem write_attrs_single_fill (attrs : List (String × String)) (freeze : Bool) :
    ((writeAttrs attrs freeze).filter (fun a => a.1 == "fill")).length = 1 := by
  simp only [writeAttrs, List.filter_append, List.length_append]
  have : (attrs.filter (fun a => a.1 != "fill")).filter (fun a => a.1 == "fill") = [] := by
    rw [List.filter_filter]
    apply List.filter_eq_nil_iff.2
    intro a _
    simp
  simp [this]

theorem write_attrs_keeps_others (attrs : List (String × String)) (freeze : Bool) (a : String × String)
    (ha : a ∈ attrs) (hn : a.1 ≠ "fill") : a ∈ writeAttrs attrs freeze := by
  simp [writeAttrs, ha, hn]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgAnimationElement.Serialization"
  let f := "src/Svg.Custom/Animation/SvgAnimationElement.Serialization.cs"
  [ ⟨``write_attrs_single_fill, .impl, s, f, "L10-L47", [], "Animation elements serialise exactly one SMIL fill attribute."⟩,
    ⟨``write_attrs_keeps_others, .impl, s, f, "L10-L47", [], "Other attributes are serialised unchanged."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationElementSerializationDepth
