import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part03.cs — quantified laws

  Which codepoints the shared layout renders at line edges.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLayoutPart03Depth

/-- `IsSharedRenderedCodepoint`. -/
def isSharedRendered (breakWhitespace preservesEdgeWhitespace : Bool) : Bool :=
  !breakWhitespace || preservesEdgeWhitespace

/-- Only break-opportunity whitespace in a style that does not preserve line-edge whitespace is
    left unrendered; every other codepoint is rendered. -/
theorem is_shared_rendered_iff (bw pe : Bool) :
    isSharedRendered bw pe = false ↔ bw = true ∧ pe = false := by
  cases bw <;> cases pe <;> simp [isSharedRendered]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part03"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part03.cs"
  [ ⟨``is_shared_rendered_iff, .impl, s, f, "L44-L48", [], "Only non-preserved break-opportunity whitespace is skipped by the shared layout."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLayoutPart03Depth
