import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.PreserveAspectRatio
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §7.7–7.8 — correctness of the viewBox / preserveAspectRatio transform

  For every one of the ten `<align>` values and both `meet`/`slice`:
  * `none` maps the viewBox corners exactly onto the viewport corners;
  * aligned values scale uniformly and pin the viewBox min / mid / max to the viewport's;
  * `meet` ⇒ the whole viewBox is visible inside the viewport (and touches one pair of sides);
  * `slice` ⇒ the viewport is entirely covered by the viewBox image.
-/

namespace SvgSkiaLean.Spec.Coords.ViewBox
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Spec.Coords.PreserveAspectRatio
open SvgSkiaLean.Spec.Types.Numbers

/-- `viewBox` validity: negative width/height is an error, zero disables rendering. -/
inductive VBStatus | ok | disabled | error
  deriving Repr, DecidableEq

def viewBoxStatus (vb : ViewBox) : VBStatus :=
  if vb.w < 0 ∨ vb.h < 0 then .error else if vb.w = 0 ∨ vb.h = 0 then .disabled else .ok

theorem view_box_status_ok_iff (vb : ViewBox) : viewBoxStatus vb = .ok ↔ 0 < vb.w ∧ 0 < vb.h := by
  unfold viewBoxStatus; repeat' split <;> simp_all <;> grind

/-- Uniform scale factor of an aligned value. -/
def uniformScale (vb : ViewBox) (vp : Viewport) : MeetOrSlice → Rat
  | .meet => rmin (vp.w / vb.w) (vp.h / vb.h)
  | .slice => rmax (vp.w / vb.w) (vp.h / vb.h)

theorem par_scale_xy (vb : ViewBox) (vp : Viewport) (d : Bool) (ax ay : AlignAxis)
    (m : MeetOrSlice) :
    parScale vb vp ⟨d, .xy ax ay, m⟩ = (uniformScale vb vp m, uniformScale vb vp m) := by
  cases m <;> rfl

/-- Closed form of the x / y image of a point under an aligned value. -/
theorem map_xy_formula (vb : ViewBox) (vp : Viewport) (d : Bool) (ax ay : AlignAxis)
    (m : MeetOrSlice) (p : Point) :
    let s := uniformScale vb vp m
    (preserveAspectRatioTransform vb vp ⟨d, .xy ax ay, m⟩).map p =
      ⟨alignStart ax vp.x vp.w (vb.w * s) + (p.x - vb.minX) * s,
       alignStart ay vp.y vp.h (vb.h * s) + (p.y - vb.minY) * s⟩ := by
  simp only [preserveAspectRatioTransform, par_scale_xy, Mat.map]
  congr 1 <;> grind

/-- Aligned values always scale uniformly with no skew. -/
theorem aligned_is_uniform (vb : ViewBox) (vp : Viewport) (d : Bool) (ax ay : AlignAxis)
    (m : MeetOrSlice) :
    let t := preserveAspectRatioTransform vb vp ⟨d, .xy ax ay, m⟩
    t.sx = t.sy ∧ t.kx = 0 ∧ t.ky = 0 := by
  simp [preserveAspectRatioTransform, par_scale_xy]

/-- `none` stretches: the viewBox corners land exactly on the viewport corners. -/
theorem none_maps_corners (vb : ViewBox) (vp : Viewport) (d : Bool) (m : MeetOrSlice)
    (hw : vb.w ≠ 0) (hh : vb.h ≠ 0) :
    let t := preserveAspectRatioTransform vb vp ⟨d, .none, m⟩
    t.map ⟨vb.minX, vb.minY⟩ = ⟨vp.x, vp.y⟩ ∧
    t.map ⟨vb.minX + vb.w, vb.minY + vb.h⟩ = ⟨vp.x + vp.w, vp.y + vp.h⟩ := by
  have e1 := Rat.div_mul_cancel (a := vp.w) hw
  have e2 := Rat.div_mul_cancel (a := vp.h) hh
  simp only [preserveAspectRatioTransform, parScale, Mat.map, Point.mk.injEq]
  refine ⟨⟨?_, ?_⟩, ?_, ?_⟩ <;> grind

/-- Example from §7.7: `viewBox="0 0 1500 1000"` in a 300×200 viewport is `scale(0.2)`. -/
theorem viewbox_example_scale :
    preserveAspectRatioTransform ⟨0, 0, 1500, 1000⟩ ⟨0, 0, 300, 200⟩ ⟨false, .none, .meet⟩ =
      Mat.scale (1 / 5) (1 / 5) := by
  simp only [preserveAspectRatioTransform, parScale, Mat.scale, Mat.mk.injEq]
  refine ⟨?_, trivial, ?_, trivial, ?_, ?_⟩ <;> grind

/-- Anchoring: `xMin*` pins `min-x`, `xMid*` the midpoints, `xMax*` pins `min-x + width`
    (and likewise for `Y`). -/
theorem align_anchor_x (vb : ViewBox) (vp : Viewport) (d : Bool) (ay : AlignAxis)
    (m : MeetOrSlice) (y : Rat) :
    let tmin := preserveAspectRatioTransform vb vp ⟨d, .xy .min ay, m⟩
    let tmid := preserveAspectRatioTransform vb vp ⟨d, .xy .mid ay, m⟩
    let tmax := preserveAspectRatioTransform vb vp ⟨d, .xy .max ay, m⟩
    (tmin.map ⟨vb.minX, y⟩).x = vp.x ∧
    (tmid.map ⟨vb.minX + vb.w / 2, y⟩).x = vp.x + vp.w / 2 ∧
    (tmax.map ⟨vb.minX + vb.w, y⟩).x = vp.x + vp.w := by
  simp only [map_xy_formula, alignStart]; refine ⟨?_, ?_, ?_⟩ <;> grind

theorem align_anchor_y (vb : ViewBox) (vp : Viewport) (d : Bool) (ax : AlignAxis)
    (m : MeetOrSlice) (x : Rat) :
    let tmin := preserveAspectRatioTransform vb vp ⟨d, .xy ax .min, m⟩
    let tmid := preserveAspectRatioTransform vb vp ⟨d, .xy ax .mid, m⟩
    let tmax := preserveAspectRatioTransform vb vp ⟨d, .xy ax .max, m⟩
    (tmin.map ⟨x, vb.minY⟩).y = vp.y ∧
    (tmid.map ⟨x, vb.minY + vb.h / 2⟩).y = vp.y + vp.h / 2 ∧
    (tmax.map ⟨x, vb.minY + vb.h⟩).y = vp.y + vp.h := by
  simp only [map_xy_formula, alignStart]; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- `meet`: the scaled viewBox fits in the viewport and fills it along one axis. -/
theorem meet_fits (vb : ViewBox) (vp : Viewport) (hw : 0 < vb.w) (hh : 0 < vb.h) :
    let s := uniformScale vb vp .meet
    vb.w * s ≤ vp.w ∧ vb.h * s ≤ vp.h ∧ (vb.w * s = vp.w ∨ vb.h * s = vp.h) := by
  have e1 := Rat.div_mul_cancel (a := vp.w) (Rat.ne_of_gt hw)
  have e2 := Rat.div_mul_cancel (a := vp.h) (Rat.ne_of_gt hh)
  simp only [uniformScale, rmin]
  split
  · rename_i hle
    have := Rat.mul_le_mul_of_nonneg_right hle (Rat.le_of_lt hh)
    refine ⟨?_, ?_, ?_⟩ <;> grind
  · rename_i hle
    have := Rat.mul_le_mul_of_nonneg_right (Rat.le_of_lt (Rat.not_le.mp hle)) (Rat.le_of_lt hw)
    refine ⟨?_, ?_, ?_⟩ <;> grind

/-- `slice`: the scaled viewBox covers the viewport and matches it along one axis. -/
theorem slice_covers (vb : ViewBox) (vp : Viewport) (hw : 0 < vb.w) (hh : 0 < vb.h) :
    let s := uniformScale vb vp .slice
    vp.w ≤ vb.w * s ∧ vp.h ≤ vb.h * s ∧ (vb.w * s = vp.w ∨ vb.h * s = vp.h) := by
  have e1 := Rat.div_mul_cancel (a := vp.w) (Rat.ne_of_gt hw)
  have e2 := Rat.div_mul_cancel (a := vp.h) (Rat.ne_of_gt hh)
  simp only [uniformScale, rmax]
  split
  · rename_i hle
    have := Rat.mul_le_mul_of_nonneg_right hle (Rat.le_of_lt hw)
    refine ⟨?_, ?_, ?_⟩ <;> grind
  · rename_i hle
    have := Rat.mul_le_mul_of_nonneg_right (Rat.le_of_lt (Rat.not_le.mp hle)) (Rat.le_of_lt hh)
    refine ⟨?_, ?_, ?_⟩ <;> grind

theorem align_start_bounds (a : AlignAxis) (pos size c : Rat) :
    (c ≤ size → pos ≤ alignStart a pos size c ∧ alignStart a pos size c + c ≤ pos + size) ∧
    (size ≤ c → alignStart a pos size c ≤ pos ∧ pos + size ≤ alignStart a pos size c + c) := by
  cases a <;> simp only [alignStart] <;> constructor <;> intro h <;> constructor <;> grind

/-- `meet` (any alignment): every point of the viewBox maps inside the viewport. -/
theorem meet_contains_viewbox (vb : ViewBox) (vp : Viewport) (d : Bool) (ax ay : AlignAxis)
    (hw : 0 < vb.w) (hh : 0 < vb.h) (hW : 0 ≤ vp.w) (hH : 0 ≤ vp.h) (p : Point)
    (hp : vb.minX ≤ p.x ∧ p.x ≤ vb.minX + vb.w ∧ vb.minY ≤ p.y ∧ p.y ≤ vb.minY + vb.h) :
    let q := (preserveAspectRatioTransform vb vp ⟨d, .xy ax ay, .meet⟩).map p
    vp.x ≤ q.x ∧ q.x ≤ vp.x + vp.w ∧ vp.y ≤ q.y ∧ q.y ≤ vp.y + vp.h := by
  simp only [map_xy_formula]
  have hs0 : 0 ≤ uniformScale vb vp .meet := by
    simp only [uniformScale, rmin]
    have := div_nonneg_rat hW hw; have := div_nonneg_rat hH hh
    split <;> grind
  obtain ⟨fw, fh, _⟩ := meet_fits vb vp hw hh
  obtain ⟨bx1, bx2⟩ := (align_start_bounds ax vp.x vp.w _).1 fw
  obtain ⟨by1, by2⟩ := (align_start_bounds ay vp.y vp.h _).1 fh
  have x0 := Rat.mul_nonneg (show 0 ≤ p.x - vb.minX by grind) hs0
  have y0 := Rat.mul_nonneg (show 0 ≤ p.y - vb.minY by grind) hs0
  have x1 := Rat.mul_le_mul_of_nonneg_right (show p.x - vb.minX ≤ vb.w by grind) hs0
  have y1 := Rat.mul_le_mul_of_nonneg_right (show p.y - vb.minY ≤ vb.h by grind) hs0
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- `slice` (any alignment): the image of the viewBox covers the whole viewport, i.e. the
    viewport's extent lies within the image extent on both axes. -/
theorem slice_covers_viewport (vb : ViewBox) (vp : Viewport) (d : Bool) (ax ay : AlignAxis)
    (hw : 0 < vb.w) (hh : 0 < vb.h) :
    let t := preserveAspectRatioTransform vb vp ⟨d, .xy ax ay, .slice⟩
    (t.map ⟨vb.minX, vb.minY⟩).x ≤ vp.x ∧ vp.x + vp.w ≤ (t.map ⟨vb.minX + vb.w, vb.minY⟩).x ∧
    (t.map ⟨vb.minX, vb.minY⟩).y ≤ vp.y ∧ vp.y + vp.h ≤ (t.map ⟨vb.minX, vb.minY + vb.h⟩).y := by
  simp only [map_xy_formula]
  obtain ⟨fw, fh, _⟩ := slice_covers vb vp hw hh
  obtain ⟨bx1, bx2⟩ := (align_start_bounds ax vp.x vp.w _).2 fw
  obtain ⟨by1, by2⟩ := (align_start_bounds ay vp.y vp.h _).2 fh
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- `xMidYMid`: the viewBox centre maps to the viewport centre for both meet and slice. -/
theorem center_to_center (vb : ViewBox) (vp : Viewport) (d : Bool) (m : MeetOrSlice) :
    (preserveAspectRatioTransform vb vp ⟨d, .xy .mid .mid, m⟩).map
      ⟨vb.minX + vb.w / 2, vb.minY + vb.h / 2⟩ = ⟨vp.x + vp.w / 2, vp.y + vp.h / 2⟩ := by
  rw [map_xy_formula]; simp only [alignStart, Point.mk.injEq]; constructor <;> grind

/-- A viewBox equal to the viewport yields the identity for every `preserveAspectRatio`. -/
theorem identity_when_matching (w h : Rat) (hw : 0 < w) (hh : 0 < h) (par : PAR) :
    preserveAspectRatioTransform ⟨0, 0, w, h⟩ ⟨0, 0, w, h⟩ par = Mat.id := by
  have e1 : w / w = 1 := by grind
  have e2 : h / h = 1 := by grind
  obtain ⟨d, al, m⟩ := par
  cases al with
  | none => simp only [preserveAspectRatioTransform, parScale, e1, e2, Mat.id, Mat.mk.injEq]
            refine ⟨trivial, trivial, ?_, trivial, trivial, ?_⟩ <;> grind
  | xy ax ay =>
    cases m <;> cases ax <;> cases ay <;>
      simp only [preserveAspectRatioTransform, parScale, rmin, rmax, e1, e2, alignStart,
        Mat.id, Mat.mk.injEq] <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Coords"
  let v := "spec:coords.html#ViewBoxAttribute"
  let p := "spec:coords.html#PreserveAspectRatioAttribute"
  let ids := ["coords.ViewBoxAttribute", "coords.PreserveAspectRatioAttribute",
    "attribute.viewBox", "attribute.preserveAspectRatio"]
  [ ⟨``view_box_status_ok_iff, .spec, s, v, "-", ["coords.ViewBoxAttribute#2", "coords.ViewBoxAttribute", "attribute.viewBox"],
      "viewBox renders iff width>0 and height>0 (negative: error, zero: disabled)."⟩,
    ⟨``map_xy_formula, .spec, s, p, "-", ids,
      "Closed form of the aligned viewBox transform: start(align) + (p - min) * s."⟩,
    ⟨``aligned_is_uniform, .spec, s, p, "-", ids,
      "All nine aligned values force uniform scaling (sx = sy, no skew)."⟩,
    ⟨``none_maps_corners, .spec, s, p, "-", ids,
      "align=none maps the viewBox corners exactly onto the viewport corners."⟩,
    ⟨``viewbox_example_scale, .spec, s, v, "-", ["coords.ViewBoxAttribute#3", "coords.ViewBoxAttribute#1", "coords.ViewBoxAttribute"],
      "viewBox 0 0 1500 1000 in a 300x200 viewport is scale(0.2)."⟩,
    ⟨``align_anchor_x, .spec, s, p, "-", ids,
      "xMin/xMid/xMax pin min-x / midpoint / min-x+width to the viewport's."⟩,
    ⟨``align_anchor_y, .spec, s, p, "-", ids,
      "YMin/YMid/YMax pin min-y / midpoint / min-y+height to the viewport's."⟩,
    ⟨``meet_fits, .spec, s, p, "-", ids,
      "meet: the scaled viewBox fits and fills the viewport along one axis."⟩,
    ⟨``slice_covers, .spec, s, p, "-", ids,
      "slice: the scaled viewBox covers the viewport and matches along one axis."⟩,
    ⟨``align_start_bounds, .spec, s, p, "-", ids,
      "Alignment offsets stay within / around the viewport depending on content size."⟩,
    ⟨``meet_contains_viewbox, .spec, s, p, "-", ids,
      "meet: every viewBox point is mapped inside the viewport, for all nine alignments."⟩,
    ⟨``slice_covers_viewport, .spec, s, p, "-", ids,
      "slice: the viewport extent lies within the viewBox image, for all nine alignments."⟩,
    ⟨``center_to_center, .spec, s, p, "-", ids,
      "xMidYMid maps the viewBox centre to the viewport centre (meet and slice)."⟩,
    ⟨``identity_when_matching, .spec, s, v, "-", ids,
      "A viewBox equal to the viewport yields the identity for every preserveAspectRatio."⟩ ]

end SvgSkiaLean.Spec.Coords.ViewBox
