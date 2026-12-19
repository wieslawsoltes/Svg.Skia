import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationController.Part10.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart10Depth

/-- `AreLegalAnimationValues`: every listed value must be legal (#621). -/
def allLegal (legal : String → Bool) (values : List String) : Bool := values.all legal

theorem all_legal_iff (legal : String → Bool) (values : List String) :
    allLegal legal values = true ↔ ∀ v ∈ values, legal v = true := by
  simp [allLegal]

/-- `IsLegalPaintValue`: the value must parse as a paint, and a colour must not be the empty
    colour (an unparsable colour). -/
inductive Paint | colour (empty : Bool) | server

def legalPaint (parsed : Option Paint) : Bool :=
  match parsed with
  | some (.colour e) => !e
  | some .server => true
  | none => false

theorem legal_paint_iff (parsed : Option Paint) :
    legalPaint parsed = true ↔ parsed = some .server ∨ parsed = some (.colour false) := by
  cases parsed with
  | none => simp [legalPaint]
  | some p => cases p with
    | colour e => cases e <;> simp [legalPaint]
    | server => simp [legalPaint]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part10.cs"
  [ ⟨``all_legal_iff, .impl, s, f, "L78-L89", [], "An animation's values are legal exactly when each one is."⟩,
    ⟨``legal_paint_iff, .impl, s, f, "L160-L171", [], "A paint value is legal when it parses and is not the empty colour."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart10Depth
