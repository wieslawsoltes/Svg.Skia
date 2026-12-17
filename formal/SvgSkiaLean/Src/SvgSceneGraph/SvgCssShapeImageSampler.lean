import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgCssShapeImageSampler.cs — PNG alpha sampling for CSS shapes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgCssShapeImageSampler

/-- PNG color type → bytes per pixel (8-bit): gray 1, RGB 3, palette 1, gray+alpha 2, RGBA 4. -/
def bpp : Nat → Nat
  | 0 => 1 | 2 => 3 | 3 => 1 | 4 => 2 | 6 => 4 | _ => 0

theorem bpp_png_table : [0, 2, 3, 4, 6].map bpp = [1, 3, 1, 2, 4] ∧ bpp 1 = 0 ∧ bpp 5 = 0 := by decide

def intMax : Nat := 2 ^ 31 - 1

/-- `TryGetImageSampleSize` accepts only when `w·h`, `w·bpp` and `(w·bpp + 1)·h` fit in `int`;
    then all three casts are exact (no overflow in buffer sizing). -/
def accepted (w h b : Nat) : Bool :=
  0 < w && 0 < h && 0 < b && decide (w * h ≤ intMax) && decide (w * b ≤ intMax) && decide ((w * b + 1) * h ≤ intMax)

theorem accepted_sizes_fit (w h b : Nat) (ha : accepted w h b = true) :
    w * h ≤ intMax ∧ (w * b + 1) * h ≤ intMax ∧ w * h ≤ (w * b + 1) * h := by
  simp [accepted] at ha
  obtain ⟨⟨⟨⟨⟨_, _⟩, hb⟩, h1⟩, _⟩, h3⟩ := ha
  refine ⟨h1, h3, ?_⟩
  apply Nat.mul_le_mul_right
  have : 1 ≤ b := hb
  have : w ≤ w * b := Nat.le_mul_of_pos_right w hb
  omega

/-- Raw scanline size includes one filter byte per row. -/
theorem raw_includes_filter_bytes (w h b : Nat) : (w * b + 1) * h = w * b * h + h := by
  rw [Nat.add_mul, Nat.one_mul]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgCssShapeImageSampler"
  [
    ⟨``bpp_png_table, .impl, s, "src/Svg.SceneGraph/SvgCssShapeImageSampler.cs", "L291-L303", ["masking.Masking"],
      "PNG color types map to the correct bytes per pixel."⟩,
    ⟨``accepted_sizes_fit, .memory, s, "src/Svg.SceneGraph/SvgCssShapeImageSampler.cs", "L305-L340", [],
      "Accepted PNG sample sizes never overflow int buffers."⟩,
    ⟨``raw_includes_filter_bytes, .impl, s, "src/Svg.SceneGraph/SvgCssShapeImageSampler.cs", "L305-L340", [],
      "Raw PNG size includes one filter byte per scanline."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgCssShapeImageSampler
