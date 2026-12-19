import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/ShimSkiaSharp/SKPath.cs

  `SKPath.ComputeBounds` folds `ComputePointBounds` over the contributing points starting from
  the sentinel `(MaxValue, MaxValue, MinValue, MinValue)`; `GetBounds` caches the result per
  `_version`, which every mutator increments.

  * Sentinel fold = exact union of contributing points whenever at least one point contributes.
  * Fixed (#585): a path with no contributing point (`[Close]`, `AddPoly([])`) returns
    `SKRect.Empty` instead of the inverted sentinel; the former result stays as a witness.
  * Cache coherence: with version bumps on every mutation, cached bounds always equal a fresh
    recomputation.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPath
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Geometry

/-- `ComputePointBounds(x, y, ref bounds)`. -/
def addPoint (b : Rect) (p : Point) : Rect :=
  ⟨rmin p.x b.l, rmin p.y b.t, rmax p.x b.r, rmax p.y b.b⟩

/-- Sentinel `new SKRect(float.MaxValue, float.MaxValue, float.MinValue, float.MinValue)`. -/
def sentinel (M : Rat) : Rect := ⟨M, M, -M, -M⟩

def implBounds (M : Rat) (pts : List Point) : Rect := pts.foldl addPoint (sentinel M)

/-- Specification: bounding box of the contributing points (none when there are none). -/
def specBounds : List Point → Option Rect
  | [] => none
  | p :: ps => some (ps.foldl addPoint ⟨p.x, p.y, p.x, p.y⟩)

def InRange (M : Rat) (p : Point) : Prop := -M ≤ p.x ∧ p.x ≤ M ∧ -M ≤ p.y ∧ p.y ≤ M

theorem add_point_sentinel {M : Rat} {p : Point} (h : InRange M p) :
    addPoint (sentinel M) p = ⟨p.x, p.y, p.x, p.y⟩ := by
  obtain ⟨h1, h2, h3, h4⟩ := h
  simp only [addPoint, sentinel, rmin, rmax, Rect.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- With at least one contributing point (all within float range), the sentinel fold computes
    exactly the specified bounding box. -/
theorem impl_bounds_eq_spec {M : Rat} {p : Point} {ps : List Point} (h : InRange M p) :
    specBounds (p :: ps) = some (implBounds M (p :: ps)) := by
  simp [specBounds, implBounds, List.foldl_cons, add_point_sentinel h]

/-- Every contributing point lies inside the computed bounds. -/
theorem add_point_contains (b : Rect) (p : Point) : (addPoint b p).containsPt p := by
  exact ⟨rmin_le_left _ _, le_rmax_left _ _, rmin_le_left _ _, le_rmax_left _ _⟩

theorem add_point_mono (b : Rect) (p : Point) : b.subset (addPoint b p) := by
  exact ⟨rmin_le_right _ _, rmin_le_right _ _, le_rmax_right _ _, le_rmax_right _ _⟩

theorem fold_contains_all (b : Rect) (ps : List Point) :
    b.subset (ps.foldl addPoint b) ∧ ∀ q ∈ ps, (ps.foldl addPoint b).containsPt q := by
  induction ps generalizing b with
  | nil => simp [rect_subset_refl]
  | cons p ps ih =>
      obtain ⟨h1, h2⟩ := ih (addPoint b p)
      refine ⟨rect_subset_trans (add_point_mono b p) h1, ?_⟩
      intro q hq
      simp only [List.mem_cons] at hq
      rcases hq with rfl | hq
      · exact rect_contains_mono h1 (add_point_contains b q)
      · exact h2 q hq

/-- Witness (before #585): a path whose commands contribute no point (only `Close`, or `AddPoly`
    with an empty list) reported the inverted sentinel: `Left > Right`, `Top > Bottom`. -/
theorem no_point_path_returns_inverted_sentinel {M : Rat} (hM : 0 < M) :
    specBounds [] = none ∧ implBounds M [] = sentinel M ∧
    (implBounds M []).r < (implBounds M []).l := by
  simp only [specBounds, implBounds, List.foldl_nil, sentinel, true_and]; grind

/-- `ComputeBounds` after #585: an inverted fold result means no point contributed → `Empty`. -/
def fixedBounds (M : Rat) (pts : List Point) : Rect :=
  let b := implBounds M pts
  if b.r < b.l ∨ b.b < b.t then Rect.zero else b

theorem fixed_no_point_path_empty {M : Rat} (hM : 0 < M) : fixedBounds M [] = Rect.zero := by
  simp only [fixedBounds, implBounds, List.foldl_nil, sentinel]
  have : -M < M := by grind
  simp [this]

/-- With a contributing point the guard never fires, so the fixed bounds are the specified box. -/
theorem fixed_bounds_eq_spec {M : Rat} {p : Point} {ps : List Point} (h : InRange M p) :
    specBounds (p :: ps) = some (fixedBounds M (p :: ps)) := by
  have hc := (fold_contains_all (sentinel M) (p :: ps)).2 p (by simp)
  have hg : ¬ ((implBounds M (p :: ps)).r < (implBounds M (p :: ps)).l ∨
      (implBounds M (p :: ps)).b < (implBounds M (p :: ps)).t) := by
    simp only [implBounds]; unfold Rect.containsPt at hc; grind
  simp only [fixedBounds, hg, ↓reduceIte]
  exact impl_bounds_eq_spec h

/-- AddLineBounds(x0,y0,x1,y1) = two point updates (branching on order is an optimisation). -/
def addLine (b : Rect) (p q : Point) : Rect :=
  ⟨if p.x < q.x then rmin p.x b.l else rmin q.x b.l,
   if p.y < q.y then rmin p.y b.t else rmin q.y b.t,
   if p.x < q.x then rmax q.x b.r else rmax p.x b.r,
   if p.y < q.y then rmax q.y b.b else rmax p.y b.b⟩

theorem add_line_eq_two_points (b : Rect) (p q : Point) :
    addLine b p q = addPoint (addPoint b p) q := by
  simp only [addLine, addPoint, rmin, rmax, Rect.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-! ### Version-stamped bounds cache -/

structure PathState where
  pts : List Point
  version : Nat
  cache : Option (Nat × Rect)

/-- Any mutator (`Add`, `Insert`, `Remove`, `RemoveAt`, indexer set, `Clear`) bumps `_version`. -/
def mutate (s : PathState) (f : List Point → List Point) : PathState :=
  { s with pts := f s.pts, version := s.version + 1 }

def getBounds (M : Rat) (s : PathState) : Rect × PathState :=
  match s.cache with
  | some (v, b) => if v = s.version then (b, s) else
      let b' := implBounds M s.pts; (b', { s with cache := some (s.version, b') })
  | none => let b' := implBounds M s.pts; (b', { s with cache := some (s.version, b') })

def Coherent (M : Rat) (s : PathState) : Prop :=
  ∀ v b, s.cache = some (v, b) → v = s.version → b = implBounds M s.pts

theorem mutate_coherent (M : Rat) (s : PathState) (f : List Point → List Point)
    (hv : ∀ v b, s.cache = some (v, b) → v ≤ s.version) : Coherent M (mutate s f) := by
  intro v b hc hver
  simp only [mutate] at hc hver
  have := hv v b hc; omega

/-- Cached bounds are never stale: `GetBounds` always returns the fresh computation. -/
theorem get_bounds_fresh (M : Rat) (s : PathState) (h : Coherent M s) :
    (getBounds M s).1 = implBounds M s.pts ∧ Coherent M (getBounds M s).2 := by
  unfold getBounds
  split
  · rename_i v b hc
    split
    · rename_i hv; exact ⟨h v b hc hv, h⟩
    · refine ⟨rfl, ?_⟩; intro v' b' hc' _; simp at hc'; obtain ⟨_, rfl⟩ := hc'; rfl
  · refine ⟨rfl, ?_⟩; intro v' b' hc' _; simp at hc'; obtain ⟨_, rfl⟩ := hc'; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPath"
  let f := "src/ShimSkiaSharp/SKPath.cs"
  [ ⟨``impl_bounds_eq_spec, .impl, s, f, "L508-L674", ["coords.ObjectBoundingBoxUnits", "types.BasicDataTypes"],
      "Sentinel bounds fold equals the specified bounding box when a point contributes."⟩,
    ⟨``fold_contains_all, .impl, s, f, "L508-L674", ["coords.ObjectBoundingBoxUnits"],
      "Computed path bounds contain every contributing point."⟩,
    ⟨``no_point_path_returns_inverted_sentinel, .impl, s, f, "L508-L527", [],
      "Witness: before #585 paths with no contributing points returned the inverted sentinel."⟩,
    ⟨``fixed_no_point_path_empty, .impl, s, f, "L508-L674", ["coords.ObjectBoundingBoxUnits"],
      "A path with no contributing point has empty bounds."⟩,
    ⟨``fixed_bounds_eq_spec, .impl, s, f, "L508-L674", ["coords.ObjectBoundingBoxUnits"],
      "With a contributing point the empty guard never fires; bounds equal the specified box."⟩,
    ⟨``add_line_eq_two_points, .impl, s, "src/ShimSkiaSharp/SKPathBoundsHelper.cs", "L18-L40", [],
      "AddLineBounds equals two point updates."⟩,
    ⟨``get_bounds_fresh, .impl, s, f, "L486-L506", [],
      "Version-stamped bounds cache always returns fresh bounds."⟩,
    ⟨``mutate_coherent, .impl, s, f, "L676-L854", [],
      "Every mutation bumps _version, invalidating cached bounds."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPath
