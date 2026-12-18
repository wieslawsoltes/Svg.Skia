import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPlanner.cs — wrapped cluster layout

  `CreateClusterAdvances`, `CreateWrappedClusterSegments` (with `FlushSegment`: no cluster or
  advance is lost), `CreateWrappedClusterLines` (with `FlushLine`: greedy line filling),
  `CreateWrappedTextLengthTargets` and `CreateWrappedClusterPlacements` (overflow marker room,
  glyph scale and spacing gaps).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerWrapping

/-- `CreateClusterAdvances`: one non-negative advance per cluster. -/
def clusterAdvances (n : Nat) (xs : List Rat) : List Rat := (List.range n).map fun i => max 0 (xs.getD i 0)

theorem cluster_advances_length (n : Nat) (g : List Rat) : (clusterAdvances n g).length = n := by simp [clusterAdvances]

theorem cluster_advances_nonneg (n : Nat) (g : List Rat) (a : Rat) (h : a ∈ clusterAdvances n g) : 0 ≤ a := by
  simp [clusterAdvances] at h
  obtain ⟨i, _, rfl⟩ := h
  rw [Rat.max_def]; split <;> grind

/-- `CreateWrappedClusterSegments`: clusters `(advance, forced, allowed)` become segments
    `(count, advance, forced)`. -/
def segments : List (Rat × Bool × Bool) → Nat → Rat → List (Nat × Rat × Bool)
  | [], k, acc => if 0 < k then [(k, acc, false)] else []
  | (a, f, al) :: cs, k, acc => if f || al then (k + 1, acc + a, f) :: segments cs 0 0 else segments cs (k + 1) (acc + a)

def counts (ss : List (Nat × Rat × Bool)) : Nat := (ss.map (·.1)).sum

def advances (ss : List (Nat × Rat × Bool)) : Rat := (ss.map (·.2.1)).sum

theorem segments_count (cs : List (Rat × Bool × Bool)) : ∀ k acc, counts (segments cs k acc) = cs.length + k := by
  induction cs with
  | nil => intro k acc; simp only [segments]; split <;> simp [counts] <;> omega
  | cons c cs ih =>
    intro k acc
    obtain ⟨a, f, al⟩ := c
    simp only [segments]
    split
    · simp only [counts, List.map_cons, List.sum_cons] at ih ⊢; rw [ih]; simp; omega
    · rw [ih]; simp; omega

theorem segments_advance (cs : List (Rat × Bool × Bool)) :
    ∀ k acc, (k = 0 → acc = 0) → advances (segments cs k acc) = acc + (cs.map (·.1)).sum := by
  induction cs with
  | nil =>
    intro k acc h
    simp only [segments]
    split
    · simp [advances]
    · next hk => simp [advances]; have := h (by omega); grind
  | cons c cs ih =>
    intro k acc _
    obtain ⟨a, f, al⟩ := c
    simp only [segments]
    split
    · simp only [advances, List.map_cons, List.sum_cons] at ih ⊢
      rw [ih 0 0 (fun _ => rfl)]; grind
    · rw [ih (k + 1) (acc + a) (fun h => absurd h (by omega))]; simp; grind

/-- `FlushSegment`: a forced break with no pending clusters still yields an empty segment. -/
def flushSegment (pending : Nat) (acc : Rat) (forced : Bool) : List (Nat × Rat × Bool) :=
  if 0 < pending then [(pending, acc, forced)] else if forced then [(0, 0, true)] else []

theorem flush_segment_forced_empty : flushSegment 0 0 true = [(0, 0, true)] := rfl

theorem flush_segment_nothing (a : Rat) : flushSegment 0 a false = [] := rfl

/-- `CreateWrappedClusterLines` (inline size including tolerance `w`); lines are
    `(count, advance, overflows)`. -/
def flushLine (c : Nat) (a : Rat) (o : Bool) : List (Nat × Rat × Bool) := if 0 < c then [(c, a, o)] else []

def lines (w : Rat) : List (Nat × Rat × Bool) → Nat → Rat → List (Nat × Rat × Bool)
  | [], c, a => flushLine c a (decide (w < a))
  | (sc, sa, sf) :: rest, c, a =>
    if sc = 0 then flushLine c a false ++ lines w rest 0 0
    else
      let brk := decide (0 < c) && decide (w < a + sa)
      let pre := if brk then flushLine c a false else []
      let c1 := (if brk then 0 else c) + sc
      let a1 := if brk then sa else a + sa
      if sf then pre ++ [(c1, a1, false)] ++ lines w rest 0 0
      else if c1 = sc ∧ w < sa then pre ++ [(c1, a1, true)] ++ lines w rest 0 0
      else pre ++ lines w rest c1 a1

theorem lines_greedy : lines 10 [(1, 4, false), (1, 4, false), (1, 4, false)] 0 0 = [(2, 8, false), (1, 4, false)] := by
  decide +kernel

theorem lines_long_word_overflows : lines 10 [(1, 15, false), (1, 4, false)] 0 0 = [(1, 15, true), (1, 4, false)] := by
  decide +kernel

theorem flush_line_empty (a : Rat) (o : Bool) : flushLine 0 a o = [] := rfl

/-- Witness (before the fix): a segment that ends in a forced break was flushed before the overflow check, so an
    over-long line ending in a newline is reported as not overflowing (no `text-overflow` marker),
    while the same line without the newline is marked as overflowing. -/
theorem defect_forced_break_hides_overflow :
    lines 10 [(1, 15, true)] 0 0 = [(1, 15, false)] ∧ lines 10 [(1, 15, false)] 0 0 = [(1, 15, true)] := by
  decide +kernel

/-- `CreateWrappedClusterLines` after the fix: a forced break flushes with the overflow check. -/
def linesFixed (w : Rat) : List (Nat × Rat × Bool) → Nat → Rat → List (Nat × Rat × Bool)
  | [], c, a => flushLine c a (decide (w < a))
  | (sc, sa, sf) :: rest, c, a =>
    if sc = 0 then flushLine c a false ++ linesFixed w rest 0 0
    else
      let brk := decide (0 < c) && decide (w < a + sa)
      let pre := if brk then flushLine c a false else []
      let c1 := (if brk then 0 else c) + sc
      let a1 := if brk then sa else a + sa
      if sf then pre ++ [(c1, a1, decide (w < a1))] ++ linesFixed w rest 0 0
      else if c1 = sc ∧ w < sa then pre ++ [(c1, a1, true)] ++ linesFixed w rest 0 0
      else pre ++ linesFixed w rest c1 a1

/-- With the fix, the newline no longer hides the overflow: both lines are marked. -/
theorem forced_break_keeps_overflow :
    linesFixed 10 [(1, 15, true)] 0 0 = [(1, 15, true)] ∧ linesFixed 10 [(1, 15, false)] 0 0 = [(1, 15, true)] := by
  decide +kernel

/-- A forced break ends a fitting line without an overflow mark. -/
theorem forced_break_fitting_line : linesFixed 10 [(1, 4, true), (1, 4, false)] 0 0 = [(1, 4, false), (1, 4, false)] := by
  decide +kernel

/-- `CreateWrappedTextLengthTargets`. -/
def targets (hasLength : Bool) (len tol : Rat) (natural : List Rat) : List Rat :=
  if !hasLength || natural.isEmpty then natural
  else
    let total := (natural.map (max 0)).sum
    if total ≤ tol then natural.map fun _ => len / natural.length
    else
      let raw := natural.map fun n => if n ≤ 0 then 0 else len * n / total
      match (List.range natural.length).reverse.find? (fun i => 0 < natural.getD i 0) with
      | some i => raw.set i (raw.getD i 0 + (len - raw.sum))
      | none => raw

theorem targets_without_length (l t : Rat) (n : List Rat) : targets false l t n = n := by simp [targets]

theorem targets_vector : targets true 30 (3 / 2) [10, 0, 20] = [10, 0, 20] ∧ targets true 12 (3 / 2) [0, 0] = [6, 6] := by
  decide +kernel

/-- `CreateWrappedClusterPlacements`: with spacing, the gaps between `k` clusters absorb the
    difference so the line reaches its target. -/
def extraGap (k : Nat) (target natural : Rat) : Rat := if 1 < k then (target - natural) / (k - 1) else 0

theorem spacing_reaches_target (k : Nat) (t n : Rat) (hk : 1 < k) : n + ((k : Rat) - 1) * extraGap k t n = t := by
  unfold extraGap
  simp only [hk, ite_true]
  have : ((k : Rat) - 1) ≠ 0 := by
    have : (1 : Rat) < k := by exact_mod_cast hk
    grind
  grind

/-- Clusters are shown while they fit beside the overflow marker. -/
def visibleCount (available tol : Rat) : List Rat → Rat → Nat
  | [], _ => 0
  | a :: as, used => if available + tol < used + a then 0 else 1 + visibleCount available tol as (used + a)

theorem visible_count_le (avail tol : Rat) (as : List Rat) : ∀ u, visibleCount avail tol as u ≤ as.length := by
  induction as with
  | nil => intro; simp [visibleCount]
  | cons a as ih => intro u; simp only [visibleCount]; split <;> simp; have := ih (u + a); omega

/-- The rendered advance is the target with textLength and no marker, else the pen position. -/
def rendered (hasLength : Bool) (marker target pen : Rat) : Rat := if hasLength && decide (marker ≤ 0) then max 0 target else max 0 pen

theorem rendered_text_length (t p : Rat) : rendered true 0 t p = max 0 t := by simp [rendered]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPlanner"
  let f := "src/Svg.SceneGraph/SvgTextLayoutPlanner.cs"
  [ ⟨``cluster_advances_length, .impl, s, f, "L394-L405", [], "One advance per cluster."⟩,
    ⟨``cluster_advances_nonneg, .impl, s, f, "L394-L405", [], "Cluster advances are non-negative."⟩,
    ⟨``segments_count, .impl, s, f, "L407-L455", [], "Segments cover every cluster once."⟩,
    ⟨``segments_advance, .impl, s, f, "L407-L455", [], "Segments keep every cluster advance."⟩,
    ⟨``flush_segment_forced_empty, .impl, s, f, "L415-L432", ["text.WhiteSpace"], "A forced break with no clusters still breaks."⟩,
    ⟨``flush_segment_nothing, .impl, s, f, "L415-L432", [], "Nothing pending flushes nothing."⟩,
    ⟨``lines_greedy, .impl, s, f, "L457-L537", [], "Lines are filled greedily."⟩,
    ⟨``lines_long_word_overflows, .impl, s, f, "L457-L537", [], "A single over-long segment overflows its line."⟩,
    ⟨``defect_forced_break_hides_overflow, .impl, s, f, "L457-L537", [], "Witness: before the fix an over-long line ending in a forced break was not marked as overflowing."⟩,
    ⟨``forced_break_keeps_overflow, .impl, s, f, "L457-L537", [], "An over-long line ending in a forced break is marked as overflowing."⟩,
    ⟨``forced_break_fitting_line, .impl, s, f, "L457-L537", [], "A fitting line ended by a forced break does not overflow."⟩,
    ⟨``flush_line_empty, .impl, s, f, "L470-L484", [], "Empty lines are not emitted."⟩,
    ⟨``targets_without_length, .impl, s, f, "L539-L592", ["attribute.textLength"], "Without textLength lines keep their advance."⟩,
    ⟨``targets_vector, .impl, s, f, "L539-L592", ["attribute.textLength"], "textLength is shared by the wrapped lines."⟩,
    ⟨``spacing_reaches_target, .impl, s, f, "L594-L689", ["attribute.lengthAdjust"], "Spacing gaps make the line reach its target."⟩,
    ⟨``visible_count_le, .impl, s, f, "L594-L689", [], "At most every cluster is visible."⟩,
    ⟨``rendered_text_length, .impl, s, f, "L594-L689", ["attribute.textLength"], "textLength lines render at the target."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerWrapping
