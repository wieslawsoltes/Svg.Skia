import SvgSkiaLean.Core.Models.Rat

/-!
  # SvgSkiaLean.Core.Models.Geometry

  Exact points and LTRB rectangles mirroring `ShimSkiaSharp.SKPoint` / `SKRect`.
-/

namespace SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Rat

structure Point where
  x : Rat
  y : Rat
  deriving Repr, DecidableEq, Inhabited

def Point.add (p q : Point) : Point := ⟨p.x + q.x, p.y + q.y⟩
def Point.sub (p q : Point) : Point := ⟨p.x - q.x, p.y - q.y⟩
def Point.smul (k : Rat) (p : Point) : Point := ⟨k * p.x, k * p.y⟩
def Point.zero : Point := ⟨0, 0⟩

/-- `SKRect` (Left, Top, Right, Bottom). -/
structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat
  deriving Repr, DecidableEq, Inhabited

def Rect.width (q : Rect) : Rat := q.r - q.l
def Rect.height (q : Rect) : Rat := q.b - q.t
/-- `SKRect.Create(x, y, w, h)`. -/
def Rect.create (x y w h : Rat) : Rect := ⟨x, y, x + w, y + h⟩
/-- Normalised (non-inverted) rectangle. -/
def Rect.Sorted (q : Rect) : Prop := q.l ≤ q.r ∧ q.t ≤ q.b
/-- Point containment (closed), `SKRect.Contains(SKPoint)`. -/
def Rect.containsPt (q : Rect) (p : Point) : Prop :=
  q.l ≤ p.x ∧ p.x ≤ q.r ∧ q.t ≤ p.y ∧ p.y ≤ q.b
/-- `SKRect.Union`. -/
def Rect.union (a b : Rect) : Rect := ⟨rmin a.l b.l, rmin a.t b.t, rmax a.r b.r, rmax a.b b.b⟩
/-- Intersection (may be inverted when disjoint). -/
def Rect.inter (a b : Rect) : Rect := ⟨rmax a.l b.l, rmax a.t b.t, rmin a.r b.r, rmin a.b b.b⟩
/-- Rectangle containment. -/
def Rect.subset (a b : Rect) : Prop := b.l ≤ a.l ∧ b.t ≤ a.t ∧ a.r ≤ b.r ∧ a.b ≤ b.b
/-- `SKRect.Empty` / `default`. -/
def Rect.zero : Rect := ⟨0, 0, 0, 0⟩

theorem rect_create_width_height (x y w h : Rat) :
    (Rect.create x y w h).width = w ∧ (Rect.create x y w h).height = h := by
  simp only [Rect.create, Rect.width, Rect.height]; constructor <;> grind

theorem rect_union_comm (a b : Rect) : a.union b = b.union a := by
  simp [Rect.union, rmin_comm, rmax_comm]

theorem rect_union_assoc (a b c : Rect) : (a.union b).union c = a.union (b.union c) := by
  simp [Rect.union, rmin_assoc, rmax_assoc]

theorem rect_union_idem (a : Rect) : a.union a = a := by
  simp [Rect.union, rmin_self, rmax_self]

theorem rect_union_contains_left (a b : Rect) : a.subset (a.union b) := by
  exact ⟨rmin_le_left _ _, rmin_le_left _ _, le_rmax_left _ _, le_rmax_left _ _⟩

theorem rect_union_contains_right (a b : Rect) : b.subset (a.union b) := by
  exact ⟨rmin_le_right _ _, rmin_le_right _ _, le_rmax_right _ _, le_rmax_right _ _⟩

theorem rect_subset_refl (a : Rect) : a.subset a := by
  simp [Rect.subset]

theorem rect_subset_trans {a b c : Rect} (h1 : a.subset b) (h2 : b.subset c) : a.subset c := by
  unfold Rect.subset at *; grind

theorem rect_contains_mono {a b : Rect} {p : Point} (h : a.subset b) (hp : a.containsPt p) :
    b.containsPt p := by
  unfold Rect.subset Rect.containsPt at *; grind

theorem rect_union_sorted {a b : Rect} (ha : a.Sorted) (_hb : b.Sorted) : (a.union b).Sorted := by
  unfold Rect.Sorted Rect.union at *
  constructor
  · exact Rat.le_trans (rmin_le_left _ _) (Rat.le_trans ha.1 (le_rmax_left _ _))
  · exact Rat.le_trans (rmin_le_left _ _) (Rat.le_trans ha.2 (le_rmax_left _ _))

/-- The `SKRect.Empty` pitfall: `Rect.zero` is NOT a unit for `union`; folding bounds from
    `SKRect.Empty` drags the origin into every accumulated box. -/
theorem rect_zero_not_union_identity :
    (Rect.zero.union ⟨5, 5, 10, 10⟩) ≠ (⟨5, 5, 10, 10⟩ : Rect) := by
  decide

theorem rect_inter_subset_left (a b : Rect) : (a.inter b).subset a := by
  exact ⟨le_rmax_left _ _, le_rmax_left _ _, rmin_le_left _ _, rmin_le_left _ _⟩

theorem rect_inter_subset_right (a b : Rect) : (a.inter b).subset b := by
  exact ⟨le_rmax_right _ _, le_rmax_right _ _, rmin_le_right _ _, rmin_le_right _ _⟩

theorem rect_inter_comm (a b : Rect) : a.inter b = b.inter a := by
  simp [Rect.inter, rmin_comm, rmax_comm]

theorem rect_inter_contains {a b : Rect} {p : Point} (ha : a.containsPt p) (hb : b.containsPt p) :
    (a.inter b).containsPt p := by
  unfold Rect.containsPt Rect.inter rmin rmax at *
  refine ⟨?_, ?_, ?_, ?_⟩ <;> split <;> grind

end SvgSkiaLean.Core.Models.Geometry
