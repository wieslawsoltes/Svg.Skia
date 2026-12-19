import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationController.Part09.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart09Depth

/-- `TryResolveAdditiveBaseValue`: the base is the composed value, else the base attribute, else
    empty; an additive animation proceeds only with a non-blank base. -/
def baseOf (composed base : Option String) : String := (composed.orElse fun _ => base).getD ""

def additiveBase (composed base : Option String) (blank : String → Bool) : Bool × String :=
  if blank (baseOf composed base) then (false, "") else (true, baseOf composed base)

theorem additive_base_spec (composed base : Option String) (blank : String → Bool) :
    ((additiveBase composed base blank).1 = true ↔ blank (baseOf composed base) = false) ∧
    ((additiveBase composed base blank).1 = false → (additiveBase composed base blank).2 = "") := by
  unfold additiveBase
  cases h : blank (baseOf composed base) <;> simp

/-- `ThrowIfDisposed`. -/
def checkDisposed (disposed : Bool) : Except String Unit :=
  if disposed then .error "ObjectDisposedException" else .ok ()

theorem check_disposed_spec (d : Bool) : (checkDisposed d = .ok ()) ↔ d = false := by
  cases d <;> simp [checkDisposed]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part09.cs"
  [ ⟨``additive_base_spec, .impl, s, f, "L41-L60", [], "Additive animation needs a non-blank composed or authored base value."⟩,
    ⟨``check_disposed_spec, .impl, s, f, "L224-L230", [], "A disposed controller rejects every call."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart09Depth
