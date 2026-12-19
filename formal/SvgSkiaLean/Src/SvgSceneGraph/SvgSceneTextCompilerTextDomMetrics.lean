import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part01–04.cs / Part06.cs — text DOM run metrics

  Helpers of the `SVGTextContentElement` metrics (SVG 1.1 §10.17): `CreateSingleRunExtraHitCells`
  (hit cells for zero-length clusters), `GetInlineSizeRunTextLength`,
  `UsesVisualInlineSizeTextRunOrder`, `HasInlineSizeTextContentMetricBarriers` /
  `ContainsInlineSizeTextContentMetricBarrier`, `ClipTextDomRunClusters`,
  `TryCreateVerticalTextRunMetrics` (cluster offsets are prefix sums of advances),
  `TryCreatePlacedTextRunMetrics` (origin = first placement x), `CopyTextDomRunClusters`,
  `NormalizeTextPathClusterPoints` (only clusters that start where the previous one started are
  re-chained), `TryCreateClusterSources` (SVG font, shaped, fallback) and
  `ExpandTextBoundsWithHorizontalAdvanceBox`. Geometry is reduced to the quantities the
  properties need.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomMetrics

/-- `CreateSingleRunExtraHitCells`: one cell per zero-length cluster with a non-empty hit extent. -/
def extraHitCells (clusters : List (Nat × Bool)) : List Nat :=
  ((clusters.zipIdx).filter fun p => p.1.1 = 0 && p.1.2).map Prod.snd

theorem extra_hit_cells_zero_length (cs : List (Nat × Bool)) (i : Nat) (h : i ∈ extraHitCells cs) :
    ∃ c, cs[i]? = some c ∧ c.1 = 0 ∧ c.2 = true := by
  simp only [extraHitCells, List.mem_map, List.mem_filter, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨c, j⟩, ⟨hm, h1, h2⟩, rfl⟩ := h
  obtain ⟨-, hj, hc⟩ := List.mem_zipIdx hm
  refine ⟨c, ?_, h1, h2⟩
  simp only [Nat.zero_add] at hj
  simp only [Nat.sub_zero] at hc
  rw [List.getElem?_eq_getElem hj, hc]

/-- `GetInlineSizeRunTextLength`. -/
def runTextLength (lens : List Nat) : Nat := lens.foldl (· + ·) 0

theorem run_text_length_append (a b : List Nat) : runTextLength (a ++ b) = runTextLength a + runTextLength b := by
  simp only [runTextLength, List.foldl_append]
  generalize a.foldl (· + ·) 0 = x
  induction b generalizing x with
  | nil => rfl
  | cons y ys ih => simp only [List.foldl_cons]; rw [ih, ih (0 + y)]; omega

/-- `UsesVisualInlineSizeTextRunOrder`. -/
def visualOrder (rtl : Bool) (logical visual : List (Nat × String)) : Bool := rtl || logical != visual

theorem visual_order_iff (r : Bool) (l v : List (Nat × String)) :
    visualOrder r l v = false ↔ r = false ∧ l = v := by
  cases r <;> simp [visualOrder]

/-- `ContainsInlineSizeTextContentMetricBarrier` on a tree: an own `textLength` (unless ignored
    at the root) anywhere in a renderable subtree. -/
inductive T | node (ownLength renderable : Bool) (children : List T)

def barrier : Bool → T → Bool
  | ignore, .node own _ cs => (own && !ignore) || cs.attach.any fun ⟨c, _⟩ =>
      match c with | .node _ r _ => r && barrier false c

theorem barrier_root_ignored (cs : List T) : barrier true (.node true true cs) = barrier false (.node false true cs) := by
  simp [barrier]

theorem barrier_own_length (r : Bool) (cs : List T) : barrier false (.node true r cs) = true := by
  simp [barrier]

/-- `HasInlineSizeTextContentMetricBarriers`. -/
def hasBarriers (sequentialBarriers : Bool) (b : Bool) : Bool := sequentialBarriers || b

theorem has_barriers_sequential (b : Bool) : hasBarriers true b = true := by simp [hasBarriers]

/-- `ClipTextDomRunClusters` on one extent: clipped, or emptied when disjoint. -/
def clipExtent (empty : Bool) (intersection : Option (Rat × Rat)) (e : Rat × Rat) : Option (Rat × Rat) :=
  if empty then some e else intersection

theorem clip_extent_disjoint (e : Rat × Rat) : clipExtent false none e = none ∧ clipExtent true none e = some e :=
  ⟨rfl, rfl⟩

/-- `TryCreateVerticalTextRunMetrics`: `(start, end)` offsets per placement. -/
def offsets : Rat → List Rat → List (Rat × Rat)
  | _, [] => []
  | o, a :: as => (o, o + a) :: offsets (o + a) as

theorem offsets_chain (o : Rat) (as : List Rat) (i : Nat) (h : i + 1 < as.length) :
    ((offsets o as)[i]?.map Prod.snd) = ((offsets o as)[i + 1]?.map Prod.fst) := by
  induction as generalizing o i with
  | nil => simp at h
  | cons a as ih =>
    cases i with
    | zero => cases as with
      | nil => simp at h
      | cons b bs => simp [offsets]
    | succ k => simp only [offsets, List.getElem?_cons_succ]; exact ih _ k (by simp at h; omega)

theorem offsets_length (o : Rat) (as : List Rat) : (offsets o as).length = as.length := by
  induction as generalizing o with
  | nil => rfl
  | cons a as ih => simp [offsets, ih]

/-- `TryCreatePlacedTextRunMetrics` (overload): the run origin is the first placement's x. -/
def placedOrigin (xs : List Rat) : Rat := xs.head?.getD 0

theorem placed_origin_vectors (x : Rat) (xs : List Rat) : placedOrigin (x :: xs) = x ∧ placedOrigin [] = 0 := ⟨rfl, rfl⟩

/-- `CopyTextDomRunClusters` / `CopyTextDomClusterSources` copy element-wise. -/
def copyAll {C : Type} (l : List C) : List C := l.map id

theorem copy_all_same {C : Type} (l : List C) : copyAll l = l := List.map_id l

/-- `NormalizeTextPathClusterPoints` re-chains only clusters starting within tolerance of the
    previous start (1.5 user units, per axis). -/
def absR (r : Rat) : Rat := if r < 0 then -r else r

def rechain (prevStart curStart : Rat × Rat) : Bool :=
  !(absR (curStart.1 - prevStart.1) > 3/2 || absR (curStart.2 - prevStart.2) > 3/2)

theorem rechain_far (p c : Rat × Rat) (h : 3/2 < absR (c.1 - p.1)) : rechain p c = false := by
  simp [rechain, h]

/-- `TryCreateClusterSources`: SVG font, then shaped clusters, then the fallback (non-empty). -/
def clusterSources {S : Type} (svgFont shaped : Option S) (fallback : S) (fallbackEmpty : Bool) : Option (S × Bool) :=
  match svgFont with
  | some s => some (s, true)
  | none => match shaped with
    | some s => some (s, false)
    | none => if fallbackEmpty then none else some (fallback, false)

theorem cluster_sources_svg_font {S : Type} (a : S) (b : Option S) (f : S) (e : Bool) :
    clusterSources (some a) b f e = some (a, true) := rfl

/-- `ExpandTextBoundsWithHorizontalAdvanceBox` on `(l, t, r, b)`. -/
def expand (bounds : Rat × Rat × Rat × Rat) (x adv : Rat) : Rat × Rat × Rat × Rat :=
  if absR adv = 0 then bounds
  else (min bounds.1 (min x (x + adv)), bounds.2.1, max bounds.2.2.1 (max x (x + adv)), bounds.2.2.2)

/-- The advance box widens the bounds horizontally only: top and bottom are kept, so an empty
    (zero-height) bounds stays empty. -/
theorem expand_vertical_kept (b : Rat × Rat × Rat × Rat) (x a : Rat) :
    (expand b x a).2.1 = b.2.1 ∧ (expand b x a).2.2.2 = b.2.2.2 := by
  unfold expand; split <;> simp

theorem expand_contains_advance (b : Rat × Rat × Rat × Rat) (x a : Rat) (h : 0 < a) :
    (expand b x a).1 ≤ x ∧ x + a ≤ (expand b x a).2.2.1 := by
  have : absR a ≠ 0 := by unfold absR; split <;> grind
  simp only [expand, this, ite_false]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let p1 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part01.cs"
  let p2 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part02.cs"
  let p3 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part03.cs"
  let p4 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part04.cs"
  let p6 := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part06.cs"
  let dom := ["text.InterfaceSVGTextContentElement"]
  [ ⟨``extra_hit_cells_zero_length, .impl, s, p1, "L103-L119", dom, "Extra hit cells come from zero-length clusters with hit extents."⟩,
    ⟨``run_text_length_append, .impl, s, p1, "L372-L381", dom, "Inline-size run text length is additive."⟩,
    ⟨``visual_order_iff, .impl, s, p1, "L383-L405", ["property.direction"], "Logical order is used only for LTR lines in logical order."⟩,
    ⟨``has_barriers_sequential, .impl, s, p2, "L102-L108", dom, "Sequential run barriers block inline-size text metrics."⟩,
    ⟨``barrier_own_length, .impl, s, p2, "L110-L129", ["attribute.textLength"], "A descendant textLength is a text-metrics barrier."⟩,
    ⟨``barrier_root_ignored, .impl, s, p2, "L110-L129", ["attribute.textLength"], "The root textLength can be ignored when explicit breaks exist."⟩,
    ⟨``clip_extent_disjoint, .impl, s, p2, "L131-L180", dom, "Clusters outside the clip lose their extent."⟩,
    ⟨``offsets_chain, .impl, s, p3, "L374-L411", dom ++ ["property.writing-mode"], "Vertical cluster offsets chain end to start."⟩,
    ⟨``offsets_length, .impl, s, p3, "L374-L411", dom, "One vertical cluster per placement."⟩,
    ⟨``placed_origin_vectors, .impl, s, p3, "L413-L431", dom, "Placed run metrics start at the first placement."⟩,
    ⟨``copy_all_same, .impl, s, p4, "L384-L398", dom, "CopyTextDomRunClusters keeps the clusters."⟩,
    ⟨``rechain_far, .impl, s, p4, "L400-L440", ["text.TextpathLayoutRules"], "Separated text-path clusters are not re-chained."⟩,
    ⟨``cluster_sources_svg_font, .impl, s, p4, "L575-L600", ["element.font"], "SVG font cluster sources take priority."⟩,
    ⟨``expand_vertical_kept, .impl, s, p6, "L15-L30", dom, "The advance box widens bounds horizontally only."⟩,
    ⟨``expand_contains_advance, .impl, s, p6, "L15-L30", dom, "Expanded bounds contain the advance span."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomMetrics
