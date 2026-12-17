import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.PreserveAspectRatio
import SvgSkiaLean.Spec.Struct.Use

/-!
  # SVG 1.1 Chapter 2 Concepts

  Formal readings of the key concepts:
  * *Scalable*: resizing the viewport rescales the drawing (the viewBox transform scales
    linearly with the viewport);
  * *XML* / *Namespace*: an element is identified by (namespace, local name); only elements in
    the SVG namespace are SVG elements;
  * *Symbols*: one definition, many instances (each `use` instance is a translated copy);
  * *Raster effects*: filters operate at a resolution (`filterRes`), so they are
    resolution-dependent while vector content is not;
  (*Stylable*, *Animation* and *Usage options* are discharged by the cascade, animation
  sandwich and viewport negotiation laws.)
-/

namespace SvgSkiaLean.Spec.Concepts.KeyConcepts
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Spec.Coords.PreserveAspectRatio

/-- Scalable: doubling (any factor `k`) the viewport size scales the stretched drawing by `k`. -/
theorem scalable_viewbox (vb : ViewBox) (w h k : Rat) (d : Bool) (m : MeetOrSlice) :
    preserveAspectRatioTransform vb ⟨0, 0, k * w, k * h⟩ ⟨d, .none, m⟩ =
      (Mat.scale k k).concat (preserveAspectRatioTransform vb ⟨0, 0, w, h⟩ ⟨d, .none, m⟩) := by
  ext <;> simp only [preserveAspectRatioTransform, parScale, Mat.concat, Mat.scale] <;> grind

/-- Qualified element names. -/
structure QName where
  ns : String
  name : String
  deriving Repr, DecidableEq

def isSvgElement (q : QName) : Bool := q.ns == "http://www.w3.org/2000/svg"

theorem namespace_identity :
    isSvgElement ⟨"http://www.w3.org/2000/svg", "rect"⟩ = true ∧
    isSvgElement ⟨"http://www.w3.org/1999/xhtml", "rect"⟩ = false ∧
    (⟨"a", "rect"⟩ : QName) ≠ ⟨"b", "rect"⟩ := by decide

/-- Symbols: two `use` instances of one symbol differ exactly by their translation offsets. -/
theorem symbol_instances (x1 y1 x2 y2 : Rat) (p : Point) :
    let i1 := (SvgSkiaLean.Spec.Coords.Transforms.transformListMat
      (SvgSkiaLean.Spec.Struct.Use.generatedTransform [] x1 y1)).map p
    let i2 := (SvgSkiaLean.Spec.Coords.Transforms.transformListMat
      (SvgSkiaLean.Spec.Struct.Use.generatedTransform [] x2 y2)).map p
    i2.x - i1.x = x2 - x1 ∧ i2.y - i1.y = y2 - y1 := by
  simp only [SvgSkiaLean.Spec.Struct.Use.use_translation, SvgSkiaLean.Spec.Coords.Transforms.transformListMat,
    map_id]
  constructor <;> grind

/-- Raster effects: a raster sampled at `res` pixels per unit places a point in pixel
    `⌊x · res⌋`, so results depend on the resolution, unlike vector geometry. -/
def pixelOf (res x : Rat) : Int := (x * res).floor

theorem raster_resolution_dependent : pixelOf 1 (3 / 2) ≠ pixelOf 2 (3 / 2) := by
  simp only [pixelOf]
  have a : ((3 / 2 : Rat) * 1).floor = 1 := by
    have h1 := (Rat.le_floor_iff (x := 1) (a := (3 / 2 : Rat) * 1)).mpr (by grind)
    have h2 := (Rat.floor_lt_iff (a := (3 / 2 : Rat) * 1) (x := 2)).mpr (by grind)
    omega
  have b : ((3 / 2 : Rat) * 2).floor = 3 := by
    have : (3 / 2 : Rat) * 2 = ((3 : Int) : Rat) := by grind
    rw [this, Rat.floor_intCast]
  rw [a, b]; decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Concepts"
  [ ⟨``scalable_viewbox, .spec, s, "spec:concepts.html#Scalable", "-",
      ["concepts.Scalable", "concepts.Intro", "concepts.Chapter", "concepts.Concepts"],
      "Scaling the viewport by k scales the stretched drawing by k."⟩,
    ⟨``namespace_identity, .spec, s, "spec:concepts.html#Namespace", "-",
      ["concepts.Namespace", "concepts.XML"],
      "Elements are identified by namespace and local name; only the SVG namespace is SVG."⟩,
    ⟨``symbol_instances, .spec, s, "spec:concepts.html#Symbols", "-", ["concepts.Symbols"],
      "Instances of one symbol differ exactly by their use translations."⟩,
    ⟨``raster_resolution_dependent, .spec, s, "spec:concepts.html#RasterEffects", "-",
      ["concepts.RasterEffects"], "Raster effects depend on the sampling resolution."⟩]

end SvgSkiaLean.Spec.Concepts.KeyConcepts
