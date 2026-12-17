import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/SvgAttributeCollection.cs — attribute values and inheritance.
-/

namespace SvgSkiaLean.Src.SvgCustom.SvgAttributeCollection

/-- `GetInheritedAttribute`: own value, else (if inheritable) the parent's, else the default;
    `inherit` forces the parent's value. -/
def get (default : Nat) : List (Option (Option Nat)) → Bool → Nat
  | [], _ => default
  | none :: rest, inherited => if inherited then get default rest true else default
  | some none :: rest, _ => get default rest true
  | some (some v) :: _, _ => v

theorem own_value_wins (d v : Nat) (rest : List (Option (Option Nat))) (b : Bool) : get d (some (some v) :: rest) b = v := rfl
theorem inherited_from_parent (d v : Nat) : get d [none, some (some v)] true = v := rfl
theorem not_inherited_default (d v : Nat) : get d [none, some (some v)] false = d := rfl
theorem explicit_inherit (d v : Nat) : get d [some none, some (some v)] false = v := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgAttributeCollection"
  [
    ⟨``own_value_wins, .impl, s, "src/Svg.Custom/SvgAttributeCollection.cs", "L29-L99", ["styling.Inheritance"],
      "An element's own attribute value wins."⟩,
    ⟨``inherited_from_parent, .impl, s, "src/Svg.Custom/SvgAttributeCollection.cs", "L46-L99", ["styling.Inheritance", "propidx.Chapter"],
      "Inherited properties take the parent's computed value."⟩,
    ⟨``not_inherited_default, .impl, s, "src/Svg.Custom/SvgAttributeCollection.cs", "L46-L99", ["styling.Inheritance"],
      "Non-inherited properties fall back to the initial value."⟩,
    ⟨``explicit_inherit, .impl, s, "src/Svg.Custom/SvgAttributeCollection.cs", "L113-L139", ["styling.Inheritance"],
      "The inherit keyword takes the parent's value."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SvgAttributeCollection
