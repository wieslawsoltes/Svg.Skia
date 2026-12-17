import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Paths.PathData

/-!
  # SVG 1.1 §8.4 Distance along a path and the `pathLength` attribute

  Path length is the sum of segment lengths, with every `moveto` contributing zero.
  `pathLength` rescales author distances by `computed / pathLength`. `locate` implements
  `getPathSegAtLength` / `getPointAtLength`: the segment index and the offset inside it.
-/

namespace SvgSkiaLean.Spec.Paths.PathLength
open SvgSkiaLean.Spec.Paths.PathData

/-- A segment-length oracle is admissible when lengths are nonnegative and moves are free. -/
structure LengthOracle where
  len : Seg → Rat
  nonneg : ∀ s, 0 ≤ len s
  move_zero : ∀ p, len (.moveTo p) = 0

/-- Total length of a list of segments. -/
def totalLength (o : LengthOracle) (ss : List Seg) : Rat := (ss.map o.len).sum

/-- Path length is additive over concatenation. -/
theorem total_length_append (o : LengthOracle) (a b : List Seg) :
    totalLength o (a ++ b) = totalLength o a + totalLength o b := by
  simp [totalLength, List.sum_append]

/-- A `moveto` within a path has zero length: inserting one changes nothing. -/
theorem moveto_does_not_change_length (o : LengthOracle) (a b : List Seg) 
    (q : SvgSkiaLean.Core.Models.Geometry.Point) :
    totalLength o (a ++ Seg.moveTo q :: b) = totalLength o (a ++ b) := by
  simp [totalLength, List.sum_append, o.move_zero, Rat.zero_add]

theorem total_length_nonneg (o : LengthOracle) (ss : List Seg) : 0 ≤ totalLength o ss := by
  unfold totalLength
  induction ss with
  | nil => simp
  | cons s ss ih => simp only [List.map_cons, List.sum_cons]; have := o.nonneg s; grind

/-- `pathLength`: author distance `d` ↦ user-agent distance `d · computed / pathLength`. -/
def scaleByPathLength (pathLength computed d : Rat) : Rat := d * computed / pathLength

theorem path_length_scaling (pl computed d e : Rat) (h : pl ≠ 0) :
    scaleByPathLength pl computed pl = computed ∧ scaleByPathLength pl computed 0 = 0 ∧
    scaleByPathLength pl computed (d + e) =
      scaleByPathLength pl computed d + scaleByPathLength pl computed e := by
  simp only [scaleByPathLength]
  refine ⟨?_, ?_, ?_⟩
  · have := Rat.mul_div_cancel (a := computed) h; grind
  · grind
  · grind

/-- Locate distance `d` among segment lengths: `(segment index, offset within it)`. -/
def locate : List Rat → Rat → Nat × Rat
  | [], d => (0, d)
  | l :: ls, d => if d ≤ l then (0, d) else let r := locate ls (d - l); (r.1 + 1, r.2)

/-- The located offset plus the lengths of the preceding segments recovers `d`. -/
theorem locate_spec (ls : List Rat) (d : Rat) :
    (ls.take (locate ls d).1).sum + (locate ls d).2 = d := by
  induction ls generalizing d with
  | nil => simp [locate, Rat.zero_add]
  | cons l ls ih =>
    simp only [locate]
    split
    · simp [Rat.zero_add]
    · simp only [List.take_succ_cons, List.sum_cons]
      have := ih (d - l); grind

/-- For a distance within the first segment, it is that segment at offset `d`. -/
theorem locate_first (l : Rat) (ls : List Rat) (d : Rat) (h : d ≤ l) :
    locate (l :: ls) d = (0, d) := by simp [locate, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Paths"
  let a := "spec:paths.html#DistanceAlongAPath"
  [ ⟨``total_length_append, .spec, s, a, "-", ["paths.DistanceAlongAPath"],
      "Path length is additive over concatenated segments."⟩,
    ⟨``moveto_does_not_change_length, .spec, s, a, "-", ["paths.DistanceAlongAPath"],
      "A moveto inside a path contributes zero length."⟩,
    ⟨``total_length_nonneg, .spec, s, a, "-", ["paths.DistanceAlongAPath"],
      "Total path length is nonnegative."⟩,
    ⟨``path_length_scaling, .spec, s, "spec:paths.html#PathElement", "-",
      ["paths.PathElement", "paths.DistanceAlongAPath", "attribute.pathLength", "element.path"],
      "pathLength rescales distances linearly so that pathLength maps to the computed length."⟩,
    ⟨``locate_spec, .spec, s, "spec:paths.html#InterfaceSVGPathElement", "-",
      ["paths.InterfaceSVGPathElement", "paths.DistanceAlongAPath"],
      "getPathSegAtLength: preceding segment lengths plus the offset equal the distance."⟩,
    ⟨``locate_first, .spec, s, "spec:paths.html#InterfaceSVGPathElement", "-",
      ["paths.InterfaceSVGPathElement"], "Distances within the first segment locate there."⟩ ]

end SvgSkiaLean.Spec.Paths.PathLength
