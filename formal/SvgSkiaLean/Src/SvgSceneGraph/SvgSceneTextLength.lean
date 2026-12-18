import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — positioned runs with `textLength`,
  `ApplyInlineAdvance`

  SVG 1.1 §10.4/§10.5/§10.9:
  * the current text position advances after each glyph by its advance (the next glyph is drawn
    at the new position), along the inline-progression direction set by `writing-mode`
    (`lr`/`rl` horizontally, `tb` vertically);
  * `textLength`/`lengthAdjust` make the rendered length match `textLength`: `spacing` adds the
    same extra advance to each inter-character gap, `spacingAndGlyphs` scales the glyphs and their
    advances; start and end positions must be exact.

  The model follows the textLength branch of the positioned-codepoint run layout (the
  `GetOwnLengthAdjust(svgTextBase) == Spacing && resolvedCodepoints.Count > 1` →
  `extraGapAdvance = (specifiedLength - totalAdvance) / (Count - 1)`, else `glyphScaleX =
  specifiedLength / totalAdvance`), and `ApplyInlineAdvance` (`currentY += advance *
  GetInlineAdvanceDirection` in vertical writing modes, `currentX += advance` otherwise).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextLength

/-- Pen positions: `x₀ = start`, `xᵢ₊₁ = xᵢ + stepᵢ`. -/
def positions (start : Rat) : List Rat → List Rat
  | [] => [start]
  | s :: ss => start :: positions (start + s) ss

/-- The final pen position. -/
def penEnd (start : Rat) : List Rat → Rat
  | [] => start
  | s :: ss => penEnd (start + s) ss

/-- After each glyph the current text position advances by that glyph's step. -/
theorem pen_advances_by_step (start s : Rat) (ss : List Rat) :
    positions start (s :: ss) = start :: positions (start + s) ss := rfl

theorem pen_end_sum (start : Rat) (ss : List Rat) : penEnd start ss = start + ss.sum := by
  induction ss generalizing start with
  | nil => simp [penEnd]; grind
  | cons s ss ih => simp [penEnd, ih]; grind

inductive LengthAdjust | spacing | spacingAndGlyphs
  deriving DecidableEq, Repr

/-- The steps of a run of advances `a :: as` (natural advances of each character) adjusted to
    `textLength = len` with `lengthAdjust = adj`: `spacing` adds `extra` to every gap (all but
    the last character), otherwise every advance is scaled by `len / natural`. -/
def adjustedSteps (adj : LengthAdjust) (len : Rat) (a : Rat) (as : List Rat) : List Rat :=
  let natural := (a :: as).sum
  if adj = .spacing ∧ as ≠ [] then
    let extra := (len - natural) / as.length
    (a :: as).dropLast.map (· + extra) ++ [(a :: as).getLast (by simp)]
  else (a :: as).map (· * (len / natural))

theorem sum_map_add_const (l : List Rat) (c : Rat) :
    (l.map (· + c)).sum = l.sum + l.length * c := by
  induction l with
  | nil => simp; grind
  | cons x xs ih => simp [ih]; grind

theorem sum_map_mul_const (l : List Rat) (c : Rat) : (l.map (· * c)).sum = l.sum * c := by
  induction l with
  | nil => simp
  | cons x xs ih => simp [ih]; grind

/-- The adjusted run ends exactly `textLength` after its start (correct start and end
    positions), for both `lengthAdjust` values. -/
theorem adjusted_run_length (adj : LengthAdjust) (len a : Rat) (as : List Rat)
    (hnat : (a :: as).sum ≠ 0) :
    (adjustedSteps adj len a as).sum = len := by
  unfold adjustedSteps
  split
  · rename_i h
    have hlen : (as.length : Rat) ≠ 0 := by
      have : as.length ≠ 0 := by
        intro h0; exact h.2 (List.length_eq_zero_iff.mp h0)
      exact_mod_cast this
    have hsplit := List.dropLast_concat_getLast (l := a :: as) (by simp)
    have hdl : (a :: as).dropLast.length = as.length := by simp
    have hs : (a :: as).sum = (a :: as).dropLast.sum + (a :: as).getLast (by simp) := by
      conv => lhs; rw [← hsplit]
      simp only [List.sum_append, List.sum_cons, List.sum_nil]
      grind
    simp only [List.sum_append, sum_map_add_const, hdl, List.sum_cons, List.sum_nil]
    have hs2 : a + as.sum = (a :: as).dropLast.sum + (a :: as).getLast (by simp) := by
      simpa using hs
    grind
  · simp only [sum_map_mul_const]
    grind

/-- `spacing` changes only the gaps: every glyph but the last gets the same extra advance and
    glyphs are not scaled. -/
theorem spacing_adds_equal_gaps (len a : Rat) (as : List Rat) (h : as ≠ []) :
    adjustedSteps .spacing len a as =
      (a :: as).dropLast.map (· + (len - (a :: as).sum) / as.length) ++
        [(a :: as).getLast (by simp)] := by
  simp [adjustedSteps, h]

/-! ## Inline progression (`ApplyInlineAdvance`) -/

inductive WritingMode | lrTb | rlTb | tbRl
  deriving DecidableEq, Repr

def isVertical : WritingMode → Bool
  | .tbRl => true
  | _ => false

/-- `ApplyInlineAdvance` (`dir` = `GetInlineAdvanceDirection`, `±1`). -/
def applyInlineAdvance (wm : WritingMode) (dir : Rat) (p : Rat × Rat) (adv : Rat) : Rat × Rat :=
  if isVertical wm then (p.1, p.2 + adv * dir) else (p.1 + adv, p.2)

/-- `writing-mode: tb` advances top-to-bottom; `lr`/`rl` advance along x (the right-to-left
    order of `rl` comes from its RTL direction, `SvgTextBidiResolver.ResolveDirection`). -/
theorem tb_progresses_vertically (x y adv : Rat) :
    applyInlineAdvance .tbRl 1 (x, y) adv = (x, y + adv) := by
  simp [applyInlineAdvance, isVertical]

theorem horizontal_progresses_along_x (wm : WritingMode) (h : wm ≠ .tbRl) (d x y adv : Rat) :
    applyInlineAdvance wm d (x, y) adv = (x + adv, y) := by
  cases wm <;> simp_all [applyInlineAdvance, isVertical]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``pen_advances_by_step, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs", "L134-L176", ["text.TextLayoutIntroduction#1"],
      "The current text position advances by each glyph's advance."⟩,
    ⟨``pen_end_sum, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs", "L134-L176", ["text.TextLayoutIntroduction#1"],
      "The final pen position is the start plus all advances."⟩,
    ⟨``adjusted_run_length, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs", "L91-L121",
      ["text.TextElement#2", "text.TextElement#3", "attribute.textLength"],
      "textLength adjustment makes the run end exactly textLength after its start."⟩,
    ⟨``spacing_adds_equal_gaps, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs", "L107-L112",
      ["text.TextElement#2", "attribute.lengthAdjust"],
      "lengthAdjust=spacing adds the same extra advance to every gap."⟩,
    ⟨``tb_progresses_vertically, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L550-L560",
      ["text.SettingInlineProgressionDirection#1", "property.writing-mode"],
      "writing-mode tb advances the current text position vertically."⟩,
    ⟨``horizontal_progresses_along_x, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L550-L560",
      ["text.SettingInlineProgressionDirection#1"],
      "writing-mode lr/rl advance the current text position along x."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextLength
