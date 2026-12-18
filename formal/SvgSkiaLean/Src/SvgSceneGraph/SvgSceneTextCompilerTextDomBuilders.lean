import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part01–05.cs — building text-content metrics

  How the `SVGTextContentElement` metrics are built from layouts: `TryCreateTextContentMetrics`
  (shared inline-size, wrapped/flattened textLength, inline-size textPath, inline-size,
  bidi-sequential, sequential), `CreateSingleRunTextContentMetrics` (zero-length clusters become
  extra hit cells), the per-layout builders (inline-size, wrapped/flattened textLength,
  inline-size textPath and its flow variant: success needs characters), the sequential builders
  and run collection, the run-metric dispatch (`TryCreateTextRunMetrics`,
  `TryCreatePlacedTextRunMetrics`, simple spacing/unpositioned, text-path, SVG font, unpositioned)
  and the cluster-source helpers (`TryCreateBidiClusterSources`, `TryCreateShapedClusterSources`,
  grapheme merging of run clusters and cluster sources, `CopyTextDomClusterSources`,
  `CreateFallbackTextDomClusterBounds`, `TryMeasureTextDomClusterBounds`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomBuilders

/-- `TryCreateTextContentMetrics`: the first builder that succeeds. -/
def firstSuccess {M : Type} (builders : List (Option M)) : Option M := builders.findSome? id

theorem first_success_order {M : Type} (a b : M) (rest : List (Option M)) : firstSuccess (none :: some a :: some b :: rest) = some a := by
  simp [firstSuccess]

/-- Builders succeed only with at least one character. -/
def withChars (n : Nat) : Bool := n > 0

theorem with_chars_zero : withChars 0 = false := rfl

/-- `CreateSingleRunTextContentMetrics`: characters from positive-length clusters, hit cells from
    the zero-length ones with an extent. -/
def charCount (lens : List Nat) : Nat := (lens.filter (0 < ·)).sum

def extraCells (cs : List (Nat × Bool)) : Nat := (cs.filter fun c => c.1 = 0 && !c.2).length

theorem char_count_ignores_zero (lens : List Nat) : charCount (0 :: lens) = charCount lens := by simp [charCount]

theorem extra_cells_positive (n : Nat) (e : Bool) (cs : List (Nat × Bool)) : extraCells ((n + 1, e) :: cs) = extraCells cs := by
  simp [extraCells]

/-- Per-layout builders (`TryCreateInlineSizeTextContentMetrics`, wrapped/flattened textLength,
    text-path variants): every run must convert, and the result needs characters. -/
def buildAll (layout : Bool) (runs : List (Option Nat)) : Option Nat :=
  if !layout then none else match runs.mapM id with
    | some ns => if ns.sum > 0 then some ns.sum else none
    | none => none

theorem build_all_failure (rs : List (Option Nat)) : buildAll true (none :: rs) = none := by simp [buildAll]

theorem build_all_no_layout (rs : List (Option Nat)) : buildAll false rs = none := rfl

theorem build_all_chars (rs : List (Option Nat)) (n : Nat) (h : buildAll true rs = some n) : 0 < n := by
  unfold buildAll at h; simp only [Bool.not_true, Bool.false_eq_true, ite_false] at h
  split at h
  · split at h
    · simp only [Option.some.injEq] at h; omega
    · simp at h
  · simp at h

theorem build_all_single (n : Nat) (h : 0 < n) : buildAll true [some n] = some n := by
  simp [buildAll, h]

theorem build_all_pair (a b : Nat) (h : 0 < a) : buildAll true [some a, some b] = some (a + b) := by
  simp [buildAll]; omega

theorem build_all_empty_layout : buildAll true [] = none := by simp [buildAll]

/-- The inline-size text-path builder rejects `method="stretch"`. -/
def textPathBuilder (flow : Option Nat) (fragment stretch : Bool) (runs : Option Nat) : Option Nat :=
  match flow with
  | some m => some m
  | none => if !fragment || stretch then none else runs.filter (0 < ·)

theorem text_path_builder_stretch (r : Option Nat) : textPathBuilder none true true r = none := rfl

theorem text_path_builder_flow (m : Nat) (f s : Bool) (r : Option Nat) : textPathBuilder (some m) f s r = some m := rfl

/-- `TryCreateSequentialTextContentMetrics` / `TryCreateBidiSequentialTextContentMetrics`:
    sequential barriers abort. -/
def sequentialBuilder (barriers : Bool) (runs : Option Nat) : Option Nat := if barriers then none else runs

theorem sequential_barrier (r : Option Nat) : sequentialBuilder true r = none := rfl

theorem bidi_sequential_barrier (r : Option Nat) : sequentialBuilder true r = none ∧ sequentialBuilder false r = r := ⟨rfl, rfl⟩

/-- `TryCollectSequentialTextContentRuns`: a positioned `tspan` aborts the sequential collection. -/
def collect (children : List (Bool × Nat)) : Option Nat :=
  if children.any (·.1) then none else some (children.map (·.2)).sum

theorem collect_positioned (n : Nat) (cs : List (Bool × Nat)) : collect ((true, n) :: cs) = none := by simp [collect]

theorem collect_runs (cs : List Nat) : collect (cs.map (false, ·)) = some cs.sum := by
  simp [collect, Function.comp_def]

/-- `TryCollectTextContentMetricsNodes`: no double space across nodes (as for drawing). -/
def dropLead (prevSpace collapses : Bool) (t : List Char) : List Char :=
  if prevSpace && collapses && t.head? == some ' ' then t.dropWhile (· = ' ') else t

theorem drop_lead_keep (t : List Char) : dropLead false true t = t := by simp [dropLead]

/-- `TryCreateTextRunMetrics` dispatch. -/
inductive Run | vertical | aligned | simpleUnpositioned | bidi | svgFont | svgFontClusters | fallback
  deriving DecidableEq, Repr

def runMetrics (vertical aligned simple bidi svgFont svgClusters : Bool) : Run :=
  if vertical then .vertical else if aligned then .aligned else if simple then .simpleUnpositioned
  else if bidi then .bidi else if svgFont then .svgFont else if svgClusters then .svgFontClusters else .fallback

theorem run_metrics_vertical_first (a b c d e : Bool) : runMetrics true a b c d e = .vertical := rfl

/-- `TryCreatePlacedTextRunMetrics`: every source must index a placement. -/
def placedOk (placements : Nat) (vertical : Bool) (sourceIdx : List Int) : Bool :=
  placements ≠ 0 && !vertical && sourceIdx.all fun i => decide (0 ≤ i) && decide (i < placements)

theorem placed_ok_index (p : Nat) (v : Bool) (is : List Int) (h : placedOk p v is = true) : ∀ i ∈ is, 0 ≤ i ∧ i < p := by
  simp [placedOk] at h; exact h.2

/-- `TryCreateSimpleSpacingPlacedTextRunMetrics` / `TryCreateSimpleUnpositionedTextRunMetrics`:
    rotated placements, SVG fonts and own `textLength` are excluded. -/
def simplePlaced (rotated svgFont ownLength : Bool) : Bool := !rotated && !svgFont && !ownLength

theorem simple_placed_rotated (s o : Bool) : simplePlaced true s o = false := rfl

theorem simple_unpositioned_length (r s : Bool) : simplePlaced r s true = false := by simp [simplePlaced]

/-- `TryCreateTextPathRunMetrics`: clusters are ordered by `max(start, relative offset)`. -/
def orderingOffset (start relative : Rat) : Rat := max start relative

theorem ordering_offset_ge (s r : Rat) : s ≤ orderingOffset s r := by unfold orderingOffset; grind

/-- `TryCreateSvgFontTextRunMetrics`: the advance to the next glyph with text, clamped. -/
def svgFontAdvance (x next : Rat) : Rat := max 0 (next - x)

theorem svg_font_advance_nonneg (x n : Rat) : 0 ≤ svgFontAdvance x n := by unfold svgFontAdvance; grind

/-- `TryCreateUnpositionedTextRunMetrics`: no sources or vertical text fails. -/
def unpositioned (sources : Nat) (vertical : Bool) : Bool := sources ≠ 0 && !vertical

theorem unpositioned_empty (v : Bool) : unpositioned 0 v = false := rfl

/-- Grapheme merging (`MergeTextDomRunClustersByGraphemeClusters`,
    `MergeTextDomClusterSourcesByGraphemeClusters`): advances of a cluster group are summed. -/
def mergeGroups : List Nat → List Rat → List Rat
  | [], as => if as = [] then [] else [as.sum]
  | g :: gs, as => (as.take g).sum :: mergeGroups gs (as.drop g)

theorem merge_groups_sum (gs : List Nat) (as : List Rat) : (mergeGroups gs as).sum = as.sum := by
  induction gs generalizing as with
  | nil => simp only [mergeGroups]; split <;> simp_all <;> grind
  | cons g gs ih =>
    simp only [mergeGroups, List.sum_cons, ih]
    rw [← List.sum_append, List.take_append_drop]

theorem merge_groups_trivial (a : Rat) : mergeGroups [] [a] = [a] := by simp [mergeGroups] <;> grind

/-- `CopyTextDomClusterSources`. -/
theorem copy_sources_same {S : Type} (l : List S) : l.map id = l := List.map_id l

/-- `TryCreateBidiClusterSources`: a single visual run needs no bidi sources. -/
def bidiSources (empty : Bool) (visualRuns : Nat) : Bool := !empty && 1 < visualRuns

theorem bidi_sources_single (e : Bool) : bidiSources e 1 = false := by cases e <;> rfl

/-- `TryCreateShapedClusterSources`: cluster char ranges must increase within the text. -/
def clusterRangeOk (start next len : Nat) : Bool := start < next && next ≤ len

theorem cluster_range_ok_nonempty (s n l : Nat) (h : clusterRangeOk s n l = true) : 0 < n - s := by
  simp [clusterRangeOk] at h; omega

/-- `CreateFallbackTextDomClusterBounds`: white space uses the advance box. -/
def fallbackBox (wsOnly emptyBounds : Bool) : Bool := wsOnly || emptyBounds

theorem fallback_box_ws (e : Bool) : fallbackBox true e = true := rfl

/-- `TryMeasureTextDomClusterBounds`: SVG font layout first, then rendered bounds, then metrics. -/
def boundsSource (svgFont rendered : Bool) : Nat := if svgFont then 0 else if rendered then 1 else 2

theorem bounds_source_metrics : boundsSource false false = 2 ∧ boundsSource true true = 0 := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let p1 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part01.cs"
  let p2 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part02.cs"
  let p3 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part03.cs"
  let p4 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part04.cs"
  let p5 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part05.cs"
  let dom := ["text.InterfaceSVGTextContentElement"]
  [ ⟨``char_count_ignores_zero, .impl, s, p1, "L15-L101", dom, "Zero-length clusters add no characters."⟩,
    ⟨``first_success_order, .impl, s, p1, "L164-L233", dom, "Text-content metrics come from the first applicable builder."⟩,
    ⟨``build_all_failure, .impl, s, p1, "L235-L370", dom, "One unconvertible inline-size run aborts the metrics."⟩,
    ⟨``build_all_chars, .impl, s, p1, "L407-L467", dom ++ ["attribute.textLength"], "Wrapped textLength metrics need characters."⟩,
    ⟨``build_all_no_layout, .impl, s, p1, "L469-L530", dom ++ ["attribute.textLength"], "Without a flattened layout there are no metrics."⟩,
    ⟨``text_path_builder_stretch, .impl, s, p1, "L532-L594", dom ++ ["attribute.method"], "Stretched text paths have no inline-size metrics."⟩,
    ⟨``text_path_builder_flow, .impl, s, p2, "L15-L100", dom, "The text-path flow metrics are used when available."⟩,
    ⟨``sequential_barrier, .impl, s, p2, "L182-L253", dom, "Sequential barriers prevent sequential metrics."⟩,
    ⟨``bidi_sequential_barrier, .impl, s, p2, "L255-L319", dom ++ ["property.direction"], "Bidi sequential metrics share the barrier check."⟩,
    ⟨``collect_runs, .impl, s, p2, "L321-L343", dom, "Sequential content runs collect every child run."⟩,
    ⟨``collect_positioned, .impl, s, p2, "L345-L450", dom ++ ["attribute.x"], "A positioned tspan aborts sequential collection."⟩,
    ⟨``drop_lead_keep, .impl, s, p3, "L15-L284", dom ++ ["text.WhiteSpace"], "Leading spaces are kept after a non-space."⟩,
    ⟨``run_metrics_vertical_first, .impl, s, p3, "L286-L372", dom ++ ["property.writing-mode"], "Vertical runs use vertical metrics first."⟩,
    ⟨``placed_ok_index, .impl, s, p3, "L433-L540", dom, "Placed sources index existing placements."⟩,
    ⟨``simple_placed_rotated, .impl, s, p4, "L15-L108", dom ++ ["attribute.rotate"], "Rotated placements use the general path."⟩,
    ⟨``simple_unpositioned_length, .impl, s, p4, "L110-L194", dom ++ ["attribute.textLength"], "Own textLength excludes the simple unpositioned path."⟩,
    ⟨``ordering_offset_ge, .impl, s, p4, "L196-L305", dom ++ ["element.textPath"], "Text-path clusters never order before the start offset."⟩,
    ⟨``merge_groups_sum, .impl, s, p4, "L307-L382", dom, "Grapheme merging preserves the total advance."⟩,
    ⟨``unpositioned_empty, .impl, s, p4, "L447-L500", dom, "No sources, no unpositioned metrics."⟩,
    ⟨``svg_font_advance_nonneg, .impl, s, p4, "L502-L573", dom ++ ["element.font"], "SVG font cluster advances are non-negative."⟩,
    ⟨``bidi_sources_single, .impl, s, p5, "L15-L89", dom ++ ["property.direction"], "A single visual run needs no bidi sources."⟩,
    ⟨``cluster_range_ok_nonempty, .impl, s, p5, "L228-L294", dom, "Shaped cluster ranges are non-empty."⟩,
    ⟨``merge_groups_trivial, .impl, s, p5, "L296-L367", dom, "A single source is kept by grapheme merging."⟩,
    ⟨``copy_sources_same, .impl, s, p5, "L369-L383", dom, "CopyTextDomClusterSources keeps the sources."⟩,
    ⟨``fallback_box_ws, .impl, s, p5, "L484-L522", dom ++ ["text.WhiteSpace"], "White-space clusters use the advance box."⟩,
    ⟨``bounds_source_metrics, .impl, s, p5, "L524-L582", dom, "Cluster bounds fall back to the metrics box."⟩,
    ⟨``extra_cells_positive, .impl, s, p1, "L15-L101", dom, "Positive-length clusters are not extra hit cells."⟩,
    ⟨``build_all_single, .impl, s, p1, "L235-L370", dom, "A single converted run gives its characters."⟩,
    ⟨``build_all_pair, .impl, s, p1, "L469-L530", dom, "Converted runs add their characters."⟩,
    ⟨``build_all_empty_layout, .impl, s, p1, "L407-L467", dom, "An empty layout has no metrics."⟩,
    ⟨``with_chars_zero, .impl, s, p2, "L15-L100", dom, "Metrics without characters are rejected."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomBuilders
