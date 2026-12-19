import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs — quantified laws

  Finite blob coordinates and the starting point of geometry-bound estimates.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart06Depth

inductive F | nan | posInf | negInf | finite (v : Int)

/-- `IsFinitePositionedTextBlobCoordinate`. -/
def isFiniteCoordinate : F → Bool
  | .nan | .posInf | .negInf => false
  | .finite _ => true

theorem is_finite_coordinate_iff (x : F) : isFiniteCoordinate x = true ↔ ∃ v, x = .finite v := by
  cases x <;> simp [isFiniteCoordinate]

/-- `EstimateGeometryBounds`: measuring starts at the first `x`/`y` (already in device units),
    or 0 when the list is empty. -/
def estimateBounds {R : Type} (measure : Int → Int → R) (xs ys : List Int) : R :=
  measure (xs.head?.getD 0) (ys.head?.getD 0)

theorem estimate_bounds_start {R : Type} (measure : Int → Int → R) (x y : Int) (xs ys : List Int) :
    estimateBounds measure [] [] = measure 0 0 ∧
    estimateBounds measure (x :: xs) (y :: ys) = measure x y ∧
    estimateBounds measure (x :: xs) [] = measure x 0 ∧
    estimateBounds measure [] (y :: ys) = measure 0 y := by
  simp [estimateBounds]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part06"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs"
  [ ⟨``is_finite_coordinate_iff, .impl, s, f, "L87-L88", [], "Only finite coordinates are accepted for positioned text blobs."⟩,
    ⟨``estimate_bounds_start, .impl, s, f, "L96-L105", [], "Bounds estimation starts at the first x/y, defaulting each to 0."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart06Depth
