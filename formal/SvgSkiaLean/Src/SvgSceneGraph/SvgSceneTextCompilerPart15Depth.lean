import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part15.cs — quantified laws

  Positioned text decorations are drawn overline, line-through, underline.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart15Depth

inductive Deco | overline | lineThrough | underline
  deriving DecidableEq

/-- `DrawPositionedDecorationKinds`: `flag` is the layer's decoration set, `should` the
    per-kind draw filter and `pathOk` whether the decoration path could be created. -/
def drawnDecorations (flag should pathOk : Deco → Bool) : List Deco :=
  (if flag .overline && should .overline && pathOk .overline then [Deco.overline] else []) ++
  (if flag .lineThrough && should .lineThrough && pathOk .lineThrough then [Deco.lineThrough] else []) ++
  (if flag .underline && should .underline && pathOk .underline then [Deco.underline] else [])

/-- A decoration is drawn exactly when it is set, allowed and has a path, at most once, and the
    drawing order is always overline, line-through, underline. -/
theorem drawn_decorations_order (flag should pathOk : Deco → Bool) (d : Deco) :
    (d ∈ drawnDecorations flag should pathOk ↔ flag d = true ∧ should d = true ∧ pathOk d = true) ∧
    (drawnDecorations flag should pathOk).Sublist [.overline, .lineThrough, .underline] := by
  constructor
  · unfold drawnDecorations
    cases d <;> split <;> split <;> split <;> simp_all
  · unfold drawnDecorations
    split <;> split <;> split <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part15"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part15.cs"
  [ ⟨``drawn_decorations_order, .impl, s, f, "L553-L584", [], "Decorations draw when set, allowed and pathable, in overline, line-through, underline order."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart15Depth
