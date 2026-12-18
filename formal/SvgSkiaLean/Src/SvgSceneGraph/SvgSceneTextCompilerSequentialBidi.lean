import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part27.cs — sequential runs: bidi spans and shaping guards

  `CreateBidiSpans` / `AddBidiSpanIfNeeded` (one span per run whose `unicode-bidi` is not
  `normal` and differs from the paragraph, at the run's character offset),
  `NeedsSequentialBidiOrdering`, `ToLogicalBidiRuns`, `MayNeedShapedSequentialRuns`,
  `CanUseShapedSequentialRuns`, `HasCompatibleShapingPaint` (text size within 0.001, same
  encoding and typeface signature), `GetSequentialRunIndex` (binary search over run end
  indices), `OffsetPoints`, the non-empty results of `TryCollectSequentialTextRuns` /
  `TryCollectTextPathRuns`, and `GetSequentialRunBoundaryAdvance`. The bidi resolver is opaque;
  modes and directions are inputs per run.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialBidi

inductive Mode | normal | embed | isolate | bidiOverride | isolateOverride | plaintext
  deriving DecidableEq, Repr

/-- A source run: text length, `unicode-bidi`, direction (`true` = rtl), is the paragraph. -/
structure SRun where
  len : Nat
  mode : Mode
  rtl : Bool
  isParagraph : Bool
  deriving DecidableEq, Repr

/-- `AddBidiSpanIfNeeded`. -/
def needsSpan (pMode : Mode) (pRtl : Bool) (r : SRun) : Bool :=
  !(r.len == 0 || r.mode == .normal || (r.isParagraph && r.mode == pMode && r.rtl == pRtl))

/-- A run of the paragraph itself with the paragraph's mode and direction, an empty run, or a
    `normal` run never gets a span. -/
theorem needs_span_paragraph (pm : Mode) (pr : Bool) (n : Nat) (m : Mode) (d : Bool) :
    needsSpan pm pr ⟨n, pm, pr, true⟩ = false ∧ needsSpan pm pr ⟨0, m, d, false⟩ = false ∧
      needsSpan pm pr ⟨n, .normal, d, false⟩ = false := by
  simp [needsSpan]

/-- `CreateBidiSpans`: `(start, length)` per run that needs a span. -/
def spans (pMode : Mode) (pRtl : Bool) : Nat → List SRun → List (Nat × Nat)
  | _, [] => []
  | off, r :: rs =>
    (if needsSpan pMode pRtl r then [(off, r.len)] else []) ++ spans pMode pRtl (off + r.len) rs

/-- Spans start at or after the offset and end within the text. -/
theorem spans_within (pm : Mode) (pr : Bool) (rs : List SRun) :
    ∀ off, ∀ sp ∈ spans pm pr off rs, off ≤ sp.1 ∧ sp.1 + sp.2 ≤ off + (rs.map SRun.len).sum := by
  induction rs with
  | nil => intro off sp h; simp [spans] at h
  | cons r rs ih =>
    intro off sp h
    simp only [spans, List.mem_append] at h
    rcases h with h | h
    · split at h
      · simp at h; subst h; simp
      · simp at h
    · have := ih _ sp h; simp; omega

/-- Spans are sorted and non-overlapping. -/
theorem spans_sorted (pm : Mode) (pr : Bool) (rs : List SRun) :
    ∀ off, List.Pairwise (fun a b => a.1 + a.2 ≤ b.1) (spans pm pr off rs) := by
  induction rs with
  | nil => intro off; simp [spans]
  | cons r rs ih =>
    intro off
    simp only [spans]
    rw [List.pairwise_append]
    refine ⟨by split <;> simp, ih _, ?_⟩
    intro a ha b hb
    split at ha
    · simp at ha; subst ha; exact (spans_within pm pr rs _ b hb).1
    · simp at ha

theorem normal_runs_no_spans (pm : Mode) (pr : Bool) (rs : List SRun) (h : ∀ r ∈ rs, r.mode = .normal) :
    ∀ off, spans pm pr off rs = [] := by
  induction rs with
  | nil => intro; rfl
  | cons r rs ih =>
    intro off
    have hr := h r (by simp)
    simp [spans, needsSpan, hr, ih (fun x hx => h x (by simp [hx]))]

/-- `NeedsSequentialBidiOrdering`. -/
def needsOrdering (pMode : Mode) (pRtl : Bool) (rs : List (Mode × Bool)) : Bool :=
  rs.any fun r => r.1 != .normal && (r.1 != pMode || r.2 != pRtl)

theorem needs_ordering_iff (pm : Mode) (pr : Bool) (rs : List (Mode × Bool)) :
    needsOrdering pm pr rs = true ↔ ∃ r ∈ rs, r.1 ≠ .normal ∧ (r.1 ≠ pm ∨ r.2 ≠ pr) := by
  simp [needsOrdering]

/-- `ToLogicalBidiRuns` copies `(start, length, direction)`. -/
def toLogical (vs : List (Nat × Nat × Bool)) : List (Nat × Nat × Bool) := vs.map id

theorem to_logical_same (vs : List (Nat × Nat × Bool)) : toLogical vs = vs := by simp [toLogical]

theorem to_logical_same_len (vs : List (Nat × Nat × Bool)) : (toLogical vs).length = vs.length := by
  simp [toLogical]

/-- `MayNeedShapedSequentialRuns`. -/
def mayNeedShaped (rootAttrs : Bool) (runs : List (Bool × Bool × Bool)) : Bool :=
  rootAttrs || runs.any fun (isRoot, attrs, cursive) => (!isRoot && attrs) || cursive

theorem may_need_shaped_cursive (b : Bool) (pre post : List (Bool × Bool × Bool)) (x y : Bool) :
    mayNeedShaped b (pre ++ (x, y, true) :: post) = true := by
  simp [mayNeedShaped]

/-- `HasCompatibleShapingPaint` (sizes, encoding, typeface signature). -/
def absR (r : Rat) : Rat := if r < 0 then -r else r

def compatible (a b : Rat × Nat × String) : Bool :=
  decide (absR (a.1 - b.1) ≤ 1/1000) && a.2.1 == b.2.1 && a.2.2 == b.2.2

theorem compatible_symm (a b : Rat × Nat × String) : compatible a b = compatible b a := by
  have : absR (a.1 - b.1) = absR (b.1 - a.1) := by unfold absR; split <;> split <;> grind
  simp only [compatible, this]
  obtain ⟨x, n, t⟩ := a
  obtain ⟨y, m, u⟩ := b
  have e1 : (n == m) = (m == n) := by
    rw [Bool.eq_iff_iff, beq_iff_eq, beq_iff_eq]; exact ⟨Eq.symm, Eq.symm⟩
  have e2 : (t == u) = (u == t) := by
    rw [Bool.eq_iff_iff, beq_iff_eq, beq_iff_eq]; exact ⟨Eq.symm, Eq.symm⟩
  simp only [e1, e2]

/-- The tolerance is not transitive, which is why `CanUseShapedSequentialRuns` compares every
    run against the first run instead of its neighbour. -/
theorem compatible_not_transitive :
    compatible (10, 0, "A") (10 + 6/10000, 0, "A") = true ∧
    compatible (10 + 6/10000, 0, "A") (10 + 12/10000, 0, "A") = true ∧
    compatible (10, 0, "A") (10 + 12/10000, 0, "A") = false := by decide +kernel

/-- `CanUseShapedSequentialRuns`: at least two runs, all plain and compatible with the first. -/
def canShaped (rs : List (Bool × (Rat × Nat × String))) : Bool :=
  match rs with
  | [] | [_] => false
  | r0 :: rest => (r0 :: rest).all fun r => r.1 && compatible r0.2 r.2

theorem can_shaped_two (rs : List (Bool × (Rat × Nat × String))) (h : canShaped rs = true) : 2 ≤ rs.length := by
  match rs, h with
  | _ :: _ :: _, _ => simp

/-- `GetSequentialRunIndex`: binary search for the first run end greater than `cluster`. -/
def runIndexLoop (ends : List Int) (c : Int) : Nat → Int → Int → Int
  | 0, low, _ => low
  | fuel + 1, low, high =>
    if low ≤ high then
      let mid := low + (high - low) / 2
      if c < ends.getD mid.toNat 0 then runIndexLoop ends c fuel low (mid - 1)
      else runIndexLoop ends c fuel (mid + 1) high
    else low

def runIndex (ends : List Int) (c : Int) : Int := min (runIndexLoop ends c (ends.length + 1) 0 (ends.length - 1)) (ends.length - 1)

theorem run_index_vectors :
    runIndex [3, 7, 10] 0 = 0 ∧ runIndex [3, 7, 10] 3 = 1 ∧ runIndex [3, 7, 10] 9 = 2 ∧
    runIndex [3, 7, 10] 42 = 2 ∧ runIndex [] 0 = -1 := by decide

theorem run_index_le (ends : List Int) (c : Int) : runIndex ends c ≤ ends.length - 1 :=
  Int.min_le_right _ _

/-- `OffsetPoints`. -/
def offsetPoints (ps : List (Rat × Rat)) (dx dy : Rat) : List (Rat × Rat) := ps.map fun p => (p.1 + dx, p.2 + dy)

theorem offset_points_zero (ps : List (Rat × Rat)) : offsetPoints ps 0 0 = ps := by
  simp only [offsetPoints]
  conv => rhs; rw [← List.map_id ps]
  apply List.map_congr_left; intro p _; ext <;> simp <;> grind

/-- `TryCollectSequentialTextRuns` result check. -/
def collectOk (collected : Bool) (runs : Nat) (requireAnchor hasAnchor : Bool) : Bool :=
  collected && runs > 0 && (!requireAnchor || hasAnchor)

theorem collect_ok_needs_runs (c : Bool) (n : Nat) (r a : Bool) (h : collectOk c n r a = true) : 0 < n := by
  simp [collectOk] at h; exact h.1.2

/-- `TryCollectTextPathRuns`: collection must succeed with at least one run. -/
def textPathRunsOk (collected : Bool) (runs : Nat) : Bool := collected && runs != 0

theorem text_path_runs_ok_iff (c : Bool) (n : Nat) : textPathRunsOk c n = true ↔ c = true ∧ n ≠ 0 := by
  simp [textPathRunsOk]

/-- `GetSequentialRunBoundaryAdvance`: trailing spacing only between runs. -/
def boundaryAdvance (count : Nat) (i : Int) (trailing : Rat) : Rat :=
  if i < 0 ∨ count - 1 ≤ i then 0 else trailing

theorem boundary_advance_last (n : Nat) (t : Rat) : boundaryAdvance n (n - 1) t = 0 := by
  simp [boundaryAdvance] <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part27.cs"
  let bidi := ["property.unicode-bidi", "property.direction", "text.RelationshipWithBiDirectionality"]
  [ ⟨``may_need_shaped_cursive, .impl, s, f, "L192-L219", [], "Cursive code points always request shaped sequential runs."⟩,
    ⟨``to_logical_same, .impl, s, f, "L227-L238", bidi, "Logical bidi runs copy the visual run ranges."⟩,
    ⟨``normal_runs_no_spans, .impl, s, f, "L240-L251", bidi, "Runs with unicode-bidi: normal create no bidi spans."⟩,
    ⟨``to_logical_same_len, .impl, s, f, "L253-L262", bidi, "ToLogicalBidiRuns keeps one logical run per visual run."⟩,
    ⟨``spans_within, .impl, s, f, "L264-L276", bidi, "Bidi spans lie within the paragraph text."⟩,
    ⟨``spans_sorted, .impl, s, f, "L278-L290", bidi, "Bidi spans are sorted and disjoint."⟩,
    ⟨``needs_span_paragraph, .impl, s, f, "L292-L319", bidi, "The paragraph's own bidi settings need no span."⟩,
    ⟨``needs_ordering_iff, .impl, s, f, "L321-L341", bidi, "Ordering is needed for a run whose bidi differs from the paragraph."⟩,
    ⟨``can_shaped_two, .impl, s, f, "L343-L368", [], "Shaped sequential runs need at least two runs."⟩,
    ⟨``compatible_symm, .impl, s, f, "L370-L382", [], "HasCompatibleShapingPaint is symmetric."⟩,
    ⟨``compatible_not_transitive, .impl, s, f, "L372-L377", [], "The size tolerance is not transitive."⟩,
    ⟨``run_index_vectors, .impl, s, f, "L384-L402", [], "GetSequentialRunIndex finds the run containing a cluster."⟩,
    ⟨``offset_points_zero, .impl, s, f, "L404-L413", [], "OffsetPoints with a zero offset is the identity."⟩,
    ⟨``collect_ok_needs_runs, .impl, s, f, "L415-L434", [], "TryCollectSequentialTextRuns needs at least one run."⟩,
    ⟨``text_path_runs_ok_iff, .impl, s, f, "L567-L580", ["element.textPath"], "TryCollectTextPathRuns needs at least one run."⟩,
    ⟨``boundary_advance_last, .impl, s, f, "L582-L593", ["property.letter-spacing"], "The last sequential run adds no boundary spacing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialBidi
