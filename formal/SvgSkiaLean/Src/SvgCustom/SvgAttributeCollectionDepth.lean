import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/SvgAttributeCollection.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.SvgAttributeCollectionDepth

/-- `RemoveStaleRawTextDecoration`: the raw value is dropped exactly for `text-decoration`. -/
def removesRaw (name : String) : Bool := name == "text-decoration"

theorem removes_raw_spec (n : String) : removesRaw n = true ↔ n = "text-decoration" := by
  simp [removesRaw]

/-- `OnAttributeChanged`: `(invalidatesStyles, raisesEvent)`. -/
def onChanged (hasDocument hasHandler : Bool) : Bool × Bool := (hasDocument, hasHandler)

theorem on_changed_spec (d h : Bool) : (onChanged d h).1 = d ∧ (onChanged d h).2 = h := by simp [onChanged]

theorem custom_on_changed_spec (d h : Bool) : onChanged d h = (d, h) := rfl

/-- Custom attribute indexer: the change event fires for new keys and changed values only. -/
def setFires {V : Type} [DecidableEq V] (old : Option V) (new : V) : Bool :=
  match old with
  | some o => o != new
  | none => true

theorem set_fires_spec {V : Type} [DecidableEq V] (old : Option V) (new : V) :
    setFires old new = false ↔ old = some new := by
  cases old <;> simp [setFires]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgAttributeCollection"
  let f := "src/Svg.Custom/SvgAttributeCollection.cs"
  [ ⟨``removes_raw_spec, .impl, s, f, "L141-L147", [], "Only text-decoration clears the raw text-decoration value."⟩,
    ⟨``on_changed_spec, .impl, s, f, "L182-L188", [], "Attribute changes invalidate styles of attached elements and notify handlers."⟩,
    ⟨``set_fires_spec, .impl, s, f, "L203-L217", [], "Writing an unchanged custom attribute raises no event."⟩,
    ⟨``custom_on_changed_spec, .impl, s, f, "L222-L228", [], "Custom attribute changes invalidate styles and notify handlers."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SvgAttributeCollectionDepth
