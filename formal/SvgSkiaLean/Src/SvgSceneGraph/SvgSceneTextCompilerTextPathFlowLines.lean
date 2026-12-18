import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part18.cs — inline-size text-path flow segments and lines

  `TryCollectInlineSizeTextPathFlowSegments`' local `AppendTextPiece`/`FlushSegment` group
  consecutive pieces of the same white-space kind into segments;
  `CreateSingleLineInlineSizeTextPathFlowLines` takes segments up to the first forced break,
  skipping leading white space unless a run preserves line-edge white space;
  `CreateInlineSizeTextPathLineAdvanceRuns` substitutes `"M"` for empty texts;
  `AllowsInlineSizeTextPathFlowWrapping`, `PreservesLineEdgeWhitespace`, the fragment converters
  `ToSharedFragments`/`ToInlineFragments` of `CreateWrappedInlineSizeTextPathFlowLines`, and the
  guards of `TryCreateInlineSizeTextPathFlowRun`. Advances are opaque inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathFlowLines

/-- Segment building over pieces `(isWhitespace, advance)`; `cur` is the open segment. -/
def segs : Option (Bool × Rat) → List (Bool × Rat) → List (Bool × Rat)
  | cur, [] => cur.toList
  | none, p :: ps => segs (some p) ps
  | some c, p :: ps => if c.1 ≠ p.1 then c :: segs (some p) ps else segs (some (c.1, c.2 + p.2)) ps

/-- Flushing loses no advance: the segments carry the whole advance of the pieces. -/
theorem segs_advance (ps : List (Bool × Rat)) : ∀ cur : Option (Bool × Rat),
    ((segs cur ps).map Prod.snd).sum = (cur.map Prod.snd).getD 0 + (ps.map Prod.snd).sum := by
  induction ps with
  | nil => intro cur; cases cur <;> simp [segs] <;> grind
  | cons p ps ih =>
    intro cur
    cases cur with
    | none => simp only [segs, ih]; simp <;> grind
    | some c =>
      simp only [segs]
      split
      · simp only [List.map_cons, List.sum_cons, ih]; simp <;> grind
      · simp only [ih]; simp <;> grind

/-- Adjacent elements differ in their white-space flag. -/
def alternates : List (Bool × Rat) → Prop
  | a :: b :: rest => a.1 ≠ b.1 ∧ alternates (b :: rest)
  | _ => True

/-- Adjacent segments always differ in white-space kind (a segment is a maximal run). -/
theorem segs_alternate (ps : List (Bool × Rat)) : ∀ c : Bool × Rat,
    ∃ a rest, segs (some c) ps = (c.1, a) :: rest ∧ alternates (segs (some c) ps) := by
  induction ps with
  | nil => intro c; exact ⟨c.2, [], by simp [segs], by simp [segs, alternates]⟩
  | cons p ps ih =>
    intro c
    simp only [segs]
    split
    · rename_i hne
      obtain ⟨a, rest, he, hc⟩ := ih p
      refine ⟨c.2, segs (some p) ps, rfl, ?_⟩
      rw [he] at hc ⊢
      exact ⟨hne, hc⟩
    · rename_i heq
      obtain ⟨a, rest, he, hc⟩ := ih (c.1, c.2 + p.2)
      exact ⟨a, rest, he, hc⟩

/-- A flow segment. -/
structure Seg where
  runs : List Nat
  advance : Rat
  ws : Bool
  forced : Bool
  deriving DecidableEq, Repr

/-- `CreateSingleLineInlineSizeTextPathFlowLines` loop: `(runIndexes, advance)`. -/
def singleLine (preserve : Bool) : List Nat × Rat → List Seg → List Nat × Rat
  | acc, [] => acc
  | acc, s :: ss =>
    if s.forced then acc
    else if s.ws && acc.1.isEmpty && !preserve then singleLine preserve acc ss
    else singleLine preserve (acc.1 ++ s.runs, acc.2 + s.advance) ss

/-- Content after a forced line break never reaches the single line. -/
theorem single_line_stops_at_break (p : Bool) (acc : List Nat × Rat) (pre post : List Seg) (b : Seg)
    (hb : b.forced = true) : singleLine p acc (pre ++ b :: post) = singleLine p acc (pre ++ [b]) := by
  induction pre generalizing acc with
  | nil => simp [singleLine, hb]
  | cons s ss ih =>
    simp only [List.cons_append, singleLine]
    split
    · rfl
    · split <;> exact ih _

/-- Without preservation, leading white space is dropped; the line advance is the sum of the
    taken segments. -/
theorem single_line_vector :
    singleLine false ([], 0) [⟨[0], 4, true, false⟩, ⟨[1], 10, false, false⟩, ⟨[2], 3, true, false⟩,
      ⟨[], 0, true, true⟩, ⟨[3], 7, false, false⟩] = ([1, 2], 13) ∧
    singleLine true ([], 0) [⟨[0], 4, true, false⟩, ⟨[1], 10, false, false⟩] = ([0, 1], 14) := by
  decide +kernel

/-- The line is only emitted with runs and a positive inline size. -/
def singleLines (preserve : Bool) (segsIn : List Seg) (inlineSize : Rat) : List (List Nat × Rat) :=
  let r := singleLine preserve ([], 0) segsIn
  if !r.1.isEmpty && decide (0 < inlineSize) then [r] else []

theorem single_lines_need_area (p : Bool) (ss : List Seg) (a : Rat) (h : a ≤ 0) : singleLines p ss a = [] := by
  have : ¬ (0 < a) := by grind
  simp [singleLines, this]

/-- `CreateInlineSizeTextPathLineAdvanceRuns`. -/
def lineAdvanceRuns (runs : List (String × Rat)) : List (String × Rat) :=
  runs.map fun r => (if r.1.isEmpty then "M" else r.1, r.2)

theorem line_advance_runs_spec (runs : List (String × Rat)) :
    (lineAdvanceRuns runs).length = runs.length ∧ (lineAdvanceRuns runs).map Prod.snd = runs.map Prod.snd ∧
      ∀ r ∈ lineAdvanceRuns runs, r.1 ≠ "" := by
  refine ⟨by simp [lineAdvanceRuns], by simp [lineAdvanceRuns, Function.comp_def], ?_⟩
  intro r hr
  simp only [lineAdvanceRuns, List.mem_map] at hr
  obtain ⟨x, _, rfl⟩ := hr
  split <;> simp_all [String.isEmpty_iff] <;> decide

/-- `AllowsInlineSizeTextPathFlowWrapping`. -/
def allowsWrap (root : Bool) (runs : List Bool) : Bool := root && runs.all id

theorem allows_wrap_iff (r : Bool) (rs : List Bool) : allowsWrap r rs = true ↔ r = true ∧ ∀ x ∈ rs, x = true := by
  simp [allowsWrap]

/-- `PreservesLineEdgeWhitespace` over the runs. -/
def preservesEdge (runs : List Bool) : Bool := runs.any id

theorem preserves_edge_iff (rs : List Bool) : preservesEdge rs = true ↔ true ∈ rs := by
  simp [preservesEdge]

/-- `ToSharedFragments` / `ToInlineFragments`: `null`/empty become empty, others copy pairs. -/
def toShared (fs : Option (List (Rat × Rat))) : List (Rat × Rat) :=
  match fs with | some l => if l.length > 0 then l.map id else [] | none => []

theorem fragments_round_trip (l : List (Rat × Rat)) : toShared (some (toShared (some l))) = l := by
  cases l with
  | nil => rfl
  | cons a l => simp [toShared]

/-- `ToInlineFragments`: a missing or empty fragment array converts to no fragments. -/
theorem fragments_null_empty : toShared none = [] ∧ toShared (some []) = [] := ⟨rfl, rfl⟩

/-- `TryCreateInlineSizeTextPathFlowRun` guards. -/
def flowRunOk (vertical rtl inlineSize nested recursive geometry runsOk : Bool) (runCount : Nat) (advance : Option Rat) : Bool :=
  !(vertical || rtl || inlineSize || nested || recursive || !geometry || !runsOk || runCount == 0) &&
    match advance with | some a => decide (0 < a) | none => false

theorem flow_run_requires (v r i n c g o : Bool) (k : Nat) (a : Option Rat)
    (h : flowRunOk v r i n c g o k a = true) :
    v = false ∧ r = false ∧ n = false ∧ c = false ∧ 0 < k ∧ ∃ x, a = some x ∧ 0 < x := by
  unfold flowRunOk at h
  cases a with
  | none => simp at h
  | some x =>
    simp at h
    obtain ⟨⟨⟨⟨⟨⟨⟨⟨hv, hr⟩, -⟩, hn⟩, hc⟩, -⟩, -⟩, hk⟩, hx⟩ := h
    exact ⟨hv, hr, hn, hc, Nat.pos_of_ne_zero hk, x, rfl, hx⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part18.cs"
  [ ⟨``fragments_round_trip, .impl, s, f, "L79-L93", [], "ToSharedFragments copies the line-area fragments."⟩,
    ⟨``line_advance_runs_spec, .impl, s, f, "L141-L150", [], "Line-advance runs keep the advances and never have empty text."⟩,
    ⟨``single_line_stops_at_break, .impl, s, f, "L112-L139", ["text.WhiteSpace"], "The single text-path flow line stops at the first forced break."⟩,
    ⟨``single_line_vector, .impl, s, f, "L112-L139", ["text.WhiteSpace"], "Leading white space is dropped unless preserved; advances add up."⟩,
    ⟨``allows_wrap_iff, .impl, s, f, "L152-L168", [], "Text-path flow wraps only if the root and every run allow wrapping."⟩,
    ⟨``preserves_edge_iff, .impl, s, f, "L170-L181", ["text.WhiteSpace"], "Line-edge white space is kept if any run preserves it."⟩,
    ⟨``segs_alternate, .impl, s, f, "L416-L427", [], "Flushed flow segments alternate between white space and text."⟩,
    ⟨``segs_advance, .impl, s, f, "L435-L453", [], "AppendTextPiece/FlushSegment preserve the total advance."⟩,
    ⟨``flow_run_requires, .impl, s, f, "L552-L589", ["element.textPath"], "Text-path flow runs are horizontal LTR, non-nested and advance."⟩,
    ⟨``fragments_null_empty, .impl, s, f, "L95-L109", [], "ToInlineFragments maps missing fragments to none."⟩,
    ⟨``single_lines_need_area, .impl, s, f, "L112-L139", [], "No single line is emitted without a positive inline size."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathFlowLines
