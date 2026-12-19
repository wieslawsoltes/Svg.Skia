import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §7.14 The `svg:transform` attribute: precision scaling

  When a profile restricts numeric precision (modelled as integer coordinates), a map
  generator may add a scale factor `s` before rounding. The recovered CRS coordinate is then
  within `1 / (2 s)` of the original, so the scale needed depends on the CRS units: WGS84
  degrees need about `scale(100)` for 0.01° accuracy, whereas metre-based projected CRSs need
  no extra scaling for metre accuracy.
-/

namespace SvgSkiaLean.Spec.Coords.SVGGlobalTransformAttribute

def roundInt (x : Rat) : Int := (x + 1 / 2).floor

/-- Store `s · x` at integer precision and map it back with `svg:transform`'s scale. -/
def roundTrip (s x : Rat) : Rat := (roundInt (s * x) : Rat) / s

theorem round_trip_error (s x : Rat) (hs : s ≠ 0) :
    -(1 / 2) < s * (roundTrip s x - x) ∧ s * (roundTrip s x - x) ≤ 1 / 2 := by
  have h1 := Rat.floor_le (s * x + 1 / 2)
  have h2 := Rat.lt_floor_add_one (s * x + 1 / 2)
  have h3 : s * ((roundInt (s * x) : Rat) / s - x) = roundInt (s * x) - s * x := by grind
  simp only [roundTrip]
  rw [h3]
  simp only [roundInt] at *
  push_cast at h2
  constructor <;> grind

theorem scale_depends_on_crs :
    roundTrip 1 (4997 / 100) = 50 ∧ roundTrip 100 (4997 / 100) = 4997 / 100 ∧
    roundTrip 1 (5012344 / 10) = 501234 ∧ roundTrip 1 (5012344 / 10) - 5012344 / 10 = -(2 / 5) := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:coords.html#SVGGlobalTransformAttribute"
  [ ⟨``round_trip_error, .spec, "Spec/Coords", a, "-", ["coords.SVGGlobalTransformAttribute#1"],
      "Scaling by s before integer rounding bounds the recovered error by 1/(2s) CRS units."⟩,
    ⟨``scale_depends_on_crs, .spec, "Spec/Coords", a, "-", ["coords.SVGGlobalTransformAttribute#1"],
      "Degrees need scale(100) for 0.01 accuracy; metre CRSs are fine unscaled."⟩ ]

end SvgSkiaLean.Spec.Coords.SVGGlobalTransformAttribute
