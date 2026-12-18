import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color

/-!
  # SvgSkiaLean.Backend.Compositing

  Backend-agnostic Porter–Duff compositing on premultiplied RGBA (`Premul`), exactly the
  algebra every SVG renderer must implement for `opacity`, group layers (`saveLayer`),
  masks and `feComposite`/`feBlend`. Any backend proving its blend kernel equals
  `porterDuff op` inherits every theorem here.
-/

namespace SvgSkiaLean.Backend.Compositing
open SvgSkiaLean.Core.Models.Color

/-- Porter–Duff operators supported by `SKBlendMode` (Clear..Modulate subset). -/
inductive PdOp
  | clear | src | dst | srcOver | dstOver | srcIn | dstIn | srcOut | dstOut
  | srcATop | dstATop | xor | plus
  deriving Repr, DecidableEq, Inhabited

/-- Fractions `(Fa, Fb)` of the Porter–Duff table: `co = Fa·Cs + Fb·Cd`. -/
def PdOp.factors (op : PdOp) (as ad : Rat) : Rat × Rat :=
  match op with
  | .clear => (0, 0)
  | .src => (1, 0)
  | .dst => (0, 1)
  | .srcOver => (1, 1 - as)
  | .dstOver => (1 - ad, 1)
  | .srcIn => (ad, 0)
  | .dstIn => (0, as)
  | .srcOut => (1 - ad, 0)
  | .dstOut => (0, 1 - as)
  | .srcATop => (ad, 1 - as)
  | .dstATop => (1 - ad, as)
  | .xor => (1 - ad, 1 - as)
  | .plus => (1, 1)

def porterDuff (op : PdOp) (s d : Premul) : Premul :=
  let (fa, fb) := op.factors s.a d.a
  ⟨fa * s.r + fb * d.r, fa * s.g + fb * d.g, fa * s.b + fb * d.b, fa * s.a + fb * d.a⟩

def over (s d : Premul) : Premul := porterDuff .srcOver s d

theorem over_transparent_left (d : Premul) : over Premul.transparent d = d := by
  cases d; simp only [over, porterDuff, PdOp.factors, Premul.transparent]; grind

theorem over_transparent_right (s : Premul) : over s Premul.transparent = s := by
  cases s; simp only [over, porterDuff, PdOp.factors, Premul.transparent]; grind

/-- Source-over is associative: group compositing order is irrelevant for nested `over`. -/
theorem over_assoc (a b c : Premul) : over (over a b) c = over a (over b c) := by
  cases a; cases b; cases c; simp only [over, porterDuff, PdOp.factors]; grind

/-- An opaque source hides the destination completely. -/
theorem over_opaque_src (s d : Premul) (h : s.a = 1) : over s d = s := by
  cases s; cases d; simp only [over, porterDuff, PdOp.factors] at *; subst h; grind

private theorem lin_bound {fa fb x y ax ay : Rat} (h0a : 0 ≤ fa) (h0b : 0 ≤ fb)
    (hx0 : 0 ≤ x) (hxa : x ≤ ax) (hy0 : 0 ≤ y) (hya : y ≤ ay) :
    0 ≤ fa * x + fb * y ∧ fa * x + fb * y ≤ fa * ax + fb * ay := by
  have h1 := Rat.mul_nonneg h0a hx0
  have h2 := Rat.mul_nonneg h0b hy0
  have h3 := Rat.mul_le_mul_of_nonneg_left hxa h0a
  have h4 := Rat.mul_le_mul_of_nonneg_left hya h0b
  constructor <;> grind

