import SvgSkiaLean.Core.Models.Rat

/-!
  # SvgSkiaLean.Core.Models.Color

  8-bit straight-alpha colors (`ShimSkiaSharp.SKColor`), normalised float colors
  (`SKColorF`) modelled exactly as `Rat ∈ [0,1]`, and premultiplied RGBA used by the
  backend-agnostic compositing semantics.
-/

namespace SvgSkiaLean.Core.Models.Color
open SvgSkiaLean.Core.Models.Rat

/-- `SKColor(red, green, blue, alpha)` byte channels. -/
structure Color8 where
  r : Fin 256
  g : Fin 256
  b : Fin 256
  a : Fin 256
  deriving Repr, DecidableEq, Inhabited

/-- Normalised channel value `c / 255` (`SKColor → SKColorF`). -/
def unit8 (c : Fin 256) : Rat := (c.val : Rat) / 255

/-- Straight-alpha normalised RGBA. -/
structure ColorF where
  r : Rat
  g : Rat
  b : Rat
  a : Rat
  deriving Repr, DecidableEq, Inhabited

def Color8.toF (c : Color8) : ColorF := ⟨unit8 c.r, unit8 c.g, unit8 c.b, unit8 c.a⟩

def InUnit (x : Rat) : Prop := 0 ≤ x ∧ x ≤ 1

def ColorF.Valid (c : ColorF) : Prop := InUnit c.r ∧ InUnit c.g ∧ InUnit c.b ∧ InUnit c.a

theorem unit8_in_unit (c : Fin 256) : InUnit (unit8 c) := by
  unfold InUnit unit8
  have h1 : (c.val : Rat) ≤ 255 := by
    have : c.val ≤ 255 := by omega
    exact_mod_cast this
  have h0 : (0 : Rat) ≤ (c.val : Rat) := Rat.natCast_nonneg
  constructor <;> grind

theorem color8_to_f_valid (c : Color8) : c.toF.Valid :=
  ⟨unit8_in_unit _, unit8_in_unit _, unit8_in_unit _, unit8_in_unit _⟩

/-- Byte quantisation used when SVG percentages/floats become `SKColor` channels:
    `round(clamp(v,0,1) * 255)` modelled with floor(x*255 + 1/2). -/
def quantize (v : Rat) : Nat := ((clamp 0 1 v) * 255 + 1 / 2).floor.toNat

theorem quantize_le_255 (v : Rat) : quantize v ≤ 255 := by
  unfold quantize
  have h1 : clamp 0 1 v ≤ 1 := clamp_le (by grind) v
  have h0 : 0 ≤ clamp 0 1 v := clamp_ge 0 1 v
  have hle : clamp 0 1 v * 255 + 1 / 2 < 256 := by grind
  have hf : ((clamp 0 1 v) * 255 + 1 / 2).floor < ((256 : Int)) := by
    rw [Rat.floor_lt_iff]; grind
  omega

/-- Premultiplied RGBA (`r,g,b ≤ a`). -/
structure Premul where
  r : Rat
  g : Rat
  b : Rat
  a : Rat
  deriving Repr, DecidableEq, Inhabited

def ColorF.premul (c : ColorF) : Premul := ⟨c.r * c.a, c.g * c.a, c.b * c.a, c.a⟩

def Premul.Valid (p : Premul) : Prop :=
  InUnit p.a ∧ 0 ≤ p.r ∧ p.r ≤ p.a ∧ 0 ≤ p.g ∧ p.g ≤ p.a ∧ 0 ≤ p.b ∧ p.b ≤ p.a

def Premul.transparent : Premul := ⟨0, 0, 0, 0⟩

theorem mul_le_of_le_one {x a : Rat} (_hx0 : 0 ≤ x) (hx1 : x ≤ 1) (ha : 0 ≤ a) : x * a ≤ a := by
  have := Rat.mul_le_mul_of_nonneg_right hx1 ha
  simpa using this

theorem premul_valid {c : ColorF} (h : c.Valid) : c.premul.Valid := by
  obtain ⟨⟨r0, r1⟩, ⟨g0, g1⟩, ⟨b0, b1⟩, ⟨a0, a1⟩⟩ := h
  refine ⟨⟨a0, a1⟩, Rat.mul_nonneg r0 a0, mul_le_of_le_one r0 r1 a0,
    Rat.mul_nonneg g0 a0, mul_le_of_le_one g0 g1 a0, Rat.mul_nonneg b0 a0, mul_le_of_le_one b0 b1 a0⟩

/-- Scale a premultiplied color by opacity `o ∈ [0,1]` (group/element opacity). -/
def Premul.scale (o : Rat) (p : Premul) : Premul := ⟨o * p.r, o * p.g, o * p.b, o * p.a⟩

theorem premul_scale_valid {o : Rat} {p : Premul} (ho : InUnit o) (hp : p.Valid) :
    (p.scale o).Valid := by
  obtain ⟨⟨a0, a1⟩, r0, r1, g0, g1, b0, b1⟩ := hp
  obtain ⟨o0, o1⟩ := ho
  unfold Premul.Valid Premul.scale InUnit
  refine ⟨⟨Rat.mul_nonneg o0 a0, ?_⟩, Rat.mul_nonneg o0 r0, ?_, Rat.mul_nonneg o0 g0, ?_,
    Rat.mul_nonneg o0 b0, ?_⟩
  · have := Rat.mul_le_mul_of_nonneg_left a1 o0; grind
  · exact Rat.mul_le_mul_of_nonneg_left r1 o0
  · exact Rat.mul_le_mul_of_nonneg_left g1 o0
  · exact Rat.mul_le_mul_of_nonneg_left b1 o0

theorem premul_scale_compose (o1 o2 : Rat) (p : Premul) :
    (p.scale o2).scale o1 = p.scale (o1 * o2) := by
  simp only [Premul.scale, Premul.mk.injEq]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

theorem premul_scale_one (p : Premul) : p.scale 1 = p := by
  cases p; simp only [Premul.scale]; grind

end SvgSkiaLean.Core.Models.Color
