import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.cs — per-run glyph drawing

  SVG 1.1 §10.4: ligatures should not be formed across characters of different DOM text nodes
  (characters separated by markup) nor across different text chunks.

  The shared text layout keeps one `SvgSharedTextLayoutRun` per style source (the element that
  owns the characters); a new absolute position starts a new chunk/line. The draw loop iterates
  `line.CompilerRuns` and calls `DrawCodepointPlacements(run.StyleSource, run.Text,
  run.Placements, …)` for each run separately, so glyph clusters are formed from one run's text
  only.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextSharedRuns

structure Run (S : Type) where
  style : S
  text : List Char

/-- The line's glyph output: each run is shaped on its own (`shape` = `DrawCodepointPlacements`). -/
def drawLine {S G : Type} (shape : S → List Char → List G) : List (Run S) → List G
  | [] => []
  | r :: rs => shape r.style r.text ++ drawLine shape rs

/-- Drawing is local to runs: the glyphs of a sequence of runs are the glyphs of its parts, so
    no glyph (ligature) is formed from characters of two different runs. -/
theorem draw_local {S G : Type} (shape : S → List Char → List G) (rs₁ rs₂ : List (Run S)) :
    drawLine shape (rs₁ ++ rs₂) = drawLine shape rs₁ ++ drawLine shape rs₂ := by
  induction rs₁ with
  | nil => rfl
  | cons r rs ih => simp [drawLine, ih]

/-- A run's glyphs do not depend on its neighbours' text. -/
theorem run_glyphs_independent {S G : Type} (shape : S → List Char → List G) (r : Run S)
    (before after : List (Run S)) :
    drawLine shape (before ++ r :: after) =
      drawLine shape before ++ shape r.style r.text ++ drawLine shape after := by
  rw [draw_local]; simp [drawLine]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout"
  [ ⟨``draw_local, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.cs", "L85-L116",
      ["text.TextLayoutIntroduction#6", "text.TextLayoutIntroduction#7"],
      "Each run is shaped and drawn on its own: no ligature spans two runs."⟩,
    ⟨``run_glyphs_independent, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.cs", "L85-L116", ["text.TextLayoutIntroduction#6"],
      "A run's glyphs do not depend on neighbouring runs."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextSharedRuns
