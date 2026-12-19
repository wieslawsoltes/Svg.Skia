import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLineAreaProvider.cs — `SvgTextLineShape` intervals

  `EffectiveBounds` (padding minus margin insets the shape), `ResolveHorizontalIntervals` /
  `ResolveVerticalIntervals` (sample the line band; intersect across samples unless any block
  overlap counts), `ResolveHorizontalIntervalsAt` / `ResolveVerticalIntervalsAt` (scanline
  crossings with even-odd or non-zero filling) with their `AddInterval`,
  `GetLineBandSampleCoordinates` (with `AddUnique`), `IntersectIntervals` and `NormalizeIntervals`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineShapeIntervals

/-- `EffectiveBounds` on one axis: inset by padding minus margin; empty when it collapses. -/
def effective (lo hi padding margin : Rat) : Option (Rat × Rat) :=
  let inset := padding - margin
  if lo + inset < hi - inset then some (lo + inset, hi - inset) else none

theorem effective_plain (lo hi : Rat) (h : lo < hi) : effective lo hi 0 0 = some (lo, hi) := by
  simp [effective]; constructor
  · grind
  · constructor <;> grind

theorem effective_margin_grows (lo hi m : Rat) (h : lo < hi) (hm : 0 ≤ m) :
    ∃ r, effective lo hi 0 m = some r ∧ r.1 ≤ lo ∧ hi ≤ r.2 := by
  refine ⟨(lo + (0 - m), hi - (0 - m)), ?_, ?_, ?_⟩
  · simp only [effective]; split
    · rfl
    · next h' => exact absurd (by grind) h'
  · simp; grind
  · simp; grind

/-- Interval resolution guard: no overlap with the band, or a degenerate shape, gives nothing;
    shapes without samples use their whole bounds. -/
def resolve (overlaps : Bool) (samples : Nat) (bounds : Rat × Rat) (sampled : List (Rat × Rat)) : List (Rat × Rat) :=
  if !overlaps then [] else if samples < 2 then [bounds] else sampled

theorem resolve_outside (n : Nat) (b : Rat × Rat) (s : List (Rat × Rat)) : resolve false n b s = [] := rfl

theorem resolve_unsampled (b : Rat × Rat) (s : List (Rat × Rat)) : resolve true 1 b s = [b] := rfl

theorem resolve_vertical_unsampled (b : Rat × Rat) (s : List (Rat × Rat)) : resolve true 0 b s = [b] := rfl

/-- Even-odd filling pairs consecutive crossings. -/
def evenOdd : List Rat → List (Rat × Rat)
  | a :: b :: rest => (a, b) :: evenOdd rest
  | _ => []

theorem even_odd_count : ∀ xs : List Rat, (evenOdd xs).length = xs.length / 2
  | _ :: _ :: rest => by simp [evenOdd, even_odd_count rest]; omega
  | [_] => by simp [evenOdd]
  | [] => rfl

/-- Non-zero filling: an interval opens when the winding becomes non-zero and closes at zero. -/
def nonZero : List (Rat × Int) → Int → Option Rat → List (Rat × Rat)
  | [], _, _ => []
  | (x, d) :: rest, w, start =>
    let w' := w + d
    if w = 0 ∧ w' ≠ 0 then nonZero rest w' (some x)
    else if w ≠ 0 ∧ w' = 0 then
      match start with
      | some s => (s, x) :: nonZero rest w' none
      | none => nonZero rest w' none
    else nonZero rest w' start

theorem non_zero_nested : nonZero [(0, 1), (2, 1), (8, -1), (10, -1)] 0 none = [(0, 10)] := by decide +kernel

theorem non_zero_hole : nonZero [(0, 1), (2, -1), (8, 1), (10, -1)] 0 none = [(0, 2), (8, 10)] := by decide +kernel

theorem even_odd_hole : evenOdd [0, 2, 8, 10] = [(0, 2), (8, 10)] := rfl

/-- `AddInterval`: clamp to the bounds after insetting; keep only intervals wider than the tolerance. -/
def addInterval (lo hi inset tol a b : Rat) : Option (Rat × Rat) :=
  let l := max lo (min a b + inset)
  let r := min hi (max a b - inset)
  if l + tol < r then some (l, r) else none

theorem add_interval_inside (lo hi i t a b : Rat) (r : Rat × Rat) (h : addInterval lo hi i t a b = some r) :
    lo ≤ r.1 ∧ r.2 ≤ hi := by
  unfold addInterval at h; dsimp only at h
  split at h
  · cases h; constructor
    · rw [Rat.max_def]; split <;> grind
    · rw [Rat.min_def]; split <;> grind
  · cases h

theorem add_interval_vertical_narrow (lo hi i a : Rat) (hi0 : 0 ≤ i) : addInterval lo hi i 1 a a = none := by
  unfold addInterval; dsimp only
  split
  · next h =>
    exfalso
    have h1 : max lo (min a a + i) ≥ min a a + i := by rw [Rat.max_def]; split <;> grind
    have h2 : min hi (max a a - i) ≤ max a a - i := by rw [Rat.min_def]; split <;> grind
    have h3 : min a a = a := by rw [Rat.min_def]; split <;> grind
    have h4 : max a a = a := by rw [Rat.max_def]; split <;> grind
    have := hi0
    grind
  · rfl

/-- `GetLineBandSampleCoordinates`: no overlap gives no samples; a band overlap gives at most three
    distinct samples. -/
def bandSamples (lineStart lineEnd lo hi : Rat) : List Rat :=
  let s := max lineStart lo
  let e := min lineEnd hi
  if e < s then [] else if e - s ≤ 1/10000 then [(s + e) / 2] else
    let inset := min (1/100) ((e - s) / 4)
    [s + inset, (s + e) / 2, e - inset]

theorem band_samples_disjoint : bandSamples 0 1 2 3 = [] := by decide +kernel

theorem band_samples_count (a b c d : Rat) : (bandSamples a b c d).length ≤ 3 := by
  unfold bandSamples; dsimp only; split
  · simp
  · split <;> simp

/-- `AddUnique`: near-duplicate coordinates are not added again. -/
def addUnique (xs : List Rat) (x : Rat) : List Rat := if xs.any (fun y => max (y - x) (x - y) ≤ 1/10000) then xs else xs ++ [x]

theorem add_unique_duplicate (xs : List Rat) (x : Rat) : addUnique (xs ++ [x]) x = xs ++ [x] := by
  have : (xs ++ [x]).any (fun y => max (y - x) (x - y) ≤ 1/10000) = true := by
    simp only [List.any_eq_true, List.mem_append, List.mem_singleton, decide_eq_true_eq]
    exact ⟨x, Or.inr rfl, by rw [Rat.max_def]; split <;> grind⟩
  simp [addUnique, this]

/-- `IntersectIntervals`: pairwise intersections wider than the tolerance. -/
def intersect (as bs : List (Rat × Rat)) (tol : Rat) : List (Rat × Rat) :=
  if as.isEmpty || bs.isEmpty then [] else
  as.flatMap fun a => bs.filterMap fun b =>
    let s := max a.1 b.1
    let e := min a.2 b.2
    if s + tol < e then some (s, e) else none

theorem intersect_empty (bs : List (Rat × Rat)) (t : Rat) : intersect [] bs t = [] := rfl

theorem intersect_vector : intersect [(0, 10)] [(2, 4), (8, 12)] 0 = [(2, 4), (8, 10)] := by decide +kernel

/-- `NormalizeIntervals`: sorted intervals merge when they touch. -/
def mergeSorted : List (Rat × Rat) → List (Rat × Rat)
  | a :: b :: rest => if b.1 ≤ a.2 + 1/10000 then mergeSorted ((a.1, max a.2 b.2) :: rest) else a :: mergeSorted (b :: rest)
  | rs => rs
termination_by rs => rs.length

theorem merge_sorted_vector : mergeSorted [(0, 2), (1, 3), (5, 6)] = [(0, 3), (5, 6)] := by
  simp [mergeSorted]; decide +kernel

theorem merge_sorted_single (r : Rat × Rat) : mergeSorted [r] = [r] := by simp [mergeSorted]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLineAreaProvider"
  let f := "src/Svg.SceneGraph/SvgTextLineAreaProvider.cs"
  [ ⟨``effective_plain, .impl, s, f, "L43-L54", [], "Shapes without padding or margin keep their bounds."⟩,
    ⟨``effective_margin_grows, .impl, s, f, "L43-L54", [], "shape-margin enlarges the shape."⟩,
    ⟨``resolve_outside, .impl, s, f, "L57-L100", [], "Lines outside the shape get no intervals."⟩,
    ⟨``resolve_unsampled, .impl, s, f, "L57-L100", [], "Unsampled shapes use their bounds."⟩,
    ⟨``even_odd_count, .impl, s, f, "L102-L185", ["property.fill-rule"], "Even-odd pairs consecutive crossings."⟩,
    ⟨``non_zero_nested, .impl, s, f, "L102-L185", ["property.fill-rule"], "Non-zero filling merges same-direction contours."⟩,
    ⟨``non_zero_hole, .impl, s, f, "L102-L185", ["property.fill-rule"], "Opposite contours leave a hole."⟩,
    ⟨``add_interval_inside, .impl, s, f, "L176-L184", [], "Intervals stay inside the shape bounds."⟩,
    ⟨``resolve_vertical_unsampled, .impl, s, f, "L187-L230", [], "Unsampled shapes give one vertical interval."⟩,
    ⟨``even_odd_hole, .impl, s, f, "L232-L315", ["property.fill-rule"], "Even-odd crossings make a hole."⟩,
    ⟨``add_interval_vertical_narrow, .impl, s, f, "L306-L314", [], "Intervals narrower than the tolerance are dropped."⟩,
    ⟨``band_samples_disjoint, .impl, s, f, "L317-L353", [], "Bands outside the shape have no samples."⟩,
    ⟨``band_samples_count, .impl, s, f, "L317-L353", [], "At most three band samples."⟩,
    ⟨``add_unique_duplicate, .impl, s, f, "L340-L352", [], "Duplicate samples are not added."⟩,
    ⟨``intersect_empty, .impl, s, f, "L355-L379", [], "Intersecting with nothing gives nothing."⟩,
    ⟨``intersect_vector, .impl, s, f, "L355-L379", [], "Intervals intersect pairwise."⟩,
    ⟨``merge_sorted_vector, .impl, s, f, "L381-L414", [], "Overlapping intervals merge."⟩,
    ⟨``merge_sorted_single, .impl, s, f, "L381-L414", [], "A single interval stays."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineShapeIntervals
