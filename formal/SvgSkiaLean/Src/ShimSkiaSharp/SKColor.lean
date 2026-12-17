import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color

/-!
  # src/ShimSkiaSharp/SKColor.cs

  `SKColor` is four bytes with structural equality; the implicit conversion to `SKColorF`
  divides by 255. Hash: `((r*397 ^ g)*397 ^ b)*397 ^ a` (unchecked int arithmetic).
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKColor
open SvgSkiaLean.Core.Models.Color

/-- `implicit operator SKColorF(SKColor)` lands every channel in `[0,1]`. -/
theorem to_color_f_in_unit (c : Color8) : c.toF.Valid := color8_to_f_valid c

/-- `Equals` is component-wise byte equality (decidable, reflexive — no NaN possible). -/
theorem equals_iff_components (a b : Color8) :
    a = b ↔ a.r = b.r ∧ a.g = b.g ∧ a.b = b.b ∧ a.a = b.a := by
  cases a; cases b; simp

/-- The byte → unit conversion is injective, so no two distinct colors become the same `SKColorF`. -/
theorem to_color_f_injective (a b : Color8) (h : a.toF = b.toF) : a = b := by
  have key : ∀ x y : Fin 256, unit8 x = unit8 y → x = y := by
    intro x y hxy
    unfold unit8 at hxy
    have hx : ((x.val : Rat) / 255) * 255 = (y.val : Rat) / 255 * 255 := by rw [hxy]
    have e1 : ((x.val : Rat) / 255) * 255 = x.val := Rat.div_mul_cancel (by decide)
    have e2 : ((y.val : Rat) / 255) * 255 = y.val := Rat.div_mul_cancel (by decide)
    rw [e1, e2] at hx
    exact Fin.ext (by exact_mod_cast hx)
  cases a; cases b
  simp only [Color8.toF, ColorF.mk.injEq] at h
  obtain ⟨h1, h2, h3, h4⟩ := h
  simp [key _ _ h1, key _ _ h2, key _ _ h3, key _ _ h4]

/-- 32-bit model of the hash combiner `(h * 397) ^ x`. -/
def combine (h x : Nat) : Nat := ((h * 397) % 2 ^ 32) ^^^ x

def hash (c : Color8) : Nat := combine (combine (combine c.r.val c.g.val) c.b.val) c.a.val

/-- Hash is deterministic for equal colors (Equals/GetHashCode contract). -/
theorem hash_respects_equals (a b : Color8) (h : a = b) : hash a = hash b := by rw [h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKColor"
  let f := "src/ShimSkiaSharp/SKColor.cs"
  [ ⟨``to_color_f_in_unit, .impl, s, f, "L26-L33", ["color.ColorProperty", "types.BasicDataTypes"],
      "SKColor -> SKColorF conversion yields channels in [0,1]."⟩,
    ⟨``equals_iff_components, .impl, s, f, "L35-L41", [], "Equals is component-wise byte equality."⟩,
    ⟨``to_color_f_injective, .impl, s, f, "L26-L33", [], "SKColor -> SKColorF is injective."⟩,
    ⟨``hash_respects_equals, .impl, s, f, "L46-L56", [], "GetHashCode agrees with Equals."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKColor
