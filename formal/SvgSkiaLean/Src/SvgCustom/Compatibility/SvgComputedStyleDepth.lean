import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgComputedStyle.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleDepth

/-- `GetPropertyValueOrNull`. -/
def valueOrNull {V : Type} (found : Bool) (v : V) : Option V := if found then some v else none

theorem value_or_null_spec {V : Type} (found : Bool) (v w : V) :
    valueOrNull found v = some w ↔ found = true ∧ v = w := by
  cases found <;> simp [valueOrNull]

/-- `SvgElement.ComputedStyle`: the owner document's shared cache, or a private fresh cache. -/
inductive Source (D : Type) | document (d : D) | fresh deriving DecidableEq

def styleSource {D : Type} (owner : Option D) : Source D :=
  match owner with
  | some d => .document d
  | none => .fresh

theorem style_source_spec {D : Type} (owner : Option D) :
    (∀ d, owner = some d → styleSource owner = .document d) ∧ (owner = none → styleSource owner = .fresh) := by
  cases owner <;> simp [styleSource]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.cs"
  [ ⟨``value_or_null_spec, .impl, s, f, "L222-L225", [], "Missing computed properties read as null."⟩,
    ⟨``style_source_spec, .impl, s, f, "L935-L938", [], "Attached elements share the document style cache; detached ones get a fresh cache."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleDepth
