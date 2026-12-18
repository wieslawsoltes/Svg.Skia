import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.11 `SVGPaint.setPaint(paintType, uri, rgbColor, iccColor)`

  The arguments must agree with the paint type: `uri` is non-null exactly when the type
  requires a URI, `rgbColor` is a string matching `<color>` exactly when it requires an
  RGBColor, `iccColor` a string matching `<icccolor>` exactly when it requires an
  SVGICCColor. Any other combination raises `SVG_INVALID_VALUE_ERR`; after a successful call
  the paint holds exactly the supplied components.
-/

namespace SvgSkiaLean.Spec.Painting.InterfaceSVGPaint

inductive PaintType
  | rgbColor | rgbColorIccColor | none | currentColor | uriNone | uriCurrentColor | uriRgbColor
  | uriRgbColorIccColor | uri
  deriving DecidableEq, Repr

def needsUri : PaintType → Bool
  | .uriNone | .uriCurrentColor | .uriRgbColor | .uriRgbColorIccColor | .uri => true
  | _ => false

def needsRgb : PaintType → Bool
  | .rgbColor | .rgbColorIccColor | .uriRgbColor | .uriRgbColorIccColor => true
  | _ => false

def needsIcc : PaintType → Bool
  | .rgbColorIccColor | .uriRgbColorIccColor => true
  | _ => false

structure Paint where
  paintType : PaintType
  uri : Option String
  rgb : Option String
  icc : Option String
  deriving DecidableEq, Repr

inductive SvgError | invalidValue
  deriving DecidableEq, Repr

/-- A component is required (then present and well-formed) or absent. -/
def agrees (required : Bool) (ok : String → Bool) : Option String → Bool
  | some s => required && ok s
  | none => !required

def setPaint (isColor isIcc : String → Bool) (pt : PaintType) (uri rgb icc : Option String) :
    Except SvgError Paint :=
  if agrees (needsUri pt) (fun _ => true) uri && agrees (needsRgb pt) isColor rgb &&
      agrees (needsIcc pt) isIcc icc
  then .ok ⟨pt, uri, rgb, icc⟩ else .error .invalidValue

theorem agrees_spec (req : Bool) (m : String → Bool) (v : Option String) (h : agrees req m v = true) :
    (req = true → ∃ s, v = some s ∧ m s = true) ∧ (req = false → v = none) := by
  cases v <;> cases req <;> simp_all [agrees]

theorem set_paint_invariants (isColor isIcc : String → Bool) (pt : PaintType)
    (uri rgb icc : Option String) (p : Paint) (h : setPaint isColor isIcc pt uri rgb icc = .ok p) :
    p = ⟨pt, uri, rgb, icc⟩ ∧ (uri.isSome ↔ needsUri pt = true) ∧
    (needsRgb pt = true → ∃ s, rgb = some s ∧ isColor s = true) ∧ (needsRgb pt = false → rgb = none) ∧
    (needsIcc pt = true → ∃ s, icc = some s ∧ isIcc s = true) ∧ (needsIcc pt = false → icc = none) := by
  unfold setPaint at h
  split at h
  · rename_i hc
    cases h
    simp only [Bool.and_eq_true] at hc
    obtain ⟨⟨hu, hr⟩, hi⟩ := hc
    have u := agrees_spec _ _ _ hu
    have r := agrees_spec _ _ _ hr
    have i := agrees_spec _ _ _ hi
    refine ⟨rfl, ?_, r.1, r.2, i.1, i.2⟩
    cases hn : needsUri pt
    · simp [u.2 hn]
    · obtain ⟨s, hs, -⟩ := u.1 hn; simp [hs]
  · cases h

theorem set_paint_examples :
    (setPaint (· == "red") (fun _ => false) .uri none none none).toOption = none ∧
    (setPaint (· == "red") (fun _ => false) .rgbColor none (some "red") none).toOption =
      some ⟨.rgbColor, none, some "red", none⟩ ∧
    (setPaint (· == "red") (fun _ => false) .rgbColor none (some "blue") none).toOption = none ∧
    (setPaint (· == "red") (fun _ => false) .none (some "#p") none none).toOption = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:painting.html#InterfaceSVGPaint"
  [ ⟨``set_paint_invariants, .spec, "Spec/Painting", a, "-",
      ["painting.InterfaceSVGPaint#1", "painting.InterfaceSVGPaint#2", "painting.InterfaceSVGPaint#3"],
      "setPaint succeeds only when uri/rgbColor/iccColor are present exactly as the type requires."⟩,
    ⟨``set_paint_examples, .spec, "Spec/Painting", a, "-",
      ["painting.InterfaceSVGPaint#1", "painting.InterfaceSVGPaint#2"],
      "Missing URIs, malformed colours and superfluous components are rejected."⟩ ]

end SvgSkiaLean.Spec.Painting.InterfaceSVGPaint
