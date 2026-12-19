import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationController.Part08.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart08Depth

inductive Paint (C : Type) where
  | none | inherit | notSet
  | deferred (resolved : Option C)
  | colour (c : C)
  | other

/-- `TryGetColor(SvgPaintServer, owner)`: `none`/`inherit`/unset have no colour; a deferred server
    is resolved against the style owner; a colour server gives its colour. -/
def tryPaintColor {C : Type} (p : Paint C) (hasOwner : Bool) : Option C :=
  match p with
  | .deferred r => if hasOwner then r else Option.none
  | .colour c => some c
  | _ => Option.none

theorem try_paint_color_spec {C : Type} (c : C) (r : Option C) (o : Bool) :
    tryPaintColor (Paint.none : Paint C) o = Option.none ∧ tryPaintColor (Paint.inherit : Paint C) o = Option.none ∧
    tryPaintColor (Paint.notSet : Paint C) o = Option.none ∧ tryPaintColor (Paint.colour c) o = some c ∧
    tryPaintColor (Paint.deferred r) true = r ∧ tryPaintColor (Paint.deferred r) false = Option.none := by
  simp [tryPaintColor]

/-- `TryGetColor(object, owner)`: paint servers and strings are understood, anything else is not. -/
inductive Obj (C : Type) where
  | paint (p : Paint C)
  | str (parsed : Option C)
  | other

def tryObjColor {C : Type} (v : Obj C) (hasOwner : Bool) : Option C :=
  match v with
  | .paint p => tryPaintColor p hasOwner
  | .str parsed => parsed
  | .other => Option.none

theorem try_obj_color_spec {C : Type} (p : Paint C) (parsed : Option C) (o : Bool) :
    tryObjColor (.paint p) o = tryPaintColor p o ∧ tryObjColor (.str parsed) o = parsed ∧
    tryObjColor (Obj.other : Obj C) o = Option.none := by
  simp [tryObjColor]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part08.cs"
  [ ⟨``try_obj_color_spec, .impl, s, f, "L214-L226", [], "Colours are read from paint servers and strings only."⟩,
    ⟨``try_paint_color_spec, .impl, s, f, "L228-L256", [], "none/inherit/unset paints have no colour; deferred paints need a style owner."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart08Depth
