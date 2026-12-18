import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/TransformsService.cs — `CalculateRect(SvgAspectRatio, srcRect, destRect)`
  and externals/SVG/Source/DataTypes/SvgAspectRatioConverter.cs (`<meetOrSlice>`)

  SVG 1.1 §7.8: for `image`, `preserveAspectRatio` fits the referenced image into the reference
  rectangle: `none` stretches it to the rectangle, `meet` scales uniformly by the smaller factor
  (the whole image is visible), `slice` by the larger one (the rectangle is covered), and
  `<align>` places it. `defer` is parsed (`SvgAspectRatio.Defer`) but never read, so referenced
  content without its own `preserveAspectRatio` is processed normally. The converter accepts only
  `meet` or `slice` after the align value (anything else throws and the attribute is dropped).

  The model works on one axis pair with `sx = dw / sw`, `sy = dh / sh`, as in the C#.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.TransformsServiceImageRect

def rmin (a b : Rat) : Rat := if a ≤ b then a else b

theorem mul_le_mul_pos (c a b : Rat) (h : 0 < c) (hab : a ≤ b) : c * a ≤ c * b := by
  have : 0 ≤ c * (b - a) := Rat.mul_nonneg (by grind) (by grind)
  grind
def rmax (a b : Rat) : Rat := if a ≤ b then b else a

/-- The uniform scale chosen by `CalculateRect` (`Math.Min`/`Math.Max` of the two factors). -/
def scale (slice : Bool) (sx sy : Rat) : Rat := if slice then rmax sx sy else rmin sx sy

/-- Placed width and height of the image: `srcRect.Width * fScale`, `srcRect.Height * fScale`. -/
def placed (slice : Bool) (sw sh dw dh : Rat) : Rat × Rat :=
  let s := scale slice (dw / sw) (dh / sh)
  (sw * s, sh * s)

/-- `meet`: the whole image fits in the reference rectangle. -/
theorem meet_fits (sw sh dw dh : Rat) (hw : 0 < sw) (hh : 0 < sh) :
    (placed false sw sh dw dh).1 ≤ dw ∧ (placed false sw sh dw dh).2 ≤ dh := by
  have ex : sw * (dw / sw) = dw := by grind
  have ey : sh * (dh / sh) = dh := by grind
  simp only [placed, scale, rmin, Bool.false_eq_true, ite_false]
  split
  · rename_i hab
    exact ⟨by rw [ex]; grind, by have := mul_le_mul_pos sh _ _ hh hab; grind⟩
  · rename_i hab
    exact ⟨by have := mul_le_mul_pos sw (dh / sh) (dw / sw) hw (Rat.le_of_lt (Rat.not_le.mp hab)); grind, by rw [ey]; grind⟩

/-- `slice`: the image covers the reference rectangle. -/
theorem slice_covers (sw sh dw dh : Rat) (hw : 0 < sw) (hh : 0 < sh) :
    dw ≤ (placed true sw sh dw dh).1 ∧ dh ≤ (placed true sw sh dw dh).2 := by
  have ex : sw * (dw / sw) = dw := by grind
  have ey : sh * (dh / sh) = dh := by grind
  simp only [placed, scale, rmax, ite_true]
  split
  · rename_i hab
    exact ⟨by have := mul_le_mul_pos sw _ _ hw hab; grind, by rw [ey]; grind⟩
  · rename_i hab
    exact ⟨by rw [ex]; grind, by have := mul_le_mul_pos sh (dh / sh) (dw / sw) hh (Rat.le_of_lt (Rat.not_le.mp hab)); grind⟩

/-- Uniform scaling: the image keeps its aspect ratio (`meet` and `slice`). -/
theorem aspect_preserved (slice : Bool) (sw sh dw dh : Rat) :
    (placed slice sw sh dw dh).1 * sh = (placed slice sw sh dw dh).2 * sw := by
  simp only [placed]; grind

/-- `xMid*`: the image is centred horizontally in the reference rectangle. -/
def xOffsetMid (dw w : Rat) : Rat := (dw - w) / 2

theorem mid_centered (dl dw w : Rat) :
    (dl + xOffsetMid dw w) + w / 2 = dl + dw / 2 := by
  unfold xOffsetMid; grind

/-! ## `defer` is never consulted -/

/-- The aspect ratio used for an `image`: always the element's own (`defer` ignored). -/
def effectiveAlign {A : Type} (own : A) (_defer : Bool) (_referenced : Option A) : A := own

/-- Content lacking `preserveAspectRatio` is processed normally (the image's own value). -/
theorem defer_without_referenced_value {A : Type} (own : A) (d : Bool) :
    effectiveAlign own d none = own := rfl

/-! ## `<meetOrSlice>` parsing -/

inductive Parsed | meet | slice | error
  deriving DecidableEq, Repr

/-- The `switch (sParts[nAlignIndex])` of `SvgPreserveAspectRatioConverter`. -/
def meetOrSlice : Option String → Parsed
  | none => .meet
  | some "meet" => .meet
  | some "slice" => .slice
  | some _ => .error

theorem meet_or_slice_only (t : String) (h1 : t ≠ "meet") (h2 : t ≠ "slice") :
    meetOrSlice (some t) = .error := by
  unfold meetOrSlice; split <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/TransformsService"
  let file := "src/Svg.Model/Services/TransformsService.cs"
  [ ⟨``meet_fits, .impl, s, file, "L562-L583",
      ["coords.PreserveAspectRatioAttribute#1", "attribute.preserveAspectRatio"],
      "meet: the referenced image fits inside the image's reference rectangle."⟩,
    ⟨``slice_covers, .impl, s, file, "L562-L583", ["coords.PreserveAspectRatioAttribute#1"],
      "slice: the referenced image covers the reference rectangle."⟩,
    ⟨``aspect_preserved, .impl, s, file, "L562-L633", ["coords.PreserveAspectRatioAttribute#1"],
      "meet/slice keep the image's aspect ratio."⟩,
    ⟨``mid_centered, .impl, s, file, "L590-L606", ["coords.PreserveAspectRatioAttribute#1"],
      "xMid alignment centres the image horizontally."⟩,
    ⟨``defer_without_referenced_value, .impl, s, file, "L562-L633",
      ["coords.PreserveAspectRatioAttribute#3"],
      "Without a referenced preserveAspectRatio the image's own value is processed normally."⟩,
    ⟨``meet_or_slice_only, .impl, "Svg.Custom/SvgAspectRatioConverter",
      "externals/SVG/Source/DataTypes/SvgAspectRatioConverter.cs", "L44-L57",
      ["coords.PreserveAspectRatioAttribute#5"],
      "Only meet or slice are accepted after the align value."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.TransformsServiceImageRect
