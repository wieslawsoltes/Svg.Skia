import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/ShimSkiaSharp/SKRect.cs — `Create`, `Contains`, `Union`, `IsEmpty`.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKRect

open SvgSkiaLean.Core.Models.Geometry

/-- `Contains(SKPoint)` tests `p.X <= Left + Width` — equal to `p.X <= Right` exactly. -/
def containsImpl (r : Rect) (p : Point) : Prop :=
  r.l ≤ p.x ∧ p.x ≤ r.l + r.width ∧ r.t ≤ p.y ∧ p.y ≤ r.t + r.height

theorem contains_impl_eq_spec (r : Rect) (p : Point) : containsImpl r p ↔ r.containsPt p := by
  unfold containsImpl Rect.containsPt Rect.width Rect.height
  have e1 : r.l + (r.r - r.l) = r.r := by grind
  have e2 : r.t + (r.b - r.t) = r.b := by grind
  rw [e1, e2]

/-- `Contains(SKRect)` (both corners inside) is rectangle inclusion for sorted rects. -/
theorem contains_rect_iff_subset (a b : Rect) :
    (b.containsPt ⟨a.l, a.t⟩ ∧ b.containsPt ⟨a.r, a.b⟩) ↔ (a.subset b ∧ a.l ≤ b.r ∧ b.l ≤ a.r ∧ a.t ≤ b.b ∧ b.t ≤ a.b) := by
  unfold Rect.containsPt Rect.subset; constructor <;> intro h <;> grind

/-- `Union` is the least upper bound for rectangle inclusion. -/
theorem union_least {a b c : Rect} (ha : a.subset c) (hb : b.subset c) : (a.union b).subset c := by
  unfold Rect.subset Rect.union SvgSkiaLean.Core.Models.Rat.rmin SvgSkiaLean.Core.Models.Rat.rmax at *
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

theorem create_width_height (x y w h : Rat) :
    (Rect.create x y w h).width = w ∧ (Rect.create x y w h).height = h := rect_create_width_height x y w h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKRect"
  [
    ⟨``contains_impl_eq_spec, .impl, s, "src/ShimSkiaSharp/SKRect.cs", "L43-L47", ["coords.ObjectBoundingBoxUnits"],
      "Contains(point) via Left+Width equals closed containment."⟩,
    ⟨``contains_rect_iff_subset, .impl, s, "src/ShimSkiaSharp/SKRect.cs", "L49-L52", [],
      "Contains(rect) is inclusion for sorted rectangles."⟩,
    ⟨``union_least, .impl, s, "src/ShimSkiaSharp/SKRect.cs", "L54-L61", ["coords.ObjectBoundingBoxUnits"],
      "Union is the least enclosing rectangle."⟩,
    ⟨``create_width_height, .impl, s, "src/ShimSkiaSharp/SKRect.cs", "L33-L41", [],
      "Create(x,y,w,h) has width w and height h."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKRect
