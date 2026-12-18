import SvgSkiaLean.Spec.Painting.InterfaceSVGPaint

/-!
  # SVG 1.1 §4.5.6 `SVGColor.setColor(colorType, rgbColor, iccColor)`

  `rgbColor` must be a string matching `<color>` exactly when the colour type requires an
  RGBColor (null otherwise), and `iccColor` a string matching `<icccolor>` exactly when it
  requires an SVGICCColor (null otherwise); other combinations raise `SVG_INVALID_VALUE_ERR`.
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGColor

open SvgSkiaLean.Spec.Painting.InterfaceSVGPaint (agrees agrees_spec SvgError)

inductive ColorType | rgbColor | rgbColorIccColor | currentColor
  deriving DecidableEq, Repr

def needsRgb : ColorType → Bool | .currentColor => false | _ => true
def needsIcc : ColorType → Bool | .rgbColorIccColor => true | _ => false

structure SvgColor where
  colorType : ColorType
  rgb : Option String
  icc : Option String
  deriving DecidableEq, Repr

def setColor (isColor isIcc : String → Bool) (ct : ColorType) (rgb icc : Option String) :
    Except SvgError SvgColor :=
  if agrees (needsRgb ct) isColor rgb && agrees (needsIcc ct) isIcc icc then .ok ⟨ct, rgb, icc⟩
  else .error .invalidValue

theorem set_color_invariants (isColor isIcc : String → Bool) (ct : ColorType) (rgb icc : Option String)
    (c : SvgColor) (h : setColor isColor isIcc ct rgb icc = .ok c) :
    c = ⟨ct, rgb, icc⟩ ∧
    (needsRgb ct = true → ∃ s, rgb = some s ∧ isColor s = true) ∧ (needsRgb ct = false → rgb = none) ∧
    (needsIcc ct = true → ∃ s, icc = some s ∧ isIcc s = true) ∧ (needsIcc ct = false → icc = none) := by
  unfold setColor at h
  split at h
  · rename_i hc
    cases h
    simp only [Bool.and_eq_true] at hc
    have r := agrees_spec _ _ _ hc.1
    have i := agrees_spec _ _ _ hc.2
    exact ⟨rfl, r.1, r.2, i.1, i.2⟩
  · cases h

theorem set_color_examples :
    (setColor (· == "red") (fun _ => false) .currentColor (some "red") none).toOption = none ∧
    (setColor (· == "red") (fun _ => false) .rgbColor (some "red") none).toOption =
      some ⟨.rgbColor, some "red", none⟩ ∧
    (setColor (· == "red") (fun _ => false) .rgbColorIccColor (some "red") none).toOption = none := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:types.html#InterfaceSVGColor"
  [ ⟨``set_color_invariants, .spec, "Spec/Types", a, "-",
      ["types.InterfaceSVGColor#1", "types.InterfaceSVGColor#2"],
      "setColor succeeds only with rgbColor/iccColor present and well-formed exactly as required."⟩,
    ⟨``set_color_examples, .spec, "Spec/Types", a, "-",
      ["types.InterfaceSVGColor#1", "types.InterfaceSVGColor#2"],
      "Superfluous or missing colour components are rejected."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGColor
