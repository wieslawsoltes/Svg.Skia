import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §7.11 Object bounding box units

  `objectBoundingBox` inserts the supplemental matrix `[w 0 0 h x y]` mapping the unit square
  onto the applicable element's bounding box. The bounding box of a container is the union of
  its descendants' boxes. Defaults of every `*Units` attribute are tabulated.
-/

namespace SvgSkiaLean.Spec.Coords.BoundingBox
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- The supplemental `objectBoundingBox` transform. -/
def bboxMat (bb : Rect) : Mat := ⟨bb.width, 0, bb.l, 0, bb.height, bb.t⟩

/-- The unit square maps onto the bounding box (corners and centre). -/
theorem unit_square_to_bbox (bb : Rect) :
    (bboxMat bb).map ⟨0, 0⟩ = ⟨bb.l, bb.t⟩ ∧ (bboxMat bb).map ⟨1, 1⟩ = ⟨bb.r, bb.b⟩ ∧
    (bboxMat bb).map ⟨1 / 2, 1 / 2⟩ = ⟨(bb.l + bb.r) / 2, (bb.t + bb.b) / 2⟩ := by
  simp only [bboxMat, Mat.map, Rect.width, Rect.height, Point.mk.injEq]
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩, ⟨?_, ?_⟩⟩ <;> grind

/-- Fractions and percentages: `x="50%"` and `x="0.5"` are the same bounding-box fraction. -/
def obbFraction (v : Rat) (isPercent : Bool) : Rat := if isPercent then v / 100 else v

theorem obb_percent_is_fraction (v : Rat) : obbFraction (100 * v) true = obbFraction v false := by
  simp only [obbFraction]; grind

/-- Non-uniform stretching: horizontal distances scale by `w`, vertical by `h`
    (a unit circle becomes an ellipse in a non-square box). -/
theorem obb_axis_scaling (bb : Rect) (p q : Point) :
    ((bboxMat bb).map p).x - ((bboxMat bb).map q).x = (p.x - q.x) * bb.width ∧
    ((bboxMat bb).map p).y - ((bboxMat bb).map q).y = (p.y - q.y) * bb.height := by
  simp only [bboxMat, Mat.map]; constructor <;> grind

/-- A box with zero width or height gives a singular matrix: effects using
    `objectBoundingBox` are not rendered for such elements. -/
theorem obb_degenerate_iff (bb : Rect) :
    (bboxMat bb).inv? = none ↔ bb.width * bb.height = 0 := by
  rw [inv_none_iff]; simp only [Mat.det, bboxMat]; grind

/-- Bounding box of a container: union of the descendants' boxes. -/
def unionBBox : List Rect → Option Rect
  | [] => none
  | r :: rs => some ((unionBBox rs).elim r (fun u => r.union u))

theorem union_bbox_contains (rs : List Rect) :
    ∀ r ∈ rs, ∃ u, unionBBox rs = some u ∧ r.subset u := by
  induction rs with
  | nil => simp
  | cons x xs ih =>
    intro r hr
    simp only [List.mem_cons] at hr
    cases h : unionBBox xs with
    | none =>
      simp only [unionBBox, h, Option.elim_none, Option.some.injEq, exists_eq_left']
      rcases hr with rfl | hr
      · exact rect_subset_refl _
      · obtain ⟨u, hu, _⟩ := ih r hr; simp [h] at hu
    | some u =>
      simp only [unionBBox, h, Option.elim_some, Option.some.injEq, exists_eq_left']
      rcases hr with rfl | hr
      · exact rect_union_contains_left _ _
      · obtain ⟨u', hu', hs⟩ := ih r hr
        rw [h] at hu'; cases hu'
        exact rect_subset_trans hs (rect_union_contains_right _ _)

/-- `userSpaceOnUse` / `objectBoundingBox`. -/
inductive Units | userSpaceOnUse | objectBoundingBox
  deriving Repr, DecidableEq

/-- `(element, attribute, initial value)` for every `*Units` attribute in SVG 1.1. -/
def unitsDefaults : List (String × String × Units) :=
  [("linearGradient", "gradientUnits", .objectBoundingBox),
   ("radialGradient", "gradientUnits", .objectBoundingBox),
   ("pattern", "patternUnits", .objectBoundingBox),
   ("pattern", "patternContentUnits", .userSpaceOnUse),
   ("clipPath", "clipPathUnits", .userSpaceOnUse),
   ("mask", "maskUnits", .objectBoundingBox),
   ("mask", "maskContentUnits", .userSpaceOnUse),
   ("filter", "filterUnits", .objectBoundingBox),
   ("filter", "primitiveUnits", .userSpaceOnUse)]

/-- Region-defining attributes default to `objectBoundingBox`; content coordinate systems
    default to `userSpaceOnUse`. -/
theorem units_defaults_rule :
    unitsDefaults.all (fun e =>
      (e.2.2 == .userSpaceOnUse) ==
        (e.2.1 == "patternContentUnits" || e.2.1 == "clipPathUnits" ||
         e.2.1 == "maskContentUnits" || e.2.1 == "primitiveUnits")) = true ∧
    unitsDefaults.length = 9 := by decide

/-- Effective transform for content in `objectBoundingBox` units. -/
def obbContentTransform (ctm : Mat) (bb : Rect) : Mat := ctm.concat (bboxMat bb)

theorem obb_content_transform_maps (ctm : Mat) (bb : Rect) (p : Point) :
    (obbContentTransform ctm bb).map p = ctm.map ((bboxMat bb).map p) := map_concat _ _ _

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Coords"
  let a := "spec:coords.html#ObjectBoundingBoxUnits"
  [ ⟨``unit_square_to_bbox, .spec, s, a, "-", ["coords.ObjectBoundingBoxUnits"],
      "objectBoundingBox maps the unit square onto the bounding box."⟩,
    ⟨``obb_percent_is_fraction, .spec, s, a, "-", ["coords.ObjectBoundingBoxUnits"],
      "In bounding-box units 50% equals the fraction 0.5."⟩,
    ⟨``obb_axis_scaling, .spec, s, a, "-", ["coords.ObjectBoundingBoxUnits"],
      "objectBoundingBox scales x by the box width and y by its height (non-uniform)."⟩,
    ⟨``obb_degenerate_iff, .spec, s, a, "-", ["coords.ObjectBoundingBoxUnits"],
      "Zero-width or zero-height boxes give a singular transform; the effect is not rendered."⟩,
    ⟨``union_bbox_contains, .spec, s, a, "-",
      ["coords.ObjectBoundingBoxUnits", "types.InterfaceSVGLocatable", "types.InterfaceSVGRect"],
      "A container's bounding box (getBBox) encloses every descendant's box."⟩,
    ⟨``units_defaults_rule, .spec, s, a, "-",
      ["coords.ObjectBoundingBoxUnits", "attribute.gradientUnits", "attribute.patternUnits",
       "attribute.patternContentUnits", "attribute.clipPathUnits", "attribute.maskUnits",
       "attribute.maskContentUnits", "attribute.filterUnits", "attribute.primitiveUnits",
       "types.InterfaceSVGUnitTypes"],
      "Region attributes default to objectBoundingBox, content systems to userSpaceOnUse."⟩,
    ⟨``obb_content_transform_maps, .spec, s, a, "-",
      ["coords.ObjectBoundingBoxUnits", "coords.DOMInterfaces"],
      "objectBoundingBox content is the bbox matrix inserted below the CTM."⟩ ]

end SvgSkiaLean.Spec.Coords.BoundingBox
