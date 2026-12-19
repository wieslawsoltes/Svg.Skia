import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBoundaryResolver.cs — quantified laws

  Grapheme cluster starts, combining/joining codepoints, break-opportunity whitespace, invisible
  break opportunities and no-break classes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryResolverDepth

def width (s : Nat) : Nat := if s > 0xFFFF then 2 else 1

theorem width_pos (s : Nat) : 1 ≤ width s := by unfold width; split <;> omega

/-- The loop of `GetGraphemeClusterStartCharIndexes` after the first codepoint. -/
def clusterLoop (startsNew : Nat → Nat → Nat → Bool) (isRI : Nat → Bool) :
    Nat → List Nat → Nat → Nat → List Nat
  | _, [], _, _ => []
  | prev, c :: cs, idx, run =>
    let new := startsNew prev c run
    let run' := if isRI c then (if new then 1 else run + 1) else 0
    (if new then [idx] else []) ++ clusterLoop startsNew isRI c cs (idx + width c) run'

def clusterStarts (startsNew : Nat → Nat → Nat → Bool) (isRI : Nat → Bool) : List Nat → List Nat
  | [] => []
  | s :: ss => 0 :: clusterLoop startsNew isRI s ss (width s) (if isRI s then 1 else 0)

theorem cluster_loop_bounds (sn : Nat → Nat → Nat → Bool) (isRI : Nat → Bool) (prev : Nat) (cs : List Nat)
    (idx run : Nat) :
    (clusterLoop sn isRI prev cs idx run).Pairwise (· < ·) ∧
    ∀ x ∈ clusterLoop sn isRI prev cs idx run, idx ≤ x ∧ x < idx + (cs.map width).sum := by
  induction cs generalizing prev idx run with
  | nil => simp [clusterLoop]
  | cons c cs ih =>
    have hw := width_pos c
    cases hn : sn prev c run
    · obtain ⟨h1, h2⟩ := ih c (idx + width c) (if isRI c then run + 1 else 0)
      simp only [clusterLoop, hn, Bool.false_eq_true, ↓reduceIte, List.nil_append, List.map_cons, List.sum_cons]
      exact ⟨h1, fun x hx => by have := h2 x hx; omega⟩
    · obtain ⟨h1, h2⟩ := ih c (idx + width c) (if isRI c then 1 else 0)
      simp only [clusterLoop, hn, ↓reduceIte, List.singleton_append, List.map_cons, List.sum_cons,
        List.pairwise_cons, List.mem_cons]
      refine ⟨⟨fun x hx => by have := h2 x hx; omega, h1⟩, ?_⟩
      rintro x (rfl | hx)
      · omega
      · have := h2 x hx; omega

/-- Cluster starts begin at 0, strictly increase, and stay inside the text. -/
theorem cluster_starts_sorted (sn : Nat → Nat → Nat → Bool) (isRI : Nat → Bool) (text : List Nat) :
    (clusterStarts sn isRI text).Pairwise (· < ·) ∧
    (∀ x ∈ clusterStarts sn isRI text, x < (text.map width).sum) ∧
    (text ≠ [] → (clusterStarts sn isRI text).head? = some 0) := by
  cases text with
  | nil => simp [clusterStarts]
  | cons s ss =>
    obtain ⟨h1, h2⟩ := cluster_loop_bounds sn isRI s ss (width s) (if isRI s then 1 else 0)
    have hw := width_pos s
    refine ⟨?_, ?_, fun _ => rfl⟩
    · simp only [clusterStarts, List.pairwise_cons]
      exact ⟨fun x hx => by have := h2 x hx; omega, h1⟩
    · intro x hx
      simp only [clusterStarts, List.mem_cons] at hx
      simp only [List.map_cons, List.sum_cons]
      rcases hx with rfl | hx
      · omega
      · have := h2 x hx; omega

/-- `IsCombiningOrJoiningCodepoint` (`isMark` is the Mn/Mc/Me category test). -/
def isCombiningOrJoining (isMark : Nat → Bool) (c : Nat) : Bool :=
  c = 0x200C || c = 0x200D || c = 0x2060 || c = 0xFEFF || (0xFE00 ≤ c && c ≤ 0xFE0F) ||
  (0xE0100 ≤ c && c ≤ 0xE01EF) || (0x1F3FB ≤ c && c ≤ 0x1F3FF) || (0xE0020 ≤ c && c ≤ 0xE007F) || isMark c

/-- Joiners, variation selectors, emoji modifiers and tags always combine, whatever their
    general category; any other codepoint combines exactly when it is a mark. -/
theorem combining_or_joining_cases (isMark : Nat → Bool) (c : Nat) :
    ((0xFE00 ≤ c ∧ c ≤ 0xFE0F) ∨ (0x1F3FB ≤ c ∧ c ≤ 0x1F3FF) ∨ c = 0x200D → isCombiningOrJoining isMark c = true) ∧
    (c < 0x200C → isCombiningOrJoining isMark c = isMark c) := by
  constructor
  · intro h
    simp only [isCombiningOrJoining, Bool.or_eq_true, decide_eq_true_eq, Bool.and_eq_true]
    omega
  · intro h
    simp only [isCombiningOrJoining]
    have : (decide (c = 0x200C) || decide (c = 0x200D) || decide (c = 0x2060) || decide (c = 0xFEFF) ||
      (decide (0xFE00 ≤ c) && decide (c ≤ 0xFE0F)) || (decide (0xE0100 ≤ c) && decide (c ≤ 0xE01EF)) ||
      (decide (0x1F3FB ≤ c) && decide (c ≤ 0x1F3FF)) || (decide (0xE0020 ≤ c) && decide (c ≤ 0xE007F))) = false := by
      simp only [Bool.or_eq_false_iff, decide_eq_false_iff_not, Bool.and_eq_false_iff]; omega
    rw [this]; simp

/-- `IsBreakOpportunityWhitespace`: no-break spaces and joiners never offer a break. -/
def isBreakWhitespace (isWs : Nat → Bool) (noBreakAdjacent : Option Nat → Bool) (c : Nat)
    (prev next : Option Nat) (insideBidi : Bool) : Bool :=
  if !isWs c || insideBidi || noBreakAdjacent prev || noBreakAdjacent next then false
  else c ≠ 0x00A0 && c ≠ 0x2007 && c ≠ 0x202F && c ≠ 0x2060 && c ≠ 0xFEFF

theorem break_whitespace_cases (isWs : Nat → Bool) (nba : Option Nat → Bool) (c : Nat)
    (prev next : Option Nat) (ib : Bool) :
    (isBreakWhitespace isWs nba c prev next ib = true →
      isWs c = true ∧ ib = false ∧ c ≠ 0x00A0 ∧ c ≠ 0x2007 ∧ c ≠ 0x202F) ∧
    (c = 0x00A0 → isBreakWhitespace isWs nba c prev next ib = false) := by
  constructor
  · intro h
    unfold isBreakWhitespace at h
    split at h
    · simp at h
    · rename_i hc
      simp only [Bool.or_eq_true, Bool.not_eq_true', not_or, Bool.not_eq_false] at hc
      simp only [Bool.and_eq_true, decide_eq_true_eq] at h
      refine ⟨hc.1.1.1, by simpa using hc.1.1.2, h.1.1.1.1, h.1.1.1.2, h.1.1.2⟩
  · rintro rfl; unfold isBreakWhitespace; split <;> simp

/-- `IsInvisibleBreakOpportunity`: soft hyphen and zero-width space. -/
def isInvisibleBreak (noBreakAdjacent : Option Nat → Bool) (cp : List Nat) (prev next : Option Nat)
    (insideBidi : Bool) : Bool :=
  match cp with
  | [] => false
  | c :: _ => if insideBidi || noBreakAdjacent prev || noBreakAdjacent next then false
    else c = 0x00AD || c = 0x200B

theorem invisible_break_iff (nba : Option Nat → Bool) (cp : List Nat) (prev next : Option Nat) (ib : Bool) :
    isInvisibleBreak nba cp prev next ib = true ↔
      ∃ c rest, cp = c :: rest ∧ (c = 0x00AD ∨ c = 0x200B) ∧ ib = false ∧
        nba prev = false ∧ nba next = false := by
  cases cp with
  | nil => simp [isInvisibleBreak]
  | cons c rest =>
    cases ib <;> cases h1 : nba prev <;> cases h2 : nba next <;> simp [isInvisibleBreak, h1, h2]

/-- `GetCodepointScalar`. -/
def codepointScalar (cp : List Nat) : Int :=
  match cp with
  | c :: _ => c
  | [] => -1

theorem codepoint_scalar_cases (cp : List Nat) :
    (codepointScalar cp = -1 ↔ cp = []) ∧ (∀ c rest, cp = c :: rest → codepointScalar cp = c) := by
  cases cp with
  | nil => simp [codepointScalar]
  | cons c rest =>
    refine ⟨?_, fun c' rest' h => by simp only [List.cons.injEq] at h; obtain ⟨rfl, rfl⟩ := h; rfl⟩
    simp only [codepointScalar, reduceCtorEq]

inductive LB | combining | zwj | glue | wordJoiner | other
  deriving DecidableEq

def glueLike (c : LB) : Bool := c = .glue || c = .wordJoiner

def attachLike (c : LB) : Bool := c = .combining || c = .zwj || glueLike c

/-- `IsEmergencyBreakSuppressed`. -/
def emergencySuppressed (cur next : LB) : Bool := attachLike cur || attachLike next

/-- `IsHardNoBreakBoundary`. -/
def hardNoBreak (cur next : LB) : Bool := glueLike cur || glueLike next

theorem emergency_suppressed_symmetric (cur next : LB) :
    emergencySuppressed cur next = emergencySuppressed next cur ∧
    (emergencySuppressed cur next = false ↔ attachLike cur = false ∧ attachLike next = false) := by
  cases cur <;> cases next <;> decide

/-- Every hard no-break boundary also suppresses emergency breaks, and the relation is
    symmetric. -/
theorem hard_no_break_implies_suppressed (cur next : LB) :
    (hardNoBreak cur next = true → emergencySuppressed cur next = true) ∧
    hardNoBreak cur next = hardNoBreak next cur := by
  cases cur <;> cases next <;> decide

/-- `IsHardNoBreakFormatCodepoint`. -/
def hardNoBreakFormat (cp : List Nat) : Bool :=
  match cp with
  | c :: _ => c = 0x200C || c = 0x200D || c = 0x2060 || c = 0xFEFF
  | [] => false

/-- Hard no-break format controls are always treated as combining/joining codepoints. -/
theorem hard_no_break_format_combining (isMark : Nat → Bool) (cp : List Nat) :
    (hardNoBreakFormat cp = true → ∃ c rest, cp = c :: rest ∧ isCombiningOrJoining isMark c = true) ∧
    hardNoBreakFormat [] = false := by
  refine ⟨fun h => ?_, rfl⟩
  cases cp with
  | nil => simp [hardNoBreakFormat] at h
  | cons c rest =>
    refine ⟨c, rest, rfl, ?_⟩
    simp only [hardNoBreakFormat, Bool.or_eq_true, decide_eq_true_eq] at h
    simp only [isCombiningOrJoining, Bool.or_eq_true, decide_eq_true_eq, Bool.and_eq_true]
    omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBoundaryResolver"
  let f := "src/Svg.SceneGraph/SvgTextBoundaryResolver.cs"
  [ ⟨``cluster_starts_sorted, .impl, s, f, "L348-L379", [], "Grapheme cluster starts begin at 0, strictly increase and stay inside the text."⟩,
    ⟨``combining_or_joining_cases, .impl, s, f, "L427-L440", [], "Joiners, selectors, modifiers and tags always combine; other codepoints only if marks."⟩,
    ⟨``break_whitespace_cases, .impl, s, f, "L442-L457", [], "Break-opportunity whitespace excludes no-break spaces and bidi/format contexts."⟩,
    ⟨``invisible_break_iff, .impl, s, f, "L459-L475", [], "Invisible break opportunities are soft hyphens and zero-width spaces outside no-break contexts."⟩,
    ⟨``codepoint_scalar_cases, .impl, s, f, "L521-L524", [], "Codepoint scalars are -1 for empty text, else the first scalar."⟩,
    ⟨``emergency_suppressed_symmetric, .impl, s, f, "L534-L544", [], "Emergency breaks are suppressed symmetrically next to attaching classes."⟩,
    ⟨``hard_no_break_implies_suppressed, .impl, s, f, "L546-L550", [], "Hard no-break boundaries are symmetric and always suppress emergency breaks."⟩,
    ⟨``hard_no_break_format_combining, .impl, s, f, "L552-L556", [], "Hard no-break format controls are combining/joining codepoints."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryResolverDepth
