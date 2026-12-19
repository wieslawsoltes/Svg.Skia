import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color

/-!
  # SVG 1.1 §14.2 Simple alpha compositing and §14.5 object/group opacity

  Premultiplied source-over exactly as printed:
  `Ca' = 1 - (1 - Ea)(1 - Ca)`, `Cr' = (1 - Ea)·Cr + Er` (and likewise g, b).
  It is associative with the transparent color as two-sided unit and preserves valid
  premultiplied colors. `opacity` on a group is applied to the offscreen group result, which
  is *not* the same as applying it to each child.
-/

namespace SvgSkiaLean.Spec.Masking.Compositing
open SvgSkiaLean.Core.Models.Color

/-- Source-over: element `e` blended onto canvas `c` (premultiplied). -/
def srcOver (e c : Premul) : Premul :=
  ⟨(1 - e.a) * c.r + e.r, (1 - e.a) * c.g + e.g, (1 - e.a) * c.b + e.b,
   1 - (1 - e.a) * (1 - c.a)⟩

/-- The printed alpha formula equals the usual `Ea + (1 - Ea)·Ca`. -/
theorem alpha_formula (e c : Premul) : (srcOver e c).a = e.a + (1 - e.a) * c.a := by
  simp only [srcOver]; grind

theorem src_over_assoc (a b c : Premul) : srcOver a (srcOver b c) = srcOver (srcOver a b) c := by
  simp only [srcOver, Premul.mk.injEq]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

theorem src_over_transparent (e : Premul) :
    srcOver e Premul.transparent = e ∧ srcOver Premul.transparent e = e := by
  obtain ⟨r, g, b, a⟩ := e
  simp only [srcOver, Premul.transparent, Premul.mk.injEq]
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ⟨?_, ?_, ?_, ?_⟩⟩ <;> grind

/-- An opaque element hides the canvas completely. -/
theorem src_over_opaque (e c : Premul) (h : e.a = 1) : srcOver e c = ⟨e.r, e.g, e.b, 1⟩ := by
  obtain ⟨r, g, b, a⟩ := e
  simp only at h; subst h
  simp only [srcOver, Premul.mk.injEq]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Compositing valid premultiplied colors yields a valid premultiplied color. -/
theorem src_over_valid {e c : Premul} (he : e.Valid) (hc : c.Valid) : (srcOver e c).Valid := by
  obtain ⟨⟨ea0, ea1⟩, er0, er1, eg0, eg1, eb0, eb1⟩ := he
  obtain ⟨⟨ca0, ca1⟩, cr0, cr1, cg0, cg1, cb0, cb1⟩ := hc
  have k0 : 0 ≤ 1 - e.a := by grind
  have m1 := Rat.mul_nonneg k0 cr0; have m2 := Rat.mul_nonneg k0 cg0
  have m3 := Rat.mul_nonneg k0 cb0; have m4 := Rat.mul_nonneg k0 ca0
  have n1 := Rat.mul_le_mul_of_nonneg_left cr1 k0; have n2 := Rat.mul_le_mul_of_nonneg_left cg1 k0
  have n3 := Rat.mul_le_mul_of_nonneg_left cb1 k0; have n4 := Rat.mul_le_mul_of_nonneg_left ca1 k0
  simp only [Premul.Valid, srcOver, InUnit]
  refine ⟨⟨?_, ?_⟩, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- Element/group opacity scales the premultiplied result; nested opacities multiply. -/
theorem opacity_multiplies (o1 o2 : Rat) (p : Premul) :
    (p.scale o2).scale o1 = p.scale (o1 * o2) ∧ p.scale 1 = p :=
  ⟨premul_scale_compose o1 o2 p, premul_scale_one p⟩

/-- Group opacity is applied to the offscreen group image, not distributed over children:
    two overlapping opaque reds in a group with `opacity=0.5` give alpha `1/2`, whereas
    giving each child `opacity=0.5` gives alpha `3/4` in the overlap. -/
theorem group_opacity_not_distributive :
    let red : Premul := ⟨1, 0, 0, 1⟩
    let half : Rat := 1 / 2
    ((srcOver red red).scale half).a = 1 / 2 ∧
    (srcOver (red.scale half) (red.scale half)).a = 3 / 4 := by
  simp only [srcOver, Premul.scale]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Masking"
  let a := "spec:masking.html#SimpleAlphaBlending"
  let o := "spec:masking.html#ObjectAndGroupOpacityProperties"
  [ ⟨``alpha_formula, .spec, s, a, "-", ["conform.ConformingSVGViewers#9", "masking.SimpleAlphaBlending", "masking.Introduction"],
      "Ca' = 1 - (1-Ea)(1-Ca) = Ea + (1-Ea)Ca."⟩,
    ⟨``src_over_assoc, .spec, s, a, "-", ["masking.SimpleAlphaBlending"],
      "Premultiplied source-over is associative."⟩,
    ⟨``src_over_transparent, .spec, s, a, "-", ["masking.SimpleAlphaBlending"],
      "Transparent black is a two-sided unit of source-over."⟩,
    ⟨``src_over_opaque, .spec, s, a, "-", ["masking.SimpleAlphaBlending"],
      "An opaque element completely replaces the canvas color."⟩,
    ⟨``src_over_valid, .spec, s, a, "-", ["masking.SimpleAlphaBlending", "masking.Chapter"],
      "Source-over preserves valid premultiplied colors."⟩,
    ⟨``opacity_multiplies, .spec, s, o, "-",
      ["masking.ObjectAndGroupOpacityProperties", "property.opacity"],
      "Opacity scales premultiplied colors; nested opacities multiply."⟩,
    ⟨``group_opacity_not_distributive, .spec, s, o, "-",
      ["masking.ObjectAndGroupOpacityProperties", "property.opacity"],
      "Group opacity applies to the offscreen group result, not to each child."⟩ ]

end SvgSkiaLean.Spec.Masking.Compositing
