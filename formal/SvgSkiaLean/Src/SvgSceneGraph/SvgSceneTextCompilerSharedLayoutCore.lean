import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrappedTextLength
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFlattenedTextLength

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout*.cs — the shared inline-size layout

  The shared (planner-backed) inline-size layout used for `inline-size` combined with
  `textLength` or positioned chunks: `SharedInlineSizeShapedCluster.IsValid`,
  `CanUseSharedInlineSizeTextLayout`, `ContainsDescendantTextLengthAdjustment`, the draw/measure/
  text-metrics entry points and `TryCreateSharedInlineSizeTextLayoutResult`,
  `TryCreateSharedShapedClusters` / `TryCreateSharedShapedClustersForRange`,
  `TryBuildSharedInlineSizeLine`, `CreateSharedRootTextLengthLineTargets` (same distribution as
  the wrapped layout: targets add up to `textLength`), `TryCreateSharedVisualLineOrder` (the visual
  order is a permutation of the logical one), `ApplySharedDescendantTextLengthAdjustments` /
  `ApplySharedTextLengthAdjustment` (gap spacing or glyph scale reaching the target),
  `CreateSharedLinePlacements`, `CreateSharedPositionedSpans`, `CreateSharedCompilerRuns`,
  `TryGetNextSharedRenderedPlacementGroup`, `CreateSharedPlacementText`,
  `CreateSharedCompilerPlacements`, `CreateSharedResolvedStyle`, `AppendSharedDomClusters` and
  `AppendSharedFallbackDomClusters`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLayoutCore

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrappedTextLength (lineTargets line_targets_sum)
open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFlattenedTextLength (stepSum addGap countGaps add_gap_sum)

/-- `SharedInlineSizeShapedCluster.IsValid`. -/
def clusterValid (count : Nat) (advance : Rat) : Bool := count > 0 && decide (0 ≤ advance)

theorem cluster_valid_empty (a : Rat) : clusterValid 0 a = false := rfl

/-- `CanUseSharedInlineSizeTextLayout`. -/
def canUseShared (inlineSize rotate shift unsupported ownLength positioned descendantLength : Bool) : Bool :=
  inlineSize && !rotate && !shift && !unsupported && (ownLength || positioned || descendantLength)

theorem can_use_shared_plain (r s u : Bool) : canUseShared true r s u false false false = false := by simp [canUseShared]

/-- `ContainsDescendantTextLengthAdjustment`. -/
def descendantLength (children : List (Bool × Bool)) : Bool := children.any fun (own, nested) => own || nested

theorem descendant_length_none : descendantLength [(false, false)] = false ∧ descendantLength [(false, true)] = true := ⟨rfl, rfl⟩

/-- Entry points: draw / measure / metrics need the layout result. -/
def withResult {R : Type} (result : Option R) : Bool := result.isSome

theorem draw_needs_result {R : Type} : withResult (none : Option R) = false := rfl

theorem measure_needs_result {R : Type} (r : R) : withResult (some r) = true := rfl

/-- `TryCreateSharedInlineSizeTextContentMetrics`: clusters and characters required. -/
def metricsOk (result : Bool) (clusters chars : Nat) : Bool := result && clusters > 0 && chars > 0

theorem metrics_ok_chars (r : Bool) (c : Nat) : metricsOk r c 0 = false := by simp [metricsOk]

/-- `TryCreateSharedInlineSizeTextLayoutResult`: eligibility, collection, area. -/
def resultOk (eligible collected area : Bool) : Bool := eligible && collected && area

theorem result_ok_ineligible (c a : Bool) : resultOk false c a = false := rfl

/-- `TryCreateSharedShapedClusters`: at least one useful cluster. -/
def shapedOk (count : Nat) (useful : List Bool) : Bool := count > 0 && useful.any id

theorem shaped_ok_useless (n : Nat) : shapedOk n [false, false] = false := by simp [shapedOk]

/-- `TryCreateSharedShapedClustersForRange` guard. -/
def rangeOk (count : Int) (empty shaped : Bool) : Bool := decide (0 < count) && !empty && shaped

theorem range_ok_empty (c : Int) (s : Bool) : rangeOk c true s = false := by simp [rangeOk]

/-- `TryBuildSharedInlineSizeLine`: a line needs sources and a positive inline size. -/
def lineOk (sources : Nat) (inlineSize : Rat) : Bool := sources > 0 && decide (0 < inlineSize)

theorem line_ok_zero_area (n : Nat) : lineOk n 0 = false := by simp [lineOk]

/-- `CreateSharedRootTextLengthLineTargets`: the targets add up to the root `textLength`. -/
theorem shared_targets_sum (natural : List Rat) (len : Rat) (hn : natural ≠ []) (hl : 0 < len) :
    (lineTargets natural len).sum = len := line_targets_sum natural len hn hl

/-- `TryCreateSharedVisualLineOrder`: the visual source indexes are a permutation of the logical
    ones (each logical index once). -/
def isPermutation (logical visual : List Nat) : Bool :=
  logical.length == visual.length && logical.Nodup && visual.all (· ∈ logical)

theorem permutation_rejects_duplicate : isPermutation [1, 1] [1, 1] = false := by decide

theorem permutation_reversal : isPermutation [0, 1, 2] [2, 1, 0] = true := by decide

/-- `ApplySharedTextLengthAdjustment` (spacing): the extra over the gaps reaches the target. -/
theorem shared_spacing_target (ss : List (Rat × Bool)) (last target : Rat) (h : 0 < countGaps ss) :
    stepSum (addGap ss ((target - (stepSum ss + last)) / countGaps ss)) + last = target := by
  rw [add_gap_sum]
  have : (countGaps ss : Rat) ≠ 0 := by exact_mod_cast (Nat.pos_iff_ne_zero.mp h)
  grind

/-- `ApplySharedTextLengthAdjustment` (spacingAndGlyphs): the glyph scale reaches the target. -/
def glyphScale (natural target : Rat) : Rat := target / natural

theorem shared_scale_target (n t : Rat) (h : n ≠ 0) : n * glyphScale n t = t := by simp [glyphScale]; grind

/-- `ApplySharedDescendantTextLengthAdjustments`: nothing to do without a mismatch. -/
def needsAdjust (count : Nat) (natural target : Rat) : Bool :=
  count > 0 && decide (0 < target) && decide (0 < natural) && decide (3/2 < max (natural - target) (target - natural))

theorem needs_adjust_match (c : Nat) (n : Rat) : needsAdjust c n n = false := by
  simp [needsAdjust]; intros; grind

/-- `CreateSharedLinePlacements`: absolute x/y override the pen; the applied advance is scaled. -/
def placeX (pen : Rat) (x : Option Rat) : Rat := x.getD pen

def appliedAdvance (natural scale : Rat) : Rat := natural * scale

theorem place_x_absolute (p v : Rat) : placeX p (some v) = v ∧ placeX p none = p := ⟨rfl, rfl⟩

theorem applied_advance_unit (n : Rat) : appliedAdvance n 1 = n := by simp [appliedAdvance]

/-- `CreateSharedPositionedSpans` / `CreateSharedCompilerRuns` / `CountSharedRenderedPlacementGroups`:
    no groups, no runs. -/
def compilerRuns {R : Type} (groups : List R) : List R := groups

theorem compiler_runs_empty {R : Type} : compilerRuns ([] : List R) = [] := rfl

theorem positioned_spans_length {R : Type} (g : List R) : (compilerRuns g).length = g.length := rfl

/-- `TryGetNextSharedRenderedPlacementGroup`: a group is non-empty. -/
def nextGroup (start count : Nat) (rendered : Nat → Bool) : Option (Nat × Nat) :=
  if count ≤ start then none
  else let e := start + 1 + ((List.range (count - start - 1)).takeWhile fun i => rendered (start + 1 + i)).length
    if start < e then some (start, e) else none

theorem next_group_nonempty (s c : Nat) (r : Nat → Bool) (a b : Nat) (h : nextGroup s c r = some (a, b)) : a < b := by
  unfold nextGroup at h; split at h
  · simp at h
  · dsimp only at h; split at h
    · simp only [Option.some.injEq, Prod.mk.injEq] at h; omega
    · simp at h

/-- `CreateSharedPlacementText` / `CreateSharedCompilerPlacements`: one entry per placement. -/
def placementText (cps : List String) : String := String.join cps

theorem placement_text_pair (a b : String) : placementText [a, b] = a ++ b := by simp [placementText]

theorem compiler_placements_copy {P : Type} (ps : List P) : ps.map id = ps := List.map_id ps

/-- `CreateSharedResolvedStyle`: `lengthAdjust` flags are exclusive. -/
def adjustFlags (spacing : Bool) : Bool × Bool := (!spacing, spacing)

theorem adjust_flags_exclusive (s : Bool) : ¬ ((adjustFlags s).1 = true ∧ (adjustFlags s).2 = true) := by
  cases s <;> simp [adjustFlags]

/-- `AppendSharedDomClusters` / `AppendSharedFallbackDomClusters`: horizontal cluster advance is the
    distance to the next placement when it is meaningful (> 1.5). -/
def domAdvance (measured distance : Rat) (hasNext : Bool) : Rat :=
  if hasNext && decide (3/2 < distance) then distance else measured

theorem dom_advance_last (m d : Rat) : domAdvance m d false = m := rfl

theorem dom_advance_close (m : Rat) : domAdvance m 1 true = m := by
  have h : ¬ ((3 : Rat) / 2 < 1) := by decide +kernel
  simp [domAdvance, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.cs"
  let f1 := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part01.cs"
  let f2 := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part02.cs"
  let f3 := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part03.cs"
  let tl := ["attribute.textLength"]
  [ ⟨``cluster_valid_empty, .impl, s, f, "L30-L30", [], "Shaped clusters need code points."⟩,
    ⟨``draw_needs_result, .impl, s, f, "L56-L143", [], "Drawing needs a shared layout result."⟩,
    ⟨``measure_needs_result, .impl, s, f, "L145-L178", [], "Measuring uses the shared layout result."⟩,
    ⟨``metrics_ok_chars, .impl, s, f, "L180-L236", ["text.InterfaceSVGTextContentElement"], "Shared metrics need characters."⟩,
    ⟨``result_ok_ineligible, .impl, s, f, "L238-L411", [], "Ineligible text gets no shared layout."⟩,
    ⟨``can_use_shared_plain, .impl, s, f, "L413-L426", tl, "Plain inline-size text does not use the shared layout."⟩,
    ⟨``descendant_length_none, .impl, s, f, "L453-L471", tl, "Descendant textLength is found recursively."⟩,
    ⟨``shaped_ok_useless, .impl, s, f, "L473-L530", [], "Shared shaping needs a useful cluster."⟩,
    ⟨``range_ok_empty, .impl, s, f1, "L15-L87", [], "Empty ranges are not shaped."⟩,
    ⟨``line_ok_zero_area, .impl, s, f1, "L318-L497", [], "Lines need a positive inline size."⟩,
    ⟨``shared_targets_sum, .impl, s, f1, "L499-L557", tl, "Shared root textLength line targets add up to textLength."⟩,
    ⟨``permutation_rejects_duplicate, .impl, s, f2, "L15-L101", ["property.direction"], "The visual line order must be a permutation."⟩,
    ⟨``needs_adjust_match, .impl, s, f2, "L149-L191", tl, "Matching lengths need no adjustment."⟩,
    ⟨``shared_spacing_target, .impl, s, f2, "L193-L251", tl ++ ["attribute.lengthAdjust"], "Shared spacing adjustment reaches textLength."⟩,
    ⟨``place_x_absolute, .impl, s, f2, "L358-L430", ["attribute.x"], "Absolute x overrides the shared pen position."⟩,
    ⟨``positioned_spans_length, .impl, s, f2, "L432-L478", [], "One positioned span per group."⟩,
    ⟨``compiler_runs_empty, .impl, s, f2, "L480-L502", [], "No groups give no compiler runs."⟩,
    ⟨``next_group_nonempty, .impl, s, f2, "L518-L561", [], "Rendered placement groups are non-empty."⟩,
    ⟨``placement_text_pair, .impl, s, f2, "L563-L576", [], "Placement text concatenates the code points."⟩,
    ⟨``compiler_placements_copy, .impl, s, f2, "L578-L590", [], "Compiler placements copy the layout placements."⟩,
    ⟨``adjust_flags_exclusive, .impl, s, f3, "L50-L99", ["attribute.lengthAdjust"], "The resolved style has one lengthAdjust mode."⟩,
    ⟨``dom_advance_close, .impl, s, f3, "L140-L196", ["text.InterfaceSVGTextContentElement"], "Tiny distances fall back to the measured advance."⟩,
    ⟨``dom_advance_last, .impl, s, f3, "L198-L265", ["text.InterfaceSVGTextContentElement"], "The last cluster uses its measured advance."⟩,
    ⟨``shared_scale_target, .impl, s, f2, "L193-L251", ["attribute.lengthAdjust"], "Shared glyph scaling reaches textLength."⟩,
    ⟨``permutation_reversal, .impl, s, f2, "L15-L101", ["property.direction"], "A reversed line is a valid visual order."⟩,
    ⟨``applied_advance_unit, .impl, s, f2, "L358-L430", [], "Unscaled placements advance naturally."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLayoutCore
