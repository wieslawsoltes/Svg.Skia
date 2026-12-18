import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.5.29 `SVGZoomAndPan.zoomAndPan`

  The value must be one of the `SVG_ZOOMANDPAN_*` constants; it is invalid to set it to
  `SVG_ZOOMANDPAN_UNKNOWN` (0) or to any undefined value. The stored value is therefore always
  `DISABLE` (1) or `MAGNIFY` (2), which map back to the attribute keywords.
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGZoomAndPan

def disable : Nat := 1
def magnify : Nat := 2

/-- Setting the attribute; `readOnly` raises NO_MODIFICATION_ALLOWED_ERR. -/
def setZoomAndPan (readOnly : Bool) (v : Nat) : Except String Nat :=
  if readOnly then .error "NO_MODIFICATION_ALLOWED_ERR"
  else if v = disable ∨ v = magnify then .ok v else .error "SVG_INVALID_VALUE_ERR"

def keyword (v : Nat) : Option String :=
  if v = disable then some "disable" else if v = magnify then some "magnify" else none

theorem zoom_and_pan_constant (ro : Bool) (v w : Nat) (h : setZoomAndPan ro v = .ok w) :
    w = v ∧ (w = 1 ∨ w = 2) ∧ (keyword w).isSome := by
  unfold setZoomAndPan at h
  split at h
  · cases h
  split at h
  · rename_i hv; cases h
    rcases hv with rfl | rfl <;> simp [keyword, disable, magnify]
  · cases h

theorem unknown_rejected :
    (setZoomAndPan false 0).toOption = none ∧ (setZoomAndPan false 3).toOption = none ∧
    (setZoomAndPan false 2).toOption = some 2 ∧ (setZoomAndPan true 2).toOption = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:types.html#InterfaceSVGZoomAndPan"
  [ ⟨``zoom_and_pan_constant, .spec, "Spec/Types", a, "-", ["types.InterfaceSVGZoomAndPan#1"],
      "zoomAndPan only ever holds SVG_ZOOMANDPAN_DISABLE or SVG_ZOOMANDPAN_MAGNIFY."⟩,
    ⟨``unknown_rejected, .spec, "Spec/Types", a, "-", ["types.InterfaceSVGZoomAndPan#1"],
      "UNKNOWN and undefined values are rejected."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGZoomAndPan
