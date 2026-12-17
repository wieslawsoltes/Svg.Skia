import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine
import SvgSkiaLean.Core.Models.FloatModel

/-!
  # src/ShimSkiaSharp/SKMatrix.cs

  Implementation model of `ShimSkiaSharp.SKMatrix`: factory fast paths, `PreConcat` /
  `PostConcat` order, `MapPoint`/`MapRect`, `TryInvert`, and the `Equals`/`GetHashCode`
  contract (including two defects: perspective-blind equality and the commutative
  additive hash that collides for every `rotate(θ)` / `rotate(-θ)` pair).
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKMatrix
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.FloatModel

/-- `CreateTranslation(0,0)` / `CreateScale(1,1)` / `CreateScale(1,1,px,py)` / `CreateSkew(0,0)`
    early-return `Identity`; the general formula agrees, so the fast paths are sound. -/
theorem factory_fast_paths_sound (px py : Rat) :
    Mat.translate 0 0 = Mat.id ∧ Mat.scale 1 1 = Mat.id ∧
    Mat.scaleAbout 1 1 px py = Mat.id ∧ Mat.skew 0 0 = Mat.id ∧ Mat.rotCS 1 0 = Mat.id := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;>
    (apply Mat.ext' <;> simp only [Mat.translate, Mat.scale, Mat.scaleAbout, Mat.skew, Mat.rotCS,
      Mat.id] <;> grind)

/-- `a.PreConcat(b)` applies `b` first; `a.PostConcat(b)` applies `a` first; `a * b = a.PreConcat(b)`. -/
theorem pre_post_concat_order (a b : Mat) (p : Point) :
    (a.concat b).map p = a.map (b.map p) ∧ (b.concat a).map p = b.map (a.map p) :=
  ⟨map_concat a b p, map_concat b a p⟩

/-- `Concat` is associative with `Identity` as unit, so `SKCanvas.SetMatrix` accumulation
    (`TotalMatrix = TotalMatrix.PreConcat(delta)`) is order-correct for any delta sequence. -/
theorem concat_monoid (a b c : Mat) :
    (a.concat b).concat c = a.concat (b.concat c) ∧ Mat.id.concat a = a ∧ a.concat Mat.id = a :=
  ⟨concat_assoc a b c, concat_id_left a, concat_id_right a⟩

/-- Model of `MapRect`: bounding box of the four mapped corners. -/
def mapRect (m : Mat) (r : Rect) : Rect :=
  let tl := m.map ⟨r.l, r.t⟩
  let tr := m.map ⟨r.r, r.t⟩
  let br := m.map ⟨r.r, r.b⟩
  let bl := m.map ⟨r.l, r.b⟩
  ⟨rmin (rmin tl.x tr.x) (rmin br.x bl.x), rmin (rmin tl.y tr.y) (rmin br.y bl.y),
   rmax (rmax tl.x tr.x) (rmax br.x bl.x), rmax (rmax tl.y tr.y) (rmax br.y bl.y)⟩

/-- `MapRect` encloses the image of every corner (hence, by convexity, of the whole rect). -/
theorem map_rect_encloses_corners (m : Mat) (r : Rect) :
    (mapRect m r).containsPt (m.map ⟨r.l, r.t⟩) ∧ (mapRect m r).containsPt (m.map ⟨r.r, r.b⟩) ∧
    (mapRect m r).containsPt (m.map ⟨r.r, r.t⟩) ∧ (mapRect m r).containsPt (m.map ⟨r.l, r.b⟩) := by
  simp only [mapRect, Rect.containsPt]
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ⟨?_, ?_, ?_, ?_⟩, ⟨?_, ?_, ?_, ?_⟩, ⟨?_, ?_, ?_, ?_⟩⟩ <;>
    simp only [rmin, rmax] <;> repeat' split <;> grind

/-- `MapRect` output is always normalised (`Left ≤ Right`, `Top ≤ Bottom`). -/
theorem map_rect_sorted (m : Mat) (r : Rect) : (mapRect m r).Sorted := by
  simp only [mapRect, Rect.Sorted]
  constructor <;> simp only [rmin, rmax] <;> repeat' split <;> grind

/-- `TryInvert` succeeds iff `det ≠ 0`, and the produced inverse is a two-sided inverse. -/
theorem try_invert_correct (m : Mat) :
    (m.inv? = none ↔ m.det = 0) ∧
    (∀ i, m.inv? = some i → i.concat m = Mat.id ∧ m.concat i = Mat.id) :=
  ⟨inv_none_iff m, fun _ h => ⟨inv_concat_left h, inv_concat_right h⟩⟩

/-- Full 3×3 shim matrix including the perspective row. -/
structure Mat9 where
  m : Mat
  p0 : Rat
  p1 : Rat
  p2 : Rat
  deriving DecidableEq

/-- `SKMatrix.Equals` compares only the six affine fields. -/
def shimEquals (a b : Mat9) : Bool := decide (a.m = b.m)

/-- DEFECT (perspective-blind equality): `Equals`/`IsIdentity` report a matrix with a non-trivial
    perspective row as equal to `Identity`. -/
theorem equals_ignores_perspective :
    shimEquals ⟨Mat.id, 1, 0, 1⟩ ⟨Mat.id, 0, 0, 1⟩ = true ∧
    (⟨Mat.id, 1, 0, 1⟩ : Mat9) ≠ ⟨Mat.id, 0, 0, 1⟩ := by
  refine ⟨by simp [shimEquals], ?_⟩
  intro h; cases h

/-- `GetHashCode` = sum of the six field hashes. -/
def hashSum (h : Rat → Int) (m : Mat) : Int :=
  h m.sx + h m.ky + h m.kx + h m.sy + h m.tx + h m.ty

/-- PERF DEFECT (hash collisions): the additive hash is invariant under swapping `SkewX`/`SkewY`,
    so *every* rotation `rotate(θ)` collides with `rotate(-θ)` (and every `scale(a,b)` with
    `scale(b,a)`), for any per-field hash function. -/
theorem hash_rotation_pair_collides (h : Rat → Int) (c s : Rat) :
    hashSum h (Mat.rotCS c s) = hashSum h (Mat.rotCS c (-s)) ∧
    hashSum h (Mat.scale c s) = hashSum h (Mat.scale s c) := by
  simp only [hashSum, Mat.rotCS, Mat.scale, Rat.neg_neg]; constructor <;> omega

/-- `Equals` on IEEE floats is not reflexive: a matrix carrying a NaN component is not equal to
    itself, so it can never be found again as a dictionary/cache key. -/
theorem equals_not_reflexive_with_nan : F.eq .nan .nan = false ∧ F.eq (.fin 1) (.fin 1) = true := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let f := "src/ShimSkiaSharp/SKMatrix.cs"
  let s := "ShimSkiaSharp/SKMatrix"
  [ ⟨``factory_fast_paths_sound, .impl, s, f, "L35-L174", ["coords.TransformAttribute"],
      "Identity fast paths of CreateTranslation/CreateScale/CreateSkew agree with the general formula."⟩,
    ⟨``pre_post_concat_order, .impl, s, f, "L194-L237", ["coords.NestedTransformations"],
      "PreConcat applies the argument first, PostConcat last; operator* is PreConcat."⟩,
    ⟨``concat_monoid, .impl, s, f, "L194-L237", ["coords.NestedTransformations"],
      "Concat is associative with Identity as two-sided unit."⟩,
    ⟨``map_rect_encloses_corners, .impl, s, f, "L239-L257", ["coords.ObjectBoundingBoxUnits"],
      "MapRect encloses the image of all four corners."⟩,
    ⟨``map_rect_sorted, .impl, s, f, "L239-L257", [],
      "MapRect output is normalised (Left<=Right, Top<=Bottom)."⟩,
    ⟨``try_invert_correct, .impl, s, f, "L266-L291", ["coords.TransformAttribute"],
      "TryInvert fails iff det=0 and otherwise returns a two-sided inverse."⟩,
    ⟨``equals_ignores_perspective, .impl, s, f, "L293-L303", [],
      "DEFECT: Equals/IsIdentity ignore Persp0..2."⟩,
    ⟨``hash_rotation_pair_collides, .perf, s, f, "L307-L312", [],
      "PERF DEFECT: additive GetHashCode collides for rotate(t)/rotate(-t) and scale(a,b)/scale(b,a)."⟩,
    ⟨``equals_not_reflexive_with_nan, .impl, s, f, "L293-L303", [],
      "Equals is not reflexive for NaN components (cache key hazard)."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKMatrix
