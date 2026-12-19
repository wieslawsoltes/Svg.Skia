import SvgSkiaLean.Core.LawEntry

/-!
  # Text layout helpers in the split part files

  * `SvgTextBidiResolver.StrongClass` / `GetStrongDirection` (Part02): UAX #9 strong classes
    (AL folds into R) and paragraph-direction detection including isolate/embedding initiators
    (SVG 1.1 §10.7.4 relationship with bidirectionality).
  * `SvgTextBoundaryResolver.IsHangulSyllableNoBreak` (Part01, UAX #14 LB26/LB27) and
    `IsHangulGraphemeClusterContinuation` (UAX #29 GB6–GB8): the same jamo-sequence relation.
  * `SvgTextLayoutPlanner.GetWrappedInlineProgression` / `ApplyClusterIndexes` (Part01) and
    `CreateBreakOpportunities` / `HasVisualReordering` (Part02).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutHelpers

/-! ## Bidi -/

inductive Bidi | L | R | AL | LRE | LRO | LRI | RLE | RLO | RLI | EN | AN | ON | WS | FSI | PDF | PDI
  deriving DecidableEq, Repr

def strongClass : Bidi → Option Bidi
  | .L => some .L
  | .R | .AL => some .R
  | _ => none

/-- `GetStrongDirection`: `some true` is right-to-left. -/
def strongDirection : Bidi → Option Bool
  | .L | .LRE | .LRO | .LRI => some false
  | .R | .AL | .RLE | .RLO | .RLI => some true
  | _ => none

/-- Strong classes are fixed points of `StrongClass`. -/
theorem strong_class_idempotent (b : Bidi) : (strongClass b).bind strongClass = strongClass b := by
  cases b <;> rfl

/-- `StrongClass` and `GetStrongDirection` agree on every strong class. -/
theorem strong_class_agrees_with_direction (b c : Bidi) (h : strongClass b = some c) :
    strongDirection b = strongDirection c := by
  cases b <;> simp [strongClass] at h <;> subst h <;> rfl

/-- Weak and neutral classes (and FSI, whose direction is resolved later) carry no direction. -/
theorem weak_classes_directionless :
    ∀ b ∈ [Bidi.EN, .AN, .ON, .WS, .FSI, .PDF, .PDI], strongDirection b = none ∧ strongClass b = none := by
  decide

/-! ## Hangul -/

inductive Jamo | L | V | T | LV | LVT | other
  deriving DecidableEq, Repr

/-- `IsHangulSyllableNoBreak` (line-break classes JL/JV/JT/H2/H3). -/
def lineNoBreak (cur next : Jamo) : Bool :=
  (cur == .L && (next == .L || next == .V || next == .LV || next == .LVT)) ||
  ((cur == .V || cur == .LV) && (next == .V || next == .T)) ||
  ((cur == .T || cur == .LVT) && next == .T)

/-- `IsHangulGraphemeClusterContinuation` over scalar classifications. -/
def clusterContinues (prev cur : Jamo) : Bool :=
  (prev == .L && (cur == .L || cur == .V || cur == .LV || cur == .LVT)) ||
  ((prev == .V || prev == .LV) && (cur == .V || cur == .T)) ||
  ((prev == .T || prev == .LVT) && cur == .T)

/-- Both rule sets accept exactly the same jamo pairs (UAX #14 LB26/27 = UAX #29 GB6–8). -/
theorem line_and_grapheme_rules_agree (a b : Jamo) : lineNoBreak a b = clusterContinues a b := rfl

/-- A syllable never continues into a leading consonant except after another leading consonant. -/
theorem leading_consonant_starts_syllable (a : Jamo) (h : a ≠ .L) : lineNoBreak a .L = false := by
  cases a <;> simp_all [lineNoBreak]

/-- Non-Hangul text never joins Hangul jamo. -/
theorem other_never_joins (j : Jamo) : lineNoBreak .other j = false ∧ lineNoBreak j .other = false := by
  cases j <;> decide

/-- The canonical `L V T` syllable shape is unbreakable. -/
theorem lvt_block_unbroken : lineNoBreak .L .V ∧ lineNoBreak .V .T ∧ lineNoBreak .T .T := by decide

/-! ## Layout planner -/

inductive Flow | horizontalLtr | horizontalRtl | verticalLr | verticalRl
  deriving DecidableEq, Repr

/-- `GetWrappedInlineProgression` (`rtl` = paragraph `direction: rtl`). -/
def inlineProgression (flow : Flow) (rtl : Bool) : Int :=
  match flow with
  | .horizontalRtl => -1
  | .verticalLr | .verticalRl => if rtl then -1 else 1
  | .horizontalLtr => 1

theorem inline_progression_unit (f : Flow) (r : Bool) :
    inlineProgression f r = 1 ∨ inlineProgression f r = -1 := by
  cases f <;> cases r <;> simp [inlineProgression]

theorem horizontal_ignores_direction (r : Bool) :
    inlineProgression .horizontalLtr r = 1 ∧ inlineProgression .horizontalRtl r = -1 := ⟨rfl, rfl⟩

/-- `ApplyClusterIndexes` on contiguous clusters of the given code-point counts. -/
def clusterLabels : Nat → List Nat → List Nat
  | _, [] => []
  | i, c :: cs => List.replicate c i ++ clusterLabels (i + 1) cs

/-- Every code point covered by the clusters receives exactly one label. -/
theorem cluster_labels_length (i : Nat) (cs : List Nat) : (clusterLabels i cs).length = cs.sum := by
  induction cs generalizing i with
  | nil => rfl
  | cons c cs ih => simp [clusterLabels, ih]

/-- Labels are cluster indices: all lie in `[i, i + #clusters)`. -/
theorem cluster_labels_in_range (i : Nat) (cs : List Nat) (x : Nat) (h : x ∈ clusterLabels i cs) :
    i ≤ x ∧ x < i + cs.length := by
  induction cs generalizing i with
  | nil => simp [clusterLabels] at h
  | cons c cs ih =>
    simp only [clusterLabels, List.mem_append, List.mem_replicate] at h
    rcases h with ⟨_, rfl⟩ | h
    · simp
    · have := ih (i + 1) h; simp; omega

/-- `CreateBreakOpportunities` filter: forced line breaks always survive; soft ones need wrapping. -/
def keepOpportunity (forced allowsSoftWrapping : Bool) : Bool := forced || allowsSoftWrapping

theorem forced_breaks_kept (w : Bool) : keepOpportunity true w = true := by cases w <;> rfl

theorem nowrap_drops_soft_breaks : keepOpportunity false false = false := rfl

/-- `HasVisualReordering`: any difference in run count, start or length. -/
def hasReordering (logical visual : List (Nat × Nat)) : Bool := logical != visual

theorem identical_runs_not_reordered (r : List (Nat × Nat)) : hasReordering r r = false := by
  simp [hasReordering]

theorem different_counts_reordered (a b : List (Nat × Nat)) (h : a.length ≠ b.length) :
    hasReordering a b = true := by
  simp only [hasReordering, bne_iff_ne, ne_eq]; intro e; exact h (congrArg List.length e)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayout"
  [ ⟨``strong_class_idempotent, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs", "L125-L133", ["text.RelationshipWithBiDirectionality"],
      "StrongClass maps strong classes to fixed points (AL folds into R)."⟩,
    ⟨``strong_class_agrees_with_direction, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs", "L198-L206", ["text.RelationshipWithBiDirectionality"],
      "GetStrongDirection agrees with StrongClass on strong characters."⟩,
    ⟨``weak_classes_directionless, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs", "L198-L206", ["property.unicode-bidi"],
      "Weak and neutral classes do not decide the direction."⟩,
    ⟨``line_and_grapheme_rules_agree, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.Part01.cs", "L451-L459", ["text.CharactersAndGlyphs"],
      "Hangul grapheme continuation and line no-break rules accept the same jamo pairs."⟩,
    ⟨``leading_consonant_starts_syllable, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.Part01.cs", "L399-L407", ["text.CharactersAndGlyphs"],
      "Only a leading consonant may precede a leading consonant without a break."⟩,
    ⟨``other_never_joins, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.Part01.cs", "L399-L407", ["text.CharactersAndGlyphs"],
      "Non-Hangul characters never join Hangul jamo."⟩,
    ⟨``inline_progression_unit, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs", "L161-L170", ["text.SettingInlineProgressionDirection"],
      "Wrapped inline progression is a unit direction."⟩,
    ⟨``horizontal_ignores_direction, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs", "L161-L170", ["text.SettingInlineProgressionDirection"],
      "Horizontal flows fix the progression; only vertical flows consult direction."⟩,
    ⟨``cluster_labels_length, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs", "L429-L441", ["text.CharactersAndGlyphs"],
      "ApplyClusterIndexes labels every covered code point once."⟩,
    ⟨``cluster_labels_in_range, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs", "L429-L441", ["text.CharactersAndGlyphs"],
      "Cluster labels are valid cluster indices."⟩,
    ⟨``forced_breaks_kept, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part02.cs", "L64-L98", ["text.TextLayoutIntroduction"],
      "Forced line breaks are kept even when soft wrapping is disabled."⟩,
    ⟨``nowrap_drops_soft_breaks, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part02.cs", "L64-L98", ["text.TextLayoutIntroduction"],
      "Soft break opportunities are dropped without soft wrapping."⟩,
    ⟨``identical_runs_not_reordered, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part02.cs", "L100-L119", ["text.RelationshipWithBiDirectionality"],
      "Identical logical and visual runs are not a reordering."⟩,
    ⟨``different_counts_reordered, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part02.cs", "L100-L119", ["text.RelationshipWithBiDirectionality"],
      "A different run count is a reordering."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutHelpers
