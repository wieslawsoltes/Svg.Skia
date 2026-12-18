import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part28.cs / Part40.cs — text-path offsets and run helpers

  SVG 1.1 §10.13 (`textPath`): `startOffset` positions the start of the text on the path and
  `text-anchor` aligns the text relative to it. Modelled: `ResolveTextPathHorizontalOffset`
  (shortcut for start-anchored text on the left side), `ApplyTextPathSideOffset`
  (`side="right"` mirrors the text interval on the path), `GetTextAnchorAlign` for vertical text,
  `GetTextRunTrailingSpacingAdvance`, `GetPreparedSequentialRunBoundaryAdvance`,
  `GetTextPathRunOffset` / `GetTextPathRunAbsolutePosition`, `HasExplicitStartOffset`,
  `ResolveTextPathLengthSource` / `ResolveTextPathFilterSource`, `HasRecursiveTextPathReference`,
  `GetTextPathInitialGlyphOffset`, `MeasureTextPathRunsAdvance`, `GetPositionedTextPathRunBounds`,
  `ShouldUseBrowserCompatibleRunTypeface`, `TryCreateBrowserCompatibleFullRunPaint`,
  `GetTextAdvanceBox` and `ExpandTextBoundsWithAdvanceBox`. Advances and metrics are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathOffsets

inductive Align | left | center | right
  deriving DecidableEq, Repr

/-- `GetAlignedStartCoordinate`. -/
def alignedStart (anchor total : Rat) : Align → Rat
  | .center => anchor - total * (1/2)
  | .right => anchor - total
  | .left => anchor

/-- `ApplyTextPathSideOffset`. -/
def sideOffset (rightSide : Bool) (h pathLength total : Rat) : Rat :=
  if !rightSide || pathLength ≤ 0 then h else pathLength - h - total

/-- On the right side the text interval `[h, h+total]` is mirrored to `[L−h−total, L−h]`;
    mirroring twice is the identity. -/
theorem side_offset_mirror (h L t : Rat) (hL : 0 < L) :
    sideOffset true h L t + t = L - h ∧ sideOffset true (sideOffset true h L t) L t = h := by
  have : ¬ L ≤ 0 := by grind
  simp only [sideOffset, Bool.not_true, Bool.false_or, decide_eq_true_eq, this, ite_false]
  constructor <;> grind

/-- `ResolveTextPathHorizontalOffset`. -/
def horizontalOffset (align : Align) (rightSide : Bool) (start L total : Rat) : Rat :=
  if align = .left ∧ (!rightSide || L ≤ 0) then start
  else sideOffset rightSide (alignedStart start total align) L total

/-- The shortcut that skips measuring the runs is sound: it equals the general formula. -/
theorem horizontal_offset_shortcut (rs : Bool) (s L t : Rat) :
    horizontalOffset .left rs s L t = sideOffset rs (alignedStart s t .left) L t := by
  unfold horizontalOffset sideOffset alignedStart
  by_cases h : (!rs || L ≤ 0) = true <;> simp_all

/-- `GetTextAnchorAlign` for vertical writing modes. -/
def verticalAlign (anchor : Nat) (rtl : Bool) : Align :=
  if anchor = 1 then .center else if anchor = 2 then (if rtl then .left else .right) else (if rtl then .right else .left)

/-- `start` and `end` are opposite, and `rtl` swaps them. -/
theorem vertical_align_opposite (rtl : Bool) :
    verticalAlign 0 rtl ≠ verticalAlign 2 rtl ∧ verticalAlign 0 rtl = verticalAlign 2 (!rtl) := by
  cases rtl <;> decide

/-- `GetTextRunTrailingSpacingAdvance` (ASCII path; `trailingWs` = last char is white space). -/
def trailingSpacing (empty hasLetter hasWord trailingWs : Bool) (letter word : Rat) : Rat :=
  if empty then 0
  else if !hasLetter && !hasWord then 0
  else (if hasLetter then letter else 0) + (if hasWord && trailingWs then word else 0)

theorem trailing_spacing_cases (l w : Rat) (e tw : Bool) :
    trailingSpacing e false false tw l w = 0 ∧ trailingSpacing false true false tw l w = l ∧
    trailingSpacing false false true true l w = w := by
  cases e <;> simp [trailingSpacing] <;> grind

/-- `GetPreparedSequentialRunBoundaryAdvance`. -/
def boundaryAdvance (count : Nat) (i : Int) (trailing : Rat) : Rat :=
  if i < 0 ∨ (count : Int) - 1 ≤ i then 0 else trailing

theorem boundary_advance_inner (n : Nat) (i : Nat) (t : Rat) (h : i + 1 < n) : boundaryAdvance n i t = t := by
  simp [boundaryAdvance]; omega

/-- `GetTextPathRunOffset` / `GetTextPathRunAbsolutePosition`: the first value. -/
def firstOffset (vs : List Rat) : Rat := vs.head?.getD 0
def firstPosition (vs : List Rat) : Option Rat := vs.head?

theorem first_offset_vectors (v : Rat) (vs : List Rat) :
    firstOffset [] = 0 ∧ firstOffset (v :: vs) = v ∧ firstPosition [] = none ∧ firstPosition (v :: vs) = some v := by
  simp [firstOffset, firstPosition]

theorem first_offset_vectors_abs (v : Rat) : firstPosition [v, v + 1] = some v ∧ firstPosition [] = none := by
  simp [firstPosition]

/-- `HasExplicitStartOffset`: neither `None` nor `Empty`. -/
inductive Unit | none | empty | value (v : Rat)
  deriving DecidableEq, Repr

def explicitStart (u : Unit) : Bool := u != .none && u != .empty

theorem explicit_start_iff (u : Unit) : explicitStart u = true ↔ ∃ v, u = .value v := by
  cases u <;> simp [explicitStart]

/-- `ResolveTextPathLengthSource` / `ResolveTextPathFilterSource`: the run's style source when it
    carries its own `textLength` / a non-`none` filter, else the `textPath`. -/
def pickSource {E : Type} (own : Bool) (style textPath : E) : E := if own then style else textPath

theorem length_source_fallback {E : Type} (s p : E) : pickSource false s p = p ∧ pickSource true s p = s := ⟨rfl, rfl⟩

theorem filter_source_none {E : Type} (s p : E) (hasFilter isNone : Bool) (h : isNone = true) :
    pickSource (hasFilter && !isNone) s p = p := by simp [pickSource, h]

/-- `HasRecursiveTextPathReference`: inline `path` data is never a recursive reference. -/
def recursiveRef (inlineGeometry recursive : Bool) : Bool := !inlineGeometry && recursive

theorem recursive_ref_inline (r : Bool) : recursiveRef true r = false := rfl

/-- `GetTextPathInitialGlyphOffset`: half of the first positive code point advance. -/
def initialGlyphOffset (advances : List Rat) : Rat :=
  match advances.find? (0 < ·) with | some a => a * (1/2) | none => 0

theorem initial_glyph_offset_nonneg (as : List Rat) : 0 ≤ initialGlyphOffset as := by
  unfold initialGlyphOffset; split
  · rename_i a h; have := List.find?_some h; simp at this; grind
  · exact Rat.le_refl

/-- `MeasureTextPathRunsAdvance`. -/
def runsAdvance (as : List Rat) : Rat := as.foldl (· + ·) 0

theorem runs_advance_append (a b : List Rat) : runsAdvance (a ++ b) = runsAdvance a + runsAdvance b := by
  simp only [runsAdvance, List.foldl_append]
  generalize a.foldl (· + ·) 0 = x
  induction b generalizing x with
  | nil => simp <;> grind
  | cons y ys ih => simp only [List.foldl_cons]; rw [ih, ih (0 + y)]; grind

/-- `GetPositionedTextPathRunBounds`: precomputed fast bounds when present and non-empty. -/
def runBounds {R : Type} (fast : Option R) (isEmpty : R → Bool) (measured : R) : R :=
  match fast with | some b => if isEmpty b then measured else b | none => measured

theorem run_bounds_fast {R : Type} (b m : R) (e : R → Bool) (h : e b = false) : runBounds (some b) e m = b := by
  simp [runBounds, h]

/-- `ShouldUseBrowserCompatibleRunTypeface`. -/
def browserRun (empty rtl bidi special : Bool) : Bool := !empty && (rtl || bidi || special)

/-- `TryCreateBrowserCompatibleFullRunPaint`: needs a resolver, the browser path and a typeface. -/
def browserPaint (empty resolver rtl bidi special typeface shapedNonEmpty : Bool) : Bool :=
  !(empty || !resolver || !browserRun empty rtl bidi special) && typeface && shapedNonEmpty

theorem browser_paint_implies_run (e r a b c t s : Bool) (h : browserPaint e r a b c t s = true) :
    browserRun e a b c = true := by
  cases e <;> cases r <;> cases a <;> cases b <;> cases c <;> simp_all [browserPaint, browserRun]

theorem browser_run_ltr_plain : browserRun false false false false = false ∧ browserRun true true true true = false := by
  decide

/-- `GetTextAdvanceBox` (horizontal): anchor to anchor+advance, ascent..descent. -/
def advanceBox (x y advance ascent descent : Rat) : Rat × Rat × Rat × Rat := (x, y + ascent, x + advance, y + descent)

theorem advance_box_width (x y a asc d : Rat) :
    (advanceBox x y a asc d).2.2.1 - (advanceBox x y a asc d).1 = a := by simp [advanceBox]; grind

/-- `ExpandTextBoundsWithAdvanceBox`: an empty bounds is replaced by the advance box. -/
def expand {R : Type} (isEmpty : R → Bool) (union : R → R → R) (b box : R) : R := if isEmpty b then box else union b box

theorem expand_empty {R : Type} (e : R → Bool) (u : R → R → R) (b box : R) (h : e b = true) : expand e u b box = box := by
  simp [expand, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part28.cs"
  let g := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part40.cs"
  let tp := ["text.TextPathElement", "attribute.startOffset"]
  [ ⟨``boundary_advance_inner, .impl, s, f, "L21-L32", ["property.letter-spacing"], "Inner prepared runs add their trailing spacing at the boundary."⟩,
    ⟨``trailing_spacing_cases, .impl, s, f, "L34-L87", ["property.letter-spacing", "property.word-spacing"], "Trailing run spacing: letter-spacing, plus word-spacing after white space."⟩,
    ⟨``first_offset_vectors, .impl, s, f, "L193-L198", ["attribute.dx"], "Text-path run offsets use the first dx/dy value."⟩,
    ⟨``first_offset_vectors_abs, .impl, s, f, "L200-L205", ["attribute.x"], "Text-path absolute positions use the first x/y value."⟩,
    ⟨``explicit_start_iff, .impl, s, f, "L207-L210", tp, "HasExplicitStartOffset: a startOffset value is set."⟩,
    ⟨``length_source_fallback, .impl, s, f, "L217-L222", ["attribute.textLength"], "The run's own textLength wins over the textPath's."⟩,
    ⟨``filter_source_none, .impl, s, f, "L224-L231", [], "filter: none on the run falls back to the textPath's filter."⟩,
    ⟨``recursive_ref_inline, .impl, s, f, "L233-L237", ["element.textPath"], "Inline path data is never a recursive textPath reference."⟩,
    ⟨``initial_glyph_offset_nonneg, .impl, s, f, "L239-L262", tp, "The initial glyph offset is half the first positive advance."⟩,
    ⟨``runs_advance_append, .impl, s, f, "L264-L274", tp, "MeasureTextPathRunsAdvance is additive over runs."⟩,
    ⟨``horizontal_offset_shortcut, .impl, s, f, "L276-L294", tp ++ ["property.text-anchor"], "The start-anchor shortcut equals the general text-path offset."⟩,
    ⟨``run_bounds_fast, .impl, s, f, "L373-L389", [], "Positioned text-path runs use non-empty fast bounds."⟩,
    ⟨``side_offset_mirror, .impl, s, g, "L70-L78", tp, "side=right mirrors the text interval along the path."⟩,
    ⟨``vertical_align_opposite, .impl, s, g, "L80-L96", ["property.text-anchor", "property.writing-mode"], "Vertical text-anchor start and end are opposite; rtl swaps them."⟩,
    ⟨``browser_paint_implies_run, .impl, s, g, "L98-L125", [], "The browser-compatible paint is only created for browser runs."⟩,
    ⟨``browser_run_ltr_plain, .impl, s, g, "L127-L137", ["property.direction"], "Plain LTR text and empty text do not use the browser run typeface."⟩,
    ⟨``expand_empty, .impl, s, g, "L488-L505", [], "Empty bounds are replaced by the advance box."⟩,
    ⟨``advance_box_width, .impl, s, g, "L507-L527", [], "The horizontal advance box spans the advance."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathOffsets
