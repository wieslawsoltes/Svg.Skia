import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color
import SvgSkiaLean.Core.Models.Geometry
import SvgSkiaLean.Spec.Masking.Compositing

/-!
  # SVG 1.1 §15.9 `feBlend`, §15.12 `feComposite`, §15.18 `feMerge`, §15.16 `feFlood`,
  # §15.19 `feOffset`

  All on premultiplied pixels (`A` = `in`, `B` = `in2`):
  * feBlend: `qr = 1 - (1-qa)(1-qb)`; `normal: (1-qa)cb + ca`, `multiply: (1-qa)cb + (1-qb)ca + ca·cb`,
    `screen: cb + ca - ca·cb`, `darken/lighten: min/max((1-qa)cb + ca, (1-qb)ca + cb)`;
  * feComposite Porter–Duff `over in out atop xor` and `arithmetic` (`k1·i1·i2 + k2·i1 + k3·i2 + k4`
    clamped to `[0,1]`);
  * feMerge = successive source-over (later nodes on top); feFlood; feOffset translation.
-/

namespace SvgSkiaLean.Spec.Filters.Blend
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Color
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Masking.Compositing

inductive BlendMode | normal | multiply | screen | darken | lighten
  deriving Repr, DecidableEq

/-- One color channel of a blend (`ca`, `cb` premultiplied; `qa`, `qb` alphas). -/
def blendChannel (m : BlendMode) (qa qb ca cb : Rat) : Rat :=
  match m with
  | .normal => (1 - qa) * cb + ca
  | .multiply => (1 - qa) * cb + (1 - qb) * ca + ca * cb
  | .screen => cb + ca - ca * cb
  | .darken => rmin ((1 - qa) * cb + ca) ((1 - qb) * ca + cb)
  | .lighten => rmax ((1 - qa) * cb + ca) ((1 - qb) * ca + cb)

def feBlend (m : BlendMode) (a b : Premul) : Premul :=
  ⟨blendChannel m a.a b.a a.r b.r, blendChannel m a.a b.a a.g b.g, blendChannel m a.a b.a a.b b.b,
   1 - (1 - a.a) * (1 - b.a)⟩

/-- `normal` is exactly simple alpha compositing (`in` over `in2`). -/
theorem blend_normal_is_src_over (a b : Premul) : feBlend .normal a b = srcOver a b := rfl

/-- A transparent `in2` makes every mode the identity on `in`. -/
theorem blend_transparent_backdrop (m : BlendMode) (a : Premul) :
    feBlend m a Premul.transparent = a := by
  obtain ⟨r, g, b, al⟩ := a
  cases m <;> simp only [feBlend, blendChannel, Premul.transparent, rmin, rmax, Premul.mk.injEq] <;>
    refine ⟨?_, ?_, ?_, ?_⟩ <;> (repeat' split) <;> grind

/-- `multiply`, `screen`, `darken`, `lighten` are symmetric in the two inputs; darken ≤ lighten. -/
theorem blend_symmetry (qa qb ca cb : Rat) :
    blendChannel .multiply qa qb ca cb = blendChannel .multiply qb qa cb ca ∧
    blendChannel .screen qa qb ca cb = blendChannel .screen qb qa cb ca ∧
    blendChannel .darken qa qb ca cb = blendChannel .darken qb qa cb ca ∧
    blendChannel .darken qa qb ca cb ≤ blendChannel .lighten qa qb ca cb := by
  simp only [blendChannel]
  refine ⟨by grind, by grind, ?_, rmin_le_rmax _ _⟩
  rw [rmin_comm]

inductive CompositeOp | over | inOp | out | atop | xor | arithmetic (k1 k2 k3 k4 : Rat)
  deriving Repr, DecidableEq

/-- Porter–Duff with source `A` factor `fa` and destination `B` factor `fb`. -/
def porterDuff (fa fb : Rat) (a b : Premul) : Premul :=
  ⟨fa * a.r + fb * b.r, fa * a.g + fb * b.g, fa * a.b + fb * b.b, fa * a.a + fb * b.a⟩

def arith (k1 k2 k3 k4 i1 i2 : Rat) : Rat := clamp 0 1 (k1 * i1 * i2 + k2 * i1 + k3 * i2 + k4)

def feComposite (op : CompositeOp) (a b : Premul) : Premul :=
  match op with
  | .over => porterDuff 1 (1 - a.a) a b
  | .inOp => porterDuff b.a 0 a b
  | .out => porterDuff (1 - b.a) 0 a b
  | .atop => porterDuff b.a (1 - a.a) a b
  | .xor => porterDuff (1 - b.a) (1 - a.a) a b
  | .arithmetic k1 k2 k3 k4 =>
    ⟨arith k1 k2 k3 k4 a.r b.r, arith k1 k2 k3 k4 a.g b.g, arith k1 k2 k3 k4 a.b b.b,
     arith k1 k2 k3 k4 a.a b.a⟩

/-- `over` agrees with `feBlend normal`; `in` and `out` partition `A`; `atop` keeps `B`'s
    alpha; `xor` is symmetric in alpha. -/
theorem composite_identities (a b : Premul) :
    feComposite .over a b = feBlend .normal a b ∧
    (feComposite .inOp a b).a + (feComposite .out a b).a = a.a ∧
    (feComposite .atop a b).a = b.a ∧
    (feComposite .xor a b).a = (feComposite .xor b a).a := by
  simp only [feComposite, porterDuff, feBlend, blendChannel, Premul.mk.injEq]
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ?_, ?_, ?_⟩ <;> grind

/-- `arithmetic` results are clamped into `[0,1]`; with all `k = 0` (the defaults) it gives
    transparent black; `k2 = 1` passes `in` through (for in-range values). -/
theorem arithmetic_rules (i1 i2 k1 k2 k3 k4 : Rat) (h0 : 0 ≤ i1) (h1 : i1 ≤ 1) :
    0 ≤ arith k1 k2 k3 k4 i1 i2 ∧ arith k1 k2 k3 k4 i1 i2 ≤ 1 ∧
    arith 0 0 0 0 i1 i2 = 0 ∧ arith 0 1 0 0 i1 i2 = i1 := by
  refine ⟨clamp_ge _ _ _, clamp_le (by grind) _, ?_, ?_⟩
  · simp only [arith, clamp, rmax, rmin]; grind
  · simp only [arith, clamp, rmax, rmin]; (repeat' split) <;> grind

/-- `feMerge`: later `feMergeNode`s are composited over earlier ones. -/
def feMerge : List Premul → Premul
  | [] => Premul.transparent
  | p :: ps => ps.foldl (fun acc x => srcOver x acc) p

theorem merge_rules (a b c : Premul) :
    feMerge [] = Premul.transparent ∧ feMerge [a] = a ∧ feMerge [a, b] = srcOver b a ∧
    feMerge [a, b, c] = srcOver c (srcOver b a) := by
  simp [feMerge]

/-- `feFlood`: `flood-color` with `flood-opacity` (premultiplied), valid for valid inputs. -/
def feFlood (color : ColorF) (opacity : Rat) : Premul := (color.premul).scale opacity

theorem flood_valid {c : ColorF} {o : Rat} (hc : c.Valid) (ho : InUnit o) : (feFlood c o).Valid :=
  premul_scale_valid ho (premul_valid hc)

/-- `feOffset`: `result(x, y) = in(x - dx, y - dy)`. -/
def feOffset {α : Type} (dx dy : Rat) (img : Point → α) : Point → α :=
  fun p => img ⟨p.x - dx, p.y - dy⟩

theorem offset_rules {α : Type} (img : Point → α) (a b c d : Rat) :
    feOffset 0 0 img = img ∧ feOffset a b (feOffset c d img) = feOffset (a + c) (b + d) img := by
  constructor
  · funext p; simp only [feOffset]; congr 1; cases p; simp only [Point.mk.injEq]; constructor <;> grind
  · funext p; simp only [feOffset]; congr 1; simp only [Point.mk.injEq]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let b := ["filters.feBlendElement", "element.feBlend", "attribute.mode", "attribute.in2",
    "filters.InterfaceSVGFEBlendElement"]
  let c := ["filters.feCompositeElement", "element.feComposite", "attribute.operator",
    "filters.InterfaceSVGFECompositeElement"]
  [ ⟨``blend_normal_is_src_over, .spec, s, "spec:filters.html#feBlendElement", "-", b,
      "feBlend normal equals simple alpha compositing."⟩,
    ⟨``blend_transparent_backdrop, .spec, s, "spec:filters.html#feBlendElement", "-", b,
      "Every feBlend mode is the identity over a transparent in2."⟩,
    ⟨``blend_symmetry, .spec, s, "spec:filters.html#feBlendElement", "-", b,
      "multiply/screen/darken are symmetric; darken <= lighten."⟩,
    ⟨``composite_identities, .spec, s, "spec:filters.html#feCompositeElement", "-", c,
      "Porter-Duff: over = normal, in + out = A, atop keeps B alpha, xor symmetric."⟩,
    ⟨``arithmetic_rules, .spec, s, "spec:filters.html#feCompositeElement", "-",
      c ++ ["attribute.k1", "attribute.k2", "attribute.k3", "attribute.k4"],
      "Arithmetic results are clamped to [0,1]; defaults give transparent black."⟩,
    ⟨``merge_rules, .spec, s, "spec:filters.html#feMergeElement", "-",
      ["filters.feMergeElement", "element.feMerge", "element.feMergeNode",
       "filters.InterfaceSVGFEMergeElement", "filters.InterfaceSVGFEMergeNodeElement"],
      "feMerge composites later merge nodes over earlier ones."⟩,
    ⟨``flood_valid, .spec, s, "spec:filters.html#feFloodElement", "-",
      ["filters.feFloodElement", "element.feFlood", "property.flood-color",
       "property.flood-opacity", "filters.InterfaceSVGFEFloodElement"],
      "feFlood produces flood-color scaled by flood-opacity, a valid premultiplied color."⟩,
    ⟨``offset_rules, .spec, s, "spec:filters.html#feOffsetElement", "-",
      ["filters.feOffsetElement", "element.feOffset", "attribute.dx", "attribute.dy",
       "filters.InterfaceSVGFEOffsetElement"],
      "feOffset translates; zero offset is the identity and offsets add."⟩ ]

end SvgSkiaLean.Spec.Filters.Blend
