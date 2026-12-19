import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.7.1 `color-interpolation` and `color-interpolation-filters`

  Gradient interpolation / compositing (`color-interpolation`) and filter colour operations
  (`color-interpolation-filters`) run in the selected space: in `sRGB` directly on the encoded
  components, in `linearRGB` on linearised components (`toLin`), converting back afterwards.
  Svg.Skia selects `SKColorSpace.SrgbLinear` for `linearRGB` gradients
  (SvgScenePaintingService.cs) and honours `color-interpolation-filters` per primitive
  (SvgSceneFilterContext.cs).
-/

namespace SvgSkiaLean.Spec.Painting.ColorInterpolationProperties

inductive ColorSpace | sRGB | linearRGB
  deriving DecidableEq, Repr

/-- An invertible sRGB transfer function. -/
structure Transfer where
  toLin : Rat → Rat
  fromLin : Rat → Rat
  from_to : ∀ c, fromLin (toLin c) = c
  to_from : ∀ c, toLin (fromLin c) = c

def lerp (a b t : Rat) : Rat := a + (b - a) * t

/-- One colour component interpolated between two stops in the chosen space. -/
def interpolate (cs : ColorSpace) (T : Transfer) (a b t : Rat) : Rat :=
  match cs with
  | .sRGB => lerp a b t
  | .linearRGB => T.fromLin (lerp (T.toLin a) (T.toLin b) t)

theorem interpolation_space (T : Transfer) (cs : ColorSpace) (a b t : Rat) :
    interpolate cs T a b 0 = a ∧ interpolate cs T a b 1 = b ∧
    interpolate .sRGB T a b t = a + (b - a) * t ∧
    T.toLin (interpolate .linearRGB T a b t) = T.toLin a + (T.toLin b - T.toLin a) * t := by
  have e : T.toLin a + (T.toLin b - T.toLin a) = T.toLin b := by grind
  have e2 : a + (b - a) = b := by grind
  refine ⟨?_, ?_, rfl, by simp [interpolate, lerp, T.to_from]⟩ <;>
    cases cs <;> simp [interpolate, lerp, T.from_to, Rat.mul_zero, Rat.mul_one, Rat.add_zero, e, e2]

/-- A per-component filter operation evaluated in the chosen space. -/
def filterOp (cs : ColorSpace) (T : Transfer) (op : Rat → Rat) (c : Rat) : Rat :=
  match cs with
  | .sRGB => op c
  | .linearRGB => T.fromLin (op (T.toLin c))

theorem filter_operation_space (T : Transfer) (cs : ColorSpace) (op : Rat → Rat) (c : Rat) :
    filterOp cs T id c = c ∧ filterOp .sRGB T op c = op c ∧
    T.toLin (filterOp .linearRGB T op c) = op (T.toLin c) := by
  refine ⟨?_, rfl, by simp [filterOp, T.to_from]⟩
  cases cs <;> simp [filterOp, T.from_to]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let a := "spec:painting.html#ColorInterpolationProperties"
  [ ⟨``interpolation_space, .spec, s, a, "-",
      ["painting.ColorInterpolationProperties#1", "painting.ColorInterpolationProperties#2",
       "property.color-interpolation"],
      "Gradient interpolation runs on sRGB-encoded or on linearised components."⟩,
    ⟨``filter_operation_space, .spec, s, a, "-",
      ["painting.ColorInterpolationProperties#3", "painting.ColorInterpolationProperties#4",
       "property.color-interpolation-filters"],
      "Filter colour operations act on sRGB-encoded or on linearised components."⟩ ]

end SvgSkiaLean.Spec.Painting.ColorInterpolationProperties
