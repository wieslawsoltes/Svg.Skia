import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.5.5 `SVGAnimatedEnumeration`

  Used for animatable attributes whose value must be a constant of a particular enumeration:
  setting `baseVal` to anything but one of the defined constants (`0` = UNKNOWN included) is
  rejected, so `baseVal` and — when not animated — `animVal` are always defined constants.
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGAnimatedEnumeration

inductive DomError | noModificationAllowed | invalidValue
  deriving DecidableEq, Repr

structure AnimEnum where
  constants : List Nat
  baseVal : Nat
  anim : Option Nat
  readOnly : Bool
  deriving DecidableEq, Repr

def animVal (e : AnimEnum) : Nat := e.anim.getD e.baseVal

def setBaseVal (e : AnimEnum) (v : Nat) : Except DomError AnimEnum :=
  if e.readOnly then .error .noModificationAllowed
  else if v ≠ 0 ∧ v ∈ e.constants then .ok { e with baseVal := v } else .error .invalidValue

theorem enumeration_constant (e e' : AnimEnum) (v : Nat) (h : setBaseVal e v = .ok e') :
    e'.baseVal = v ∧ v ∈ e.constants ∧ v ≠ 0 ∧ (e'.anim = none → animVal e' = v) := by
  unfold setBaseVal at h
  split at h
  · cases h
  · split at h
    · rename_i hv; cases h; exact ⟨rfl, hv.2, hv.1, fun ha => by simp only at ha; simp [animVal, ha]⟩
    · cases h

theorem non_constant_rejected (e : AnimEnum) (v : Nat) (h : v ∉ e.constants) :
    ∃ err, setBaseVal e v = .error err := by
  unfold setBaseVal
  split
  · exact ⟨_, rfl⟩
  · have hc : ¬(v ≠ 0 ∧ v ∈ e.constants) := fun hc => h hc.2
    simp only [hc, ite_false]; exact ⟨_, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:types.html#InterfaceSVGAnimatedEnumeration"
  [ ⟨``enumeration_constant, .spec, "Spec/Types", a, "-", ["types.InterfaceSVGAnimatedEnumeration#1"],
      "A successfully set enumeration value is a defined, non-UNKNOWN constant."⟩,
    ⟨``non_constant_rejected, .spec, "Spec/Types", a, "-", ["types.InterfaceSVGAnimatedEnumeration#1"],
      "Values outside the enumeration are rejected."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGAnimatedEnumeration
