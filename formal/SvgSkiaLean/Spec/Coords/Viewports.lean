import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.PreserveAspectRatio
import SvgSkiaLean.Spec.Types.Lengths

/-!
  # SVG 1.1 §7.1–7.3, §7.9, §7.12–7.14 — viewports and user spaces

  * initial viewport negotiation (`width`/`height` of the outermost `svg`, CSS override);
  * the initial user coordinate system (origin top-left, x right, y down, 1 unit = 1 px);
  * nested viewports (`svg x y width height`, percentages against the parent viewport);
  * intrinsic aspect ratio rules; the `svg:transform` geographic annotation.
-/

namespace SvgSkiaLean.Spec.Coords.Viewports
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Spec.Coords.PreserveAspectRatio
open SvgSkiaLean.Spec.Types.Lengths

/-- §7.2: CSS positioning properties of the referencing element override `width`/`height`. -/
def negotiatedSize (attr : Rat) (cssPositioned : Option Rat) : Rat := cssPositioned.getD attr

theorem negotiated_size_rules (a c : Rat) :
    negotiatedSize a none = a ∧ negotiatedSize a (some c) = c := ⟨rfl, rfl⟩

/-- §7.3: the initial user space coincides with the viewport coordinate system. -/
def initialUserSpace : Mat := Mat.id

/-- Origin at the top-left viewport corner, x to the right, y downwards, unit = 1 px. -/
theorem initial_coordinate_system (w h : Rat) :
    initialUserSpace.map ⟨0, 0⟩ = ⟨0, 0⟩ ∧ initialUserSpace.map ⟨w, h⟩ = ⟨w, h⟩ ∧
    initialUserSpace.det = 1 := ⟨map_id _, map_id _, det_id⟩

/-- Rendering status of an `svg` viewport size (`width`/`height`). -/
def sizeRenders (w h : Rat) : Option Bool :=
  if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

/-- Negative width/height is an error; zero disables rendering. -/
theorem size_renders_spec (w h : Rat) :
    (sizeRenders w h = none ↔ w < 0 ∨ h < 0) ∧ (sizeRenders w h = some true ↔ 0 < w ∧ 0 < h) := by
  unfold sizeRenders; constructor <;> split <;> simp_all <;> grind

/-- §7.9: viewport of a nested `svg`, its `x`/`y`/`width`/`height` resolved against the
    parent viewport (`x`, `width` against its width, `y`, `height` against its height). -/
def nestedViewport (pw ph : Rat) (x y w h : Length) (c : LengthCtx) : Viewport :=
  ⟨lengthToPx { c with pctRef := pw } x, lengthToPx { c with pctRef := ph } y,
   lengthToPx { c with pctRef := pw } w, lengthToPx { c with pctRef := ph } h⟩

/-- The §7.9 example `x="25%" y="25%" width="50%" height="50%"` inside a 4in×3in viewport
    (at 96 dpi = 384×288) is the centred 192×144 viewport at (96, 72). -/
theorem nested_viewport_example (c : LengthCtx) :
    nestedViewport 384 288 ⟨25, .percentage⟩ ⟨25, .percentage⟩ ⟨50, .percentage⟩
      ⟨50, .percentage⟩ c = ⟨96, 72, 192, 144⟩ := by
  simp only [nestedViewport, lengthToPx, unitFactor, Viewport.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Without `viewBox`, the new user space has origin `(x, y)`, the parent orientation and
    the same unit size. -/
theorem new_viewport_without_viewbox (vp : Viewport) (par : PAR) (p : Point) :
    (viewportTransform none vp par).map p = ⟨p.x + vp.x, p.y + vp.y⟩ ∧
    (viewportTransform none vp par).det = 1 := by
  simp only [viewportTransform, Mat.map, Mat.translate, Mat.det, Point.mk.injEq]
  refine ⟨⟨?_, ?_⟩, ?_⟩ <;> grind

/-- §7.12 intrinsic aspect ratio: from absolute `width`/`height`, otherwise from a valid
    `viewBox`, otherwise unspecified. -/
def intrinsicAspectRatio (absW absH : Option Rat) (vb : Option ViewBox) : Option Rat :=
  match absW, absH with
  | some w, some h => if 0 < h then some (w / h) else none
  | _, _ =>
    match vb with
    | some b => if 0 < b.w ∧ 0 < b.h then some (b.w / b.h) else none
    | none => none

/-- Spec examples: `10cm × 5cm` gives 2:1; `100% × 50%` with `viewBox 0 0 200 200` gives 1:1;
    percentages without `viewBox` give no ratio. -/
theorem intrinsic_aspect_ratio_examples :
    intrinsicAspectRatio (some 10) (some 5) none = some 2 ∧
    intrinsicAspectRatio none none (some ⟨0, 0, 200, 200⟩) = some 1 ∧
    intrinsicAspectRatio (some 100) none none = none := by
  simp only [intrinsicAspectRatio]
  refine ⟨?_, ?_, trivial⟩ <;> grind

/-- Rule 1: absolute `width` and `height` give the ratio `width / height`, whatever the viewBox. -/
theorem intrinsic_ratio_from_size (w h : Rat) (vb : Option ViewBox) (hh : 0 < h) :
    intrinsicAspectRatio (some w) (some h) vb = some (w / h) := by
  simp [intrinsicAspectRatio, hh]

/-- Rule 2: otherwise a valid `viewBox` gives `viewBox.width / viewBox.height`. -/
theorem intrinsic_ratio_from_viewbox (absW absH : Option Rat) (b : ViewBox)
    (hn : absW = none ∨ absH = none) (hw : 0 < b.w) (hh : 0 < b.h) :
    intrinsicAspectRatio absW absH (some b) = some (b.w / b.h) := by
  rcases hn with rfl | rfl
  · simp [intrinsicAspectRatio, hw, hh]
  · cases absW <;> simp [intrinsicAspectRatio, hw, hh]

/-- Rule 3: with neither absolute size nor `viewBox`, no intrinsic aspect ratio exists. -/
theorem intrinsic_ratio_unspecified (absW absH : Option Rat) (hn : absW = none ∨ absH = none) :
    intrinsicAspectRatio absW absH none = none := by
  rcases hn with rfl | rfl
  · rfl
  · cases absW <;> rfl

/-- §7.12 intrinsic `width`/`height`: an absent attribute is taken as `100%`. -/
inductive SizeValue | abs (v : Rat) | pct (p : Rat)
  deriving DecidableEq, Repr

def intrinsicDimension (attr : Option SizeValue) : SizeValue := attr.getD (.pct 100)

def SizeValue.resolve (container : Rat) : SizeValue → Rat
  | .abs v => v
  | .pct p => p / 100 * container

theorem intrinsic_dimension_default (attr : Option SizeValue) (v : SizeValue) (container : Rat) :
    intrinsicDimension none = .pct 100 ∧
    (attr = some v → intrinsicDimension attr = v) ∧
    (intrinsicDimension none).resolve container = container := by
  refine ⟨rfl, fun h => by simp [intrinsicDimension, h], ?_⟩
  simp only [intrinsicDimension, Option.getD_none, SizeValue.resolve]
  grind

/-- §7.14 `svg:transform`: `none` means identity; the recommended north-up mapping of a
    projected CRS is the y-flip `matrix(1 0 0 -1 0 0)`, an involution sending positive
    northings to negative SVG y (north at the top). -/
def geoTransform (t : Option Mat) : Mat := t.getD Mat.id

def northUp : Mat := Mat.ofSvg 1 0 0 (-1) 0 0

theorem geo_transform_rules (e n : Rat) (hn : 0 < n) :
    geoTransform none = Mat.id ∧ northUp.concat northUp = Mat.id ∧
    (northUp.map ⟨e, n⟩).y < 0 ∧ (northUp.map ⟨e, n⟩).x = e := by
  refine ⟨rfl, ?_, ?_, ?_⟩
  · ext <;> simp only [northUp, Mat.ofSvg, Mat.concat, Mat.id] <;> grind
  · simp only [northUp, Mat.ofSvg, Mat.map]; grind
  · simp only [northUp, Mat.ofSvg, Mat.map]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Coords"
  [ ⟨``negotiated_size_rules, .spec, s, "spec:coords.html#ViewportSpace", "-",
      ["coords.IntrinsicSizing#1", "coords.ViewportSpace", "coords.Introduction", "coords.Chapter", "concepts.UsageOptions"],
      "Outermost svg width/height set the viewport unless CSS positioning overrides them."⟩,
    ⟨``initial_coordinate_system, .spec, s, "spec:coords.html#InitialCoordinateSystem", "-",
      ["coords.InitialCoordinateSystem", "coords.ViewportSpace"],
      "Initial user space: origin top-left, x right, y down, one unit per px."⟩,
    ⟨``size_renders_spec, .spec, s, "spec:struct.html#SVGElement", "-",
      ["struct.SVGElement#3", "coords.ViewportSpace", "struct.SVGElement", "attribute.width", "attribute.height"],
      "svg width/height: negative is an error, zero disables rendering."⟩,
    ⟨``nested_viewport_example, .spec, s, "spec:coords.html#EstablishingANewViewport", "-",
      ["coords.EstablishingANewViewport", "coords.Units", "attribute.x", "attribute.y"],
      "Nested svg percentages resolve against the parent viewport (25%/50% example)."⟩,
    ⟨``new_viewport_without_viewbox, .spec, s, "spec:coords.html#EstablishingANewViewport", "-",
      ["coords.EstablishingANewViewport", "types.InterfaceSVGFitToViewBox"],
      "A new viewport without viewBox only translates to (x,y) with unchanged unit size."⟩,
    ⟨``intrinsic_ratio_from_size, .spec, s, "spec:coords.html#IntrinsicSizing", "-",
      ["coords.IntrinsicSizing#3", "coords.IntrinsicSizing"],
      "Absolute width and height determine the intrinsic aspect ratio width/height."⟩,
    ⟨``intrinsic_ratio_from_viewbox, .spec, s, "spec:coords.html#IntrinsicSizing", "-",
      ["coords.IntrinsicSizing#3"],
      "Without absolute size, a valid viewBox determines the intrinsic aspect ratio."⟩,
    ⟨``intrinsic_ratio_unspecified, .spec, s, "spec:coords.html#IntrinsicSizing", "-",
      ["coords.IntrinsicSizing#3"],
      "Without absolute size or viewBox the intrinsic aspect ratio is unspecified."⟩,
    ⟨``intrinsic_dimension_default, .spec, s, "spec:coords.html#IntrinsicSizing", "-",
      ["coords.IntrinsicSizing#2", "coords.IntrinsicSizing#1"],
      "An unspecified intrinsic width/height is 100% (the full container); a given value is kept."⟩,
    ⟨``intrinsic_aspect_ratio_examples, .spec, s, "spec:coords.html#IntrinsicSizing", "-",
      ["coords.IntrinsicSizing#3", "coords.IntrinsicSizing"],
      "Intrinsic aspect ratio from absolute width/height, else from viewBox, else none."⟩,
    ⟨``geo_transform_rules, .spec, s, "spec:coords.html#SVGGlobalTransformAttribute", "-",
      ["coords.SVGGlobalTransformAttribute", "coords.GeographicCoordinates"],
      "svg:transform none is the identity; north-up y-flip is an involution."⟩ ]

end SvgSkiaLean.Spec.Coords.Viewports
