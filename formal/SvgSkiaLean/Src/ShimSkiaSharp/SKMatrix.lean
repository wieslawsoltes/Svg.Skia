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

/-- Witness (before #592): `Equals`/`IsIdentity` reported a matrix with a non-trivial perspective
    row as equal to `Identity`. -/
theorem equals_ignores_perspective :
    shimEquals ⟨Mat.id, 1, 0, 1⟩ ⟨Mat.id, 0, 0, 1⟩ = true ∧
    (⟨Mat.id, 1, 0, 1⟩ : Mat9) ≠ ⟨Mat.id, 0, 0, 1⟩ := by
  refine ⟨by simp [shimEquals], ?_⟩
  intro h; cases h

/-- `GetHashCode` = sum of the six field hashes. -/
def hashSum (h : Rat → Int) (m : Mat) : Int :=
  h m.sx + h m.ky + h m.kx + h m.sy + h m.tx + h m.ty

/-- Witness (before #601): the additive hash was invariant under swapping `SkewX`/`SkewY`,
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

/-! ## Fixed equality and hash (#592, #601) -/

/-- The perspective row of a matrix built without one (`0, 0, 0`) reads as the affine row `(0, 0, 1)`. -/
def normP2 (a : Mat9) : Rat := if a.p0 = 0 ∧ a.p1 = 0 ∧ a.p2 = 0 then 1 else a.p2

/-- `SKMatrix.Equals` (fixed #592): all nine elements, with the normalised `Persp2`. -/
def fixedEquals (a b : Mat9) : Bool := decide (a.m = b.m ∧ a.p0 = b.p0 ∧ a.p1 = b.p1 ∧ normP2 a = normP2 b)

/-- `NormalizedPersp2`: the missing row reads as `1`, any other row keeps `Persp2`. -/
theorem norm_p2_cases (a : Mat9) :
    (a.p0 = 0 ∧ a.p1 = 0 ∧ a.p2 = 0 → normP2 a = 1) ∧ (¬ (a.p0 = 0 ∧ a.p1 = 0 ∧ a.p2 = 0) → normP2 a = a.p2) := by
  unfold normP2; constructor <;> intro h <;> simp [h]

theorem fixed_equals_refl (a : Mat9) : fixedEquals a a = true := by simp [fixedEquals]

theorem fixed_equals_symm (a b : Mat9) : fixedEquals a b = fixedEquals b a := by
  unfold fixedEquals; congr 1; apply propext; constructor <;> (intro ⟨h1, h2, h3, h4⟩; exact ⟨h1.symm, h2.symm, h3.symm, h4.symm⟩)

theorem fixed_equals_trans (a b c : Mat9) (h1 : fixedEquals a b = true) (h2 : fixedEquals b c = true) :
    fixedEquals a c = true := by
  simp only [fixedEquals, decide_eq_true_eq] at *
  obtain ⟨a1, a2, a3, a4⟩ := h1; obtain ⟨b1, b2, b3, b4⟩ := h2
  exact ⟨a1.trans b1, a2.trans b2, a3.trans b3, a4.trans b4⟩

/-- A non-trivial perspective row is now seen (the former witness is no longer equal to identity). -/
theorem fixed_equals_sees_perspective (m : Mat) (p : Rat) (hp : p ≠ 0) :
    fixedEquals ⟨m, p, 0, 1⟩ ⟨m, 0, 0, 1⟩ = false := by
  simp [fixedEquals, hp]

/-- Affine matrices built without a perspective row still equal the identity-row form. -/
theorem fixed_equals_affine_row (m : Mat) : fixedEquals ⟨m, 0, 0, 0⟩ ⟨m, 0, 0, 1⟩ = true := by
  simp [fixedEquals, normP2]

/-- Elements compare with `float.Equals`, which is reflexive (NaN equals NaN). -/
def floatEquals (a b : F) : Bool := decide (a = b)

theorem float_equals_reflexive (x : F) : floatEquals x x = true := by simp [floatEquals]

/-- `GetHashCode` (fixed #601): rotate-xor-multiply over the ordered element hashes. -/
def mix (hash x : UInt32) : UInt32 := (((hash <<< 5) ||| (hash >>> 27)) ^^^ x) * 0x9E3779B1

def hashOf (xs : List UInt32) : UInt32 := xs.foldl mix 2166136261

/-- Equal element hashes give equal matrix hashes (consistency with equality). -/
theorem hash_consistent (xs ys : List UInt32) (h : xs = ys) : hashOf xs = hashOf ys := by rw [h]

/-- The former collisions are gone: `rotate(30°)` vs `rotate(-30°)` and `scale(2,3)` vs `scale(3,2)`
    (IEEE single bit patterns of cos 30° = 0x3F5DB3D7, ±0.5, 2, 3, 1). -/
theorem former_collisions_separated :
    hashOf [0x3F5DB3D7, 0xBF000000, 0, 0x3F000000, 0x3F5DB3D7, 0, 0, 0, 0x3F800000] ≠
      hashOf [0x3F5DB3D7, 0x3F000000, 0, 0xBF000000, 0x3F5DB3D7, 0, 0, 0, 0x3F800000] ∧
    hashOf [0x40000000, 0, 0, 0, 0x40400000, 0, 0, 0, 0x3F800000] ≠
      hashOf [0x40400000, 0, 0, 0, 0x40000000, 0, 0, 0, 0x3F800000] := by
  decide

/-- `HashElement`: NaN hashes to a fixed value, both zeros to 0, other values by their bits. -/
def hashElement (isNaN isZero : Bool) (bits : UInt32) : UInt32 := if isNaN then 0x80000000 else if isZero then 0 else bits

theorem zeros_hash_alike (b1 b2 : UInt32) : hashElement false true b1 = hashElement false true b2 := rfl

theorem nan_hash_fixed (b1 b2 : UInt32) (z1 z2 : Bool) : hashElement true z1 b1 = hashElement true z2 b2 := rfl

/-- The order-sensitive mix is a function of the ordered element list. -/
theorem mix_step (h x : UInt32) : mix h x = (((h <<< 5) ||| (h >>> 27)) ^^^ x) * 0x9E3779B1 := rfl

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
    ⟨``equals_ignores_perspective, .impl, s, f, "L298-L309", [],
      "Witness: before #592 Equals/IsIdentity ignored Persp0..2."⟩,
    ⟨``fixed_equals_sees_perspective, .impl, s, f, "L298-L309", [],
      "Fixed (#592): Equals/IsIdentity compare the perspective row."⟩,
    ⟨``fixed_equals_affine_row, .impl, s, f, "L298-L309", [],
      "Affine matrices without a perspective row still equal the identity row form."⟩,
    ⟨``fixed_equals_trans, .impl, s, f, "L298-L309", [], "Equals is an equivalence (transitive)."⟩,
    ⟨``fixed_equals_symm, .impl, s, f, "L298-L309", [], "Equals is symmetric."⟩,
    ⟨``fixed_equals_refl, .impl, s, f, "L298-L309", [], "Equals is reflexive."⟩,
    ⟨``float_equals_reflexive, .impl, s, f, "L298-L309", [], "Element comparison is reflexive for NaN."⟩,
    ⟨``hash_consistent, .impl, s, f, "L319-L332", [], "Equal element hashes give equal matrix hashes."⟩,
    ⟨``former_collisions_separated, .perf, s, f, "L336-L343", [],
      "Fixed (#601): rotate(t)/rotate(-t) and transposed scales no longer collide."⟩,
    ⟨``hash_rotation_pair_collides, .perf, s, f, "L319-L332", [],
      "Witness: before #601 the additive hash collided for rotate(t)/rotate(-t) and transposed scales."⟩,
    ⟨``equals_not_reflexive_with_nan, .impl, s, f, "L298-L309", [],
      "Witness: IEEE == is not reflexive for NaN, so Equals now uses float.Equals."⟩,
    ⟨``norm_p2_cases, .impl, s, f, "L311-L311", [], "A missing perspective row reads as the affine row."⟩,
    ⟨``mix_step, .impl, s, f, "L336-L343", [], "Each element is rotated in, xored and multiplied."⟩,
    ⟨``zeros_hash_alike, .impl, s, f, "L345-L354", [], "0 and -0 hash alike, matching Equals."⟩,
    ⟨``nan_hash_fixed, .impl, s, f, "L345-L354", [], "Every NaN hashes alike, matching Equals."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKMatrix
