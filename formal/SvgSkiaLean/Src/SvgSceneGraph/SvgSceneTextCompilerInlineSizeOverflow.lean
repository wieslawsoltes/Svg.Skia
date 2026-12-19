import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part17.cs / Part19.cs / Part26.cs — inline-size line placement

  Line drawing/measuring of the `inline-size` layouts: `TryDrawInlineSizeTextOverflowRuns`
  (Save/Clip/Restore per clipped line), `TryMeasureInlineSizeTextOverflowRuns` (clipped run
  bounds via `TryIntersectRect`), the right-to-left visual run cursor
  (`GetInlineSizeVisualRunCursorX`, `TakeInlineSizeVisualRunX`, `SumInlineSizeTextRunAdvances`),
  the run cursor of `TryDraw/TryMeasureInlineSizeTextPathFlowLayout`, the commit-on-success
  cursor of `TryDraw/TryMeasureInlineSizeTextPathFragment`, the guards of
  `TryResolveInlineSizeTextPathFlowOffsets` and `TryDraw/TryMeasureInlineSizeTextPathFlowRun`,
  `GetAnchorCoordinateFromAlignedStart` (inverse of `GetAlignedStartCoordinate`),
  `GetInlineSizeFlow`, `GetInlineSizeBlockProgression`, `GetInlineSizeTextAreaExtent` and
  `HasNestedTextPathContent`. Glyph drawing and path layout are opaque.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineSizeOverflow

structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat
  deriving DecidableEq, Repr

def Rect.isEmpty (x : Rect) : Bool := decide (x.r ≤ x.l) || decide (x.b ≤ x.t)

/-- `TryIntersectRect`. -/
def intersect (a c : Rect) : Option Rect :=
  if a.isEmpty || c.isEmpty then none
  else
    let x1 := max a.l c.l
    let y1 := max a.t c.t
    let x2 := min a.r c.r
    let y2 := min a.b c.b
    if x2 ≤ x1 ∨ y2 ≤ y1 then none else some ⟨x1, y1, x2, y2⟩

/-- A clipped run's bounds are non-empty and lie inside the clip rectangle and the run box. -/
theorem intersect_inside (a c i : Rect) (h : intersect a c = some i) :
    i.isEmpty = false ∧ c.l ≤ i.l ∧ c.t ≤ i.t ∧ i.r ≤ c.r ∧ i.b ≤ c.b ∧
      a.l ≤ i.l ∧ a.t ≤ i.t ∧ i.r ≤ a.r ∧ i.b ≤ a.b := by
  unfold intersect at h
  split at h
  · simp at h
  · dsimp only at h
    split at h
    · simp at h
    · simp only [Option.some.injEq] at h; subst h
      rename_i h2; simp only [Rect.isEmpty, Bool.or_eq_false_iff, decide_eq_false_iff_not]; grind

/-- `TryMeasureInlineSizeTextOverflowRuns`: a clipped run contributes nothing outside the clip. -/
theorem clipped_run_inside_clip (a c i : Rect) (h : intersect a c = some i) :
    c.l ≤ i.l ∧ i.r ≤ c.r ∧ c.t ≤ i.t ∧ i.b ≤ c.b := by
  have := intersect_inside a c i h
  exact ⟨this.2.1, this.2.2.2.1, this.2.2.1, this.2.2.2.2.1⟩

inductive Cmd | save | clip | draw | restore
  deriving DecidableEq, Repr

/-- The canvas commands `TryDrawInlineSizeTextOverflowRuns` emits for one line of `n` runs. -/
def lineCmds (clip : Bool) (n : Nat) : List Cmd :=
  if clip then [.save, .clip] ++ List.replicate n .draw ++ [.restore] else List.replicate n .draw

def drawCmds : List (Bool × Nat) → List Cmd
  | [] => []
  | l :: ls => lineCmds l.1 l.2 ++ drawCmds ls

theorem line_cmds_counts (c : Bool) (n : Nat) :
    (lineCmds c n).count .save = (lineCmds c n).count .restore ∧ (lineCmds c n).count .draw = n := by
  cases c <;> simp [lineCmds, List.count_replicate]

/-- Every clip is undone: as many restores as saves, and one draw per run. -/
theorem draw_cmds_balanced (ls : List (Bool × Nat)) :
    (drawCmds ls).count .save = (drawCmds ls).count .restore ∧
    (drawCmds ls).count .draw = (ls.map Prod.snd).sum := by
  induction ls with
  | nil => simp [drawCmds]
  | cons l ls ih =>
    obtain ⟨c, n⟩ := l
    have hl := line_cmds_counts c n
    simp only [drawCmds, List.count_append, List.map_cons, List.sum_cons]
    omega

/-- `TakeInlineSizeVisualRunX` over a line: run x positions and the final cursor. -/
def placeRuns (rtl : Bool) : Rat → List Rat → List Rat × Rat
  | c, [] => ([], c)
  | c, a :: as =>
    if rtl then let p := placeRuns rtl (c - a) as; ((c - a) :: p.1, p.2)
    else let p := placeRuns rtl (c + a) as; (c :: p.1, p.2)

/-- `GetInlineSizeVisualRunCursorX`. -/
def cursorStart (rtl : Bool) (startX : Rat) (advances : List Rat) : Rat :=
  if rtl then startX + advances.sum else startX

theorem place_runs_final (rtl : Bool) (c : Rat) (as : List Rat) :
    (placeRuns rtl c as).2 = if rtl then c - as.sum else c + as.sum := by
  induction as generalizing c with
  | nil => cases rtl <;> simp [placeRuns] <;> grind
  | cons a as ih => cases rtl <;> simp only [placeRuns, ih, List.sum_cons] <;> simp <;> grind

/-- Right-to-left placement starts at the line end and ends exactly at the line start, so both
    directions fill the same span `[startX, startX + Σ advances]`. -/
theorem visual_runs_span (rtl : Bool) (startX : Rat) (as : List Rat) :
    (placeRuns rtl (cursorStart rtl startX as) as).2 = if rtl then startX else startX + as.sum := by
  rw [place_runs_final]; cases rtl <;> simp [cursorStart]; grind

theorem visual_runs_vector : placeRuns true (cursorStart true 0 [3, 5]) [3, 5] = ([5, 0], 0) := by decide +kernel

/-- The flow-layout run cursors: drawing resets to `runStart + Advance` after each text run,
    measuring adds `Advance`; both place run `i` at `StartX + Σ_{j<i} Advance_j`. -/
def drawXs : Rat → List Rat → List Rat
  | _, [] => []
  | x, a :: as => let runStart := x; x :: drawXs (runStart + a) as

def measureXs : Rat → List Rat → List Rat
  | _, [] => []
  | x, a :: as => x :: measureXs (x + a) as

theorem draw_measure_same_positions (x : Rat) (as : List Rat) : drawXs x as = measureXs x as := by
  induction as generalizing x with
  | nil => rfl
  | cons a as ih => simp [drawXs, measureXs, ih]

/-- `TryDraw/TryMeasureInlineSizeTextPathFragment`: the flow layout first, then a single
    fragment; the cursor is only committed on success. -/
def fragmentCursor (flow : Option (Rat × Rat)) (fragment : Option (Rat × Rat)) (rendered : Bool) :
    Option (Rat × Rat) :=
  match flow with
  | some f => some f
  | none => match fragment with
    | none => none
    | some fin => if rendered then some fin else none

theorem fragment_cursor_commit (fl fr : Option (Rat × Rat)) (r : Bool) (c : Rat × Rat)
    (h : fragmentCursor fl fr r = some c) : fl = some c ∨ (fl = none ∧ fr = some c ∧ r = true) := by
  unfold fragmentCursor at h
  split at h
  · simp_all
  · split at h
    · simp at h
    · split at h
      · simp_all
      · simp at h

inductive Align | left | center | right
  deriving DecidableEq, Repr

/-- `GetAnchorCoordinateFromAlignedStart`. -/
def anchorFromStart (s total : Rat) : Align → Rat
  | .center => s + total * (1/2)
  | .right => s + total
  | .left => s

/-- `GetAlignedStartCoordinate` (Part15). -/
def alignedStart (anchor total : Rat) : Align → Rat
  | .center => anchor - total * (1/2)
  | .right => anchor - total
  | .left => anchor

/-- Round trip: aligning the reconstructed anchor gives back the aligned start. -/
theorem anchor_round_trip (s t : Rat) (al : Align) : alignedStart (anchorFromStart s t al) t al = s := by
  cases al <;> simp [anchorFromStart, alignedStart] <;> grind

/-- `TryResolveInlineSizeTextPathFlowOffsets` guard. -/
def flowOffsetsOk (hasTextPath hasSamples : Bool) (advance : Rat) : Bool :=
  hasTextPath && hasSamples && decide (0 < advance)

theorem flow_offsets_need_advance (p s : Bool) (a : Rat) (h : flowOffsetsOk p s a = true) :
    p = true ∧ s = true ∧ 0 < a := by
  simp [flowOffsetsOk] at h; exact ⟨h.1.1, h.1.2, h.2⟩

inductive Branch | stretch | align
  deriving DecidableEq, Repr

/-- `TryDraw/TryMeasureInlineSizeTextPathFlowRun`: the layout branch follows `method`. -/
def flowRunBranch (offsetsOk hasRuns stretch stretchOk alignOk : Bool) : Option Branch :=
  if !offsetsOk || !hasRuns then none
  else if stretch then (if stretchOk then some .stretch else none)
  else if alignOk then some .align else none

theorem flow_run_branch_method (o r s so ao : Bool) (b : Branch) (h : flowRunBranch o r s so ao = some b) :
    o = true ∧ (b = .stretch ↔ s = true) := by
  unfold flowRunBranch at h
  cases o <;> cases r <;> cases s <;> cases so <;> cases ao <;> simp_all <;> subst h <;> decide

inductive Flow | hLtr | hRtl | vRlColumns | vLrColumns
  deriving DecidableEq, Repr

/-- `GetInlineSizeFlow`. -/
def inlineFlow (vertical verticalLr rtl : Bool) : Flow :=
  if vertical then (if verticalLr then .vLrColumns else .vRlColumns)
  else if rtl then .hRtl else .hLtr

/-- `GetInlineSizeBlockProgression`. -/
def blockProgression (f : Flow) : Int := if f = .vRlColumns then -1 else 1

/-- Lines advance backwards only for right-to-left vertical columns (`writing-mode: tb-rl`). -/
theorem block_progression_negative (v lr rtl : Bool) :
    blockProgression (inlineFlow v lr rtl) = -1 ↔ v = true ∧ lr = false := by
  cases v <;> cases lr <;> cases rtl <;> decide

/-- `GetInlineSizeTextAreaExtent`. -/
def areaExtent (vertical : Bool) (r : Rect) : Rat := if vertical then r.b - r.t else r.r - r.l

theorem area_extent_axis (r : Rect) : areaExtent false r = r.r - r.l ∧ areaExtent true r = r.b - r.t := by
  simp [areaExtent]

/-- One level of `HasNestedTextPathContent`: `textBase n` carries the recursive answer for the
    child text element. -/
inductive Child | textPath | textBase (nested : Bool) | other
  deriving DecidableEq, Repr

def hasNested (cs : List Child) : Bool :=
  cs.any fun | .textPath => true | .textBase n => n | .other => false

theorem has_nested_iff (cs : List Child) :
    hasNested cs = true ↔ Child.textPath ∈ cs ∨ Child.textBase true ∈ cs := by
  simp only [hasNested, List.any_eq_true]
  constructor
  · rintro ⟨c, hc, h⟩; cases c with
    | textPath => exact Or.inl hc
    | textBase n => cases n <;> simp_all
    | other => simp at h
  · rintro (h | h)
    · exact ⟨_, h, rfl⟩
    · exact ⟨_, h, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f17 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part17.cs"
  let f19 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part19.cs"
  [ ⟨``draw_cmds_balanced, .impl, s, f17, "L21-L100", [], "Overflow line drawing balances Save/Restore and draws each run once."⟩,
    ⟨``clipped_run_inside_clip, .impl, s, f17, "L102-L164", [], "Measured overflow bounds of clipped lines stay inside the clip rectangle."⟩,
    ⟨``fragment_cursor_commit, .impl, s, f17, "L166-L208", ["text.TextPathElement"], "TryDrawInlineSizeTextPathFragment commits the cursor only on success."⟩,
    ⟨``draw_measure_same_positions, .impl, s, f17, "L240-L309", [], "Text-path flow layout draws runs at the prefix-sum positions."⟩,
    ⟨``visual_runs_span, .impl, s, f17, "L311-L354", [], "Visual runs fill the same span in both directions."⟩,
    ⟨``flow_run_branch_method, .impl, s, f17, "L356-L394", ["attribute.method"], "Flow text-path runs follow method=stretch/align."⟩,
    ⟨``flow_offsets_need_advance, .impl, s, f17, "L444-L469", [], "Flow offsets need a text path, samples and a positive advance."⟩,
    ⟨``anchor_round_trip, .impl, s, f19, "L193-L201", ["property.text-anchor"], "GetAnchorCoordinateFromAlignedStart inverts GetAlignedStartCoordinate."⟩,
    ⟨``has_nested_iff, .impl, s, f19, "L161-L175", ["element.textPath"], "HasNestedTextPathContent finds a direct or nested textPath."⟩,
    ⟨``area_extent_axis, .impl, s, f19, "L298-L301", [], "GetInlineSizeTextAreaExtent uses the inline axis."⟩,
    ⟨``block_progression_negative, .impl, s, f19, "L303-L315", ["property.writing-mode"], "Only vertical right-to-left columns progress backwards."⟩,
    ⟨``place_runs_final, .impl, s, f19, "L451-L462", ["property.direction"], "TakeInlineSizeVisualRunX moves the cursor by the run advances."⟩,
    ⟨``visual_runs_vector, .impl, s, f19, "L444-L449", ["property.direction"], "GetInlineSizeVisualRunCursorX starts right-to-left lines at the line end."⟩,
    ⟨``intersect_inside, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part26.cs", "L236-L255", [], "TryIntersectRect yields a non-empty rect inside both inputs."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineSizeOverflow
