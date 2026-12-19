import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry
import SvgSkiaLean.Spec.Coords.ViewBox
import SvgSkiaLean.Spec.Pservers.Patterns

/-!
  # SVG 1.1 §15.17 `feGaussianBlur`, §15.23 `feTile`, §15.17 `feImage`, §15.15 `feDisplacementMap`

  * box-blur approximation: `d = ⌊s · 3·sqrt(2π)/4 + 0.5⌋` with the irrational constant as a
    rational parameter `κ`; odd `d` → three boxes of size `d` centred, even `d` → two boxes of
    size `d` (offset left/right by half a pixel) and one of size `d + 1`;
    `stdDeviation` negative = error, zero = input passes through;
  * `feTile`: `result(p) = in(x + ((p - x) mod width))` along each axis;
  * `feImage`: the image is fitted into the subregion with `preserveAspectRatio`
    (default `xMidYMid meet`);
  * `feDisplacementMap`: `P'(x, y) = P(x + scale·(XC - .5), y + scale·(YC - .5))`.
-/

namespace SvgSkiaLean.Spec.Filters.Blur
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Coords.PreserveAspectRatio

/-- Box size for standard deviation `s` (`κ ≈ 3·sqrt(2π)/4 ≈ 1.87997`). -/
def boxSize (κ s : Rat) : Int := (s * κ + 1 / 2).floor

/-- Box plan `(size, left extent)` of the three passes. -/
def boxPlan (d : Nat) : List (Nat × Nat) :=
  if d % 2 = 1 then [(d, d / 2), (d, d / 2), (d, d / 2)]
  else [(d, d / 2), (d, d / 2 - 1), (d + 1, d / 2)]

theorem box_size_monotone (κ s t : Rat) (hκ : 0 ≤ κ) (h : s ≤ t) : boxSize κ s ≤ boxSize κ t := by
  unfold boxSize
  apply Rat.floor_monotone
  have := Rat.mul_le_mul_of_nonneg_right h hκ
  grind

/-- `stdDeviation = 0` gives `d = 0`; `s = 2` gives `d = 4` for any `κ` within `10⁻⁴`. -/
theorem box_size_examples (κ : Rat) (h1 : 18799 / 10000 ≤ κ) (h2 : κ ≤ 18800 / 10000) :
    boxSize κ 0 = 0 ∧ boxSize κ 2 = 4 := by
  unfold boxSize
  constructor
  · have a := (Rat.le_floor_iff (x := 0) (a := 0 * κ + 1 / 2)).mpr (by grind)
    have b := (Rat.floor_lt_iff (a := 0 * κ + 1 / 2) (x := 1)).mpr (by grind)
    omega
  · have a := (Rat.le_floor_iff (x := 4) (a := 2 * κ + 1 / 2)).mpr (by grind)
    have b := (Rat.floor_lt_iff (a := 2 * κ + 1 / 2) (x := 5)).mpr (by grind)
    omega

/-- Odd sizes use three centred boxes; even sizes `d, d, d+1`. Total support `3d - 2` (odd) or
    `3d - 1` (even). -/
theorem box_plan_rules :
    boxPlan 3 = [(3, 1), (3, 1), (3, 1)] ∧ boxPlan 4 = [(4, 2), (4, 1), (5, 2)] ∧
    ((boxPlan 5).map (·.1)).sum - 2 = 3 * 5 - 2 ∧ ((boxPlan 4).map (·.1)).sum - 2 = 3 * 4 - 1 := by
  decide

/-- One box pass of size `n` with left extent `l`: the mean over `[x - l, x - l + n)`. -/
def boxPass (f : Int → Rat) (n l : Nat) (x : Int) : Rat :=
  ((List.range n).map (fun (i : Nat) => f (x - l + i))).sum / n

theorem sum_replicate_rat (n : Nat) (c : Rat) : (List.replicate n c).sum = n * c := by
  induction n with
  | zero => simp
  | succ n ih => simp only [List.replicate_succ, List.sum_cons, ih]; push_cast; grind

/-- Box passes are normalised: constant images are preserved (no energy gain or loss). -/
theorem box_pass_constant (c : Rat) (n l : Nat) (x : Int) (hn : 0 < n) :
    boxPass (fun _ => c) n l x = c := by
  simp only [boxPass]
  have : (List.range n).map (fun (_ : Nat) => c) = List.replicate n c := by
    rw [List.map_eq_replicate_iff.mpr (fun _ _ => rfl), List.length_range]
  rw [this, sum_replicate_rat]
  have : (n : Rat) ≠ 0 := by exact_mod_cast Nat.pos_iff_ne_zero.mp hn
  grind

/-- `stdDeviation`: `none` = error, `some false` = pass-through. -/
def stdDeviationStatus (sx sy : Rat) : Option Bool :=
  if sx < 0 ∨ sy < 0 then none else some (decide (0 < sx ∨ 0 < sy))

theorem std_deviation_status :
    stdDeviationStatus (-1) 0 = none ∧ stdDeviationStatus 0 0 = some false ∧
    stdDeviationStatus 0 2 = some true := by
  simp only [stdDeviationStatus]; refine ⟨?_, ?_, ?_⟩ <;> (repeat' split) <;> simp_all <;> grind

/-- `feTile` along one axis: the reference tile `[x, x + w)` is repeated. -/
def feTile {α : Type} (x w : Rat) (img : Rat → α) (p : Rat) : α :=
  img (x + SvgSkiaLean.Spec.Pservers.Patterns.tileLocal x w p)

theorem fe_tile_periodic {α : Type} (x w p : Rat) (img : Rat → α) (hw : 0 < w) :
    feTile x w img (p + w) = feTile x w img p := by
  simp only [feTile, SvgSkiaLean.Spec.Pservers.Patterns.tile_local_periodic x w p hw]

/-- `feImage` placement in the subregion: default `xMidYMid meet` centres the image. -/
theorem fe_image_centered (iw ih : Rat) (sub : Viewport) :
    (preserveAspectRatioTransform ⟨0, 0, iw, ih⟩ sub PAR.default).map ⟨0 + iw / 2, 0 + ih / 2⟩ =
      ⟨sub.x + sub.w / 2, sub.y + sub.h / 2⟩ :=
  SvgSkiaLean.Spec.Coords.ViewBox.center_to_center _ _ _ _

/-- `feDisplacementMap` source position. -/
def displacedSource (scale xc yc : Rat) (p : Point) : Point :=
  ⟨p.x + scale * (xc - 1 / 2), p.y + scale * (yc - 1 / 2)⟩

theorem displacement_rules (p : Point) (s xc yc : Rat) (h0 : 0 ≤ xc) (h1 : xc ≤ 1) (hs : 0 ≤ s) :
    displacedSource s (1 / 2) (1 / 2) p = p ∧ displacedSource 0 xc yc p = p ∧
    (displacedSource s xc yc p).x - p.x ≤ s / 2 ∧ -(s / 2) ≤ (displacedSource s xc yc p).x - p.x := by
  obtain ⟨px, py⟩ := p
  simp only [displacedSource, Point.mk.injEq]
  have m1 := Rat.mul_le_mul_of_nonneg_left (show xc - 1 / 2 ≤ 1 / 2 by grind) hs
  have m2 := Rat.mul_le_mul_of_nonneg_left (show -(1 / 2) ≤ xc - 1 / 2 by grind) hs
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩, ?_, ?_⟩ <;> grind

/-- Channel selectors `R G B A` (codes 1..4), default `A`. -/
inductive Channel | r | g | b | a
  deriving Repr, DecidableEq

def Channel.code : Channel → Nat | .r => 1 | .g => 2 | .b => 3 | .a => 4

theorem channel_codes : [Channel.r, .g, .b, .a].map Channel.code = [1, 2, 3, 4] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let g := "spec:filters.html#feGaussianBlurElement"
  let gids := ["filters.feGaussianBlurElement", "element.feGaussianBlur", "attribute.stdDeviation",
    "filters.InterfaceSVGFEGaussianBlurElement"]
  let d := ["filters.feDisplacementMapElement", "element.feDisplacementMap", "attribute.scale",
    "attribute.xChannelSelector", "attribute.yChannelSelector",
    "filters.InterfaceSVGFEDisplacementMapElement"]
  [ ⟨``box_size_monotone, .spec, s, g, "-", gids, "Box size d grows with stdDeviation."⟩,
    ⟨``box_size_examples, .spec, s, g, "-", gids, "d = floor(s*3*sqrt(2pi)/4 + 0.5): s=0 -> 0, s=2 -> 4."⟩,
    ⟨``box_plan_rules, .spec, s, g, "-", gids,
      "Odd d: three centred boxes; even d: boxes d, d, d+1 with half-pixel offsets."⟩,
    ⟨``box_pass_constant, .spec, s, g, "-", gids, "Each box pass is normalised."⟩,
    ⟨``std_deviation_status, .spec, s, g, "-", gids,
      "stdDeviation negative is an error, zero passes the input through."⟩,
    ⟨``fe_tile_periodic, .spec, s, "spec:filters.html#feTileElement", "-",
      ["filters.feTileElement#1", "filters.feTileElement", "element.feTile", "filters.InterfaceSVGFETileElement"],
      "feTile repeats the input subregion with its width/height period."⟩,
    ⟨``fe_image_centered, .spec, s, "spec:filters.html#feImageElement", "-",
      ["filters.feImageElement", "element.feImage", "filters.InterfaceSVGFEImageElement",
       "attribute.preserveAspectRatio"],
      "feImage fits the image into the subregion (default xMidYMid meet centres it)."⟩,
    ⟨``displacement_rules, .spec, s, "spec:filters.html#feDisplacementMapElement", "-", d,
      "Neutral (0.5) maps and scale 0 are identities; displacement is bounded by scale/2."⟩,
    ⟨``channel_codes, .spec, s, "spec:filters.html#feDisplacementMapElement", "-", d,
      "SVG_CHANNEL_R/G/B/A = 1..4."⟩ ]

end SvgSkiaLean.Spec.Filters.Blur