/-- Source-over preserves validity of premultiplied colors (channels ≤ alpha ≤ 1). -/
theorem over_valid {s d : Premul} (hs : s.Valid) (hd : d.Valid) : (over s d).Valid := by
  obtain ⟨⟨sa0, sa1⟩, sr0, sr1, sg0, sg1, sb0, sb1⟩ := hs
  obtain ⟨⟨da0, da1⟩, dr0, dr1, dg0, dg1, db0, db1⟩ := hd
  simp only [over, porterDuff, PdOp.factors, Premul.Valid, InUnit]
  have hf : (0 : Rat) ≤ 1 - s.a := by grind
  have hr := lin_bound (fa := 1) (by grind) hf sr0 sr1 dr0 dr1
  have hg := lin_bound (fa := 1) (by grind) hf sg0 sg1 dg0 dg1
  have hb := lin_bound (fa := 1) (by grind) hf sb0 sb1 db0 db1
  have ha0 := Rat.mul_nonneg hf da0
  have ha1 := Rat.mul_le_mul_of_nonneg_left da1 hf
  refine ⟨⟨?_, ?_⟩, hr.1, ?_, hg.1, ?_, hb.1, ?_⟩ <;> grind

/-- Group opacity (`saveLayer` with alpha `o`) ≠ per-element opacity when children overlap:
    the SVG rendering model requires the offscreen-group path. Concrete witness. -/
theorem group_opacity_ne_element_opacity :
    let red : Premul := ⟨1, 0, 0, 1⟩
    let blue : Premul := ⟨0, 0, 1, 1⟩
    let o : Rat := 1 / 2
    -- group: composite blue over red first, then fade
    (over (over blue red |>.scale o) Premul.transparent) ≠
    -- per element: fade each, composite
    (over (blue.scale o) (over (red.scale o) Premul.transparent)) := by
  simp only [over, porterDuff, PdOp.factors, Premul.scale, Premul.transparent, ne_eq,
    Premul.mk.injEq]
  intro h; obtain ⟨h1, _⟩ := h; grind

/-- Layer opacity distributes: fading a composite equals compositing faded layers only for
    `plus`; for `srcOver` the alpha channel agrees exactly when the destination is empty. -/
theorem fade_over_empty (o : Rat) (s : Premul) :
    (over s Premul.transparent).scale o = over (s.scale o) Premul.transparent := by
  cases s
  simp only [over, porterDuff, PdOp.factors, Premul.scale, Premul.transparent, Premul.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

theorem clear_is_transparent (s d : Premul) : porterDuff .clear s d = Premul.transparent := by
  simp only [porterDuff, PdOp.factors, Premul.transparent]; grind

theorem src_dst_projections (s d : Premul) : porterDuff .src s d = s ∧ porterDuff .dst s d = d := by
  cases s; cases d; simp only [porterDuff, PdOp.factors]; constructor <;> grind

/-- `xor` is symmetric under swapping source and destination. -/
theorem xor_symm (s d : Premul) : porterDuff .xor s d = porterDuff .xor d s := by
  simp only [porterDuff, PdOp.factors]; grind

/-- `dstIn` with a mask's alpha = masking by alpha (`mask` luminance already in `a`). -/
theorem dst_in_is_alpha_mask (m d : Premul) : porterDuff .dstIn m d = d.scale m.a := by
  simp only [porterDuff, PdOp.factors, Premul.scale]; grind

/-- Separable blend functions `B(cb, cs)` on straight (unpremultiplied) channels. -/
inductive BlendFn
  | normal | multiply | screen | darken | lighten | difference | exclusion
  deriving Repr, DecidableEq

def BlendFn.apply (f : BlendFn) (cb cs : Rat) : Rat :=
  match f with
  | .normal => cs
  | .multiply => cb * cs
  | .screen => cb + cs - cb * cs
  | .darken => if cb ≤ cs then cb else cs
  | .lighten => if cb ≤ cs then cs else cb
  | .difference => if cb ≤ cs then cs - cb else cb - cs
  | .exclusion => cb + cs - 2 * cb * cs

theorem blend_commutative (f : BlendFn) (hf : f ≠ .normal) (a b : Rat) :
    f.apply a b = f.apply b a := by
  cases f <;> simp only [BlendFn.apply] <;> (try exact absurd rfl hf) <;>
    (try split) <;> (try split) <;> grind

theorem multiply_white_identity (c : Rat) : BlendFn.multiply.apply 1 c = c := by
  simp only [BlendFn.apply]; grind

theorem screen_black_identity (c : Rat) : BlendFn.screen.apply 0 c = c := by
  simp only [BlendFn.apply]; grind

theorem blend_in_unit (f : BlendFn) {a b : Rat} (ha : InUnit a) (hb : InUnit b) :
    InUnit (f.apply a b) := by
  obtain ⟨a0, a1⟩ := ha; obtain ⟨b0, b1⟩ := hb
  have hab := Rat.mul_nonneg a0 b0
  have hab1 : a * b ≤ b := by
    have := Rat.mul_le_mul_of_nonneg_right a1 b0; grind
  have hab2 : a * b ≤ a := by
    have := Rat.mul_le_mul_of_nonneg_left b1 a0; grind
  have h1a : (0 : Rat) ≤ 1 - a := by grind
  have h1b : (0 : Rat) ≤ 1 - b := by grind
  have hp := Rat.mul_nonneg h1a h1b
  have hp2 : 0 ≤ (1 - a) * (1 - b) + a * b := by grind
  cases f <;> simp only [BlendFn.apply, InUnit] <;> (try split) <;> constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Backend/Compositing"
  let f := "src/ShimSkiaSharp/SKBlendMode.cs"
  [ ⟨``over_assoc, .backend, s, f, "L1-L36", ["masking.SimpleAlphaBlending", "render.Grouping"],
      "Premultiplied source-over is associative."⟩,
    ⟨``over_transparent_left, .backend, s, f, "L1-L36", ["masking.SimpleAlphaBlending"],
      "Transparent is a left unit of source-over."⟩,
    ⟨``over_transparent_right, .backend, s, f, "L1-L36", ["masking.SimpleAlphaBlending",
      "render.ClippingMaskingObjectOpacity#2", "render.FilteringPaintRegions#1", "conform.ConformingSVGViewers#9"],
      "Transparent is a right unit of source-over."⟩,
    ⟨``over_opaque_src, .backend, s, f, "L1-L36", ["masking.SimpleAlphaBlending"],
      "Opaque source fully hides destination."⟩,
    ⟨``over_valid, .backend, s, f, "L1-L36", ["masking.SimpleAlphaBlending", "conform.ConformingSVGViewers#9"],
      "Source-over preserves premultiplied validity."⟩,
    ⟨``group_opacity_ne_element_opacity, .backend, s, f, "L1-L36",
      ["masking.ObjectAndGroupOpacityProperties", "render.Grouping"],
      "Group opacity must be rendered via an offscreen layer (witness)."⟩,
    ⟨``fade_over_empty, .backend, s, f, "L1-L36", ["masking.ObjectAndGroupOpacityProperties"],
      "Fading a lone layer commutes with compositing onto empty."⟩,
    ⟨``clear_is_transparent, .backend, s, f, "L1-L36", [], "Clear yields transparent."⟩,
    ⟨``src_dst_projections, .backend, s, f, "L1-L36", [], "Src/Dst are projections."⟩,
    ⟨``xor_symm, .backend, s, f, "L1-L36", [], "Xor is symmetric."⟩,
    ⟨``dst_in_is_alpha_mask, .backend, s, f, "L1-L36", ["masking.Masking"],
      "DstIn with mask alpha equals alpha masking."⟩,
    ⟨``blend_commutative, .backend, s, f, "L1-L36", ["filters.feBlendElement"],
      "Separable blend functions other than normal are commutative."⟩,
    ⟨``multiply_white_identity, .backend, s, f, "L1-L36", ["filters.feBlendElement"],
      "Multiply by white is identity."⟩,
    ⟨``screen_black_identity, .backend, s, f, "L1-L36", ["filters.feBlendElement"],
      "Screen with black is identity."⟩,
    ⟨``blend_in_unit, .backend, s, f, "L1-L36", ["filters.feBlendElement"],
      "Blend functions keep channels in [0,1]."⟩ ]

end SvgSkiaLean.Backend.Compositing
