import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part04.cs — quantified laws

  Drawing a resolved sequential run's fill.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart04Depth

inductive Align | left | center | right
  deriving DecidableEq

/-- A text draw: paint, alignment and position. -/
structure Draw (P : Type) where
  paint : P
  align : Align
  x : Int
  y : Int

/-- `DrawResolvedSequentialCompileRunFill`: no fill paint, no draw; otherwise one left-aligned
    draw at the run position (alignment was already applied when resolving `x`). -/
def drawRunFill {P : Type} (fill : Option P) (x y : Int) : Option (Draw P) :=
  match fill with
  | none => none
  | some p => some ⟨p, .left, x, y⟩

theorem draw_run_fill_cases {P : Type} (fill : Option P) (x y : Int) :
    ((drawRunFill fill x y).isSome = fill.isSome) ∧
    (∀ d, drawRunFill fill x y = some d → d.align = .left ∧ d.x = x ∧ d.y = y ∧ fill = some d.paint) := by
  cases fill with
  | none => simp [drawRunFill]
  | some p =>
    refine ⟨rfl, ?_⟩
    intro d h
    simp only [drawRunFill, Option.some.injEq] at h
    subst h
    exact ⟨rfl, rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part04"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part04.cs"
  [ ⟨``draw_run_fill_cases, .impl, s, f, "L150-L169", [], "A run fill draws once, left-aligned at the run position, exactly when a fill paint exists."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart04Depth
