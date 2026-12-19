import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/Editing/SKPathEditingExtensions.cs — quantified laws (#612)
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPathEditingExtensionsDepth

def absR (x : Rat) : Rat := if x < 0 then -x else x

theorem abs_r_neg (x : Rat) : absR (-x) = absR x := by
  unfold absR; split <;> split <;> grind

/-- `TransformArcEllipse`: when the rotation is a multiple of 180°, the ellipse axes stay on the
    coordinate axes and each radius is scaled by the magnitude of its own scale factor. -/
def alignedArc (rx ry rot sx sy : Rat) : Rat × Rat × Rat := (rx * absR sx, ry * absR sy, rot)

theorem aligned_arc_scales_axes (rx ry rot sx sy : Rat) :
    alignedArc rx ry rot sx sy = (rx * absR sx, ry * absR sy, rot) ∧
    alignedArc rx ry rot (-sx) (-sy) = alignedArc rx ry rot sx sy := by
  refine ⟨rfl, ?_⟩
  simp only [alignedArc, abs_r_neg]

/-- General branch: the radii are `q + r` and `|q - r|` for the two non-negative singular-value
    halves, so the first transformed radius is never smaller than the second. -/
theorem general_arc_major_ge_minor (q r : Rat) (hq : 0 ≤ q) (hr : 0 ≤ r) :
    absR (q - r) ≤ q + r ∧ 0 ≤ absR (q - r) := by
  simp only [absR]; split <;> constructor <;> grind

/-- `IsAxisAligned`: no skew and the identity perspective row. -/
def isAxisAligned (skewX skewY p0 p1 p2 : Rat) : Bool :=
  skewX == 0 && skewY == 0 && p0 == 0 && p1 == 0 && p2 == 1

theorem is_axis_aligned_iff (skewX skewY p0 p1 p2 : Rat) :
    isAxisAligned skewX skewY p0 p1 p2 = true ↔
      skewX = 0 ∧ skewY = 0 ∧ p0 = 0 ∧ p1 = 0 ∧ p2 = 1 := by
  simp [isAxisAligned, and_assoc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/Editing/SKPathEditingExtensions"
  let f := "src/ShimSkiaSharp/Editing/SKPathEditingExtensions.cs"
  [ ⟨``aligned_arc_scales_axes, .impl, s, f, "L189-L226", [], "Axis-aligned arcs scale each radius by |scale| and keep the rotation; mirroring changes nothing."⟩,
    ⟨``general_arc_major_ge_minor, .impl, s, f, "L189-L226", [], "Rotated arcs get a major radius never smaller than the minor radius."⟩,
    ⟨``is_axis_aligned_iff, .impl, s, f, "L228-L235", [], "A matrix is axis-aligned exactly when it has no skew and the identity perspective row."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPathEditingExtensionsDepth
