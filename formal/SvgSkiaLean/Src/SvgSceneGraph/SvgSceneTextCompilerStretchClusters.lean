import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs — stretched text-path clusters and path placement

  `method="stretch"` clusters (`TryCreateShapedStretchedTextPathClusters`, each cluster emitted
  once; `TryCreateShapedClusterGlyphRunPath` slice bounds; `TryGetStretchTextClusterRange`,
  `TryGetStretchClusterText`, `TryGetSortedClusterStarts`, `TryGetClusterText`,
  `TryShapeStretchTextRun` resolver choice, `TryCreateFallbackStretchedTextPathClusters` with
  prefix-measured advances), the stretched decorations
  (`CreateStretchedTextPathDecorationRuns`, `AppendStretchedTextPathDecorationRun`) and the
  visibility rule of `TryCreateTextPathCodepointPlacements` (SVG 1.1 §10.13.3: a glyph whose
  midpoint is off an open path is not rendered). Shaping, measuring and path warping are opaque.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerStretchClusters

/-- `TryGetStretchTextClusterRange` over sorted `[start, end)` ranges. -/
def findRange : List (Nat × Nat) → Nat → Option (Nat × Nat)
  | [], _ => none
  | r :: rs, c => if r.1 ≤ c ∧ c < r.2 then some r else if c < r.1 then none else findRange rs c

theorem find_range_contains (rs : List (Nat × Nat)) (c : Nat) (r : Nat × Nat) (h : findRange rs c = some r) :
    r.1 ≤ c ∧ c < r.2 := by
  induction rs with
  | nil => simp [findRange] at h
  | cons x xs ih =>
    simp only [findRange] at h
    split at h
    · simp only [Option.some.injEq] at h; subst h; assumption
    · split at h
      · simp at h
      · exact ih h

/-- `TryGetStretchClusterText`. -/
def clusterText (text : List Char) (r : Nat × Nat) : Option (List Char) :=
  if r.2 ≤ r.1 ∨ text.length < r.2 then none else some ((text.drop r.1).take (r.2 - r.1))

theorem cluster_text_length (t : List Char) (r : Nat × Nat) (c : List Char) (h : clusterText t r = some c) :
    c.length = r.2 - r.1 ∧ 0 < c.length := by
  unfold clusterText at h; split at h
  · simp at h
  · simp only [Option.some.injEq] at h; subst h; simp; omega

/-- `TryGetSortedClusterStarts`: in-range starts, sorted and de-duplicated. -/
def sortedStarts (len : Nat) (cs : List Nat) : Option (List Nat) :=
  if len = 0 ∨ cs.isEmpty ∨ cs.any (len ≤ ·) then none
  else some ((List.range len).filter (· ∈ cs))

theorem sorted_starts_in_range (len : Nat) (cs xs : List Nat) (h : sortedStarts len cs = some xs) :
    ∀ x ∈ xs, x < len ∧ x ∈ cs := by
  unfold sortedStarts at h; split at h
  · simp at h
  · simp only [Option.some.injEq] at h; subst h; intro x hx; simp at hx; exact hx

/-- `TryGetClusterText`: the text from a start to the next start (or the end). -/
def textOfCluster (len : Nat) (starts : List Nat) (s : Nat) : Option (Nat × Nat) :=
  match starts.dropWhile (· < s) with
  | x :: rest => if x ≠ s then none else
      let e := rest.head?.getD len
      if e ≤ s ∨ len < e then none else some (s, e)
  | [] => none

theorem text_of_cluster_vector : textOfCluster 5 [0, 2, 4] 2 = some (2, 4) ∧ textOfCluster 5 [0, 2, 4] 4 = some (4, 5) ∧
    textOfCluster 5 [0, 2, 4] 3 = none := by decide

/-- `TryShapeStretchTextRun`: the directed resolver wins over the plain one. -/
def shapeResolver (directed plain : Bool) : Option Bool := if directed then some true else if plain then some false else none

theorem shape_resolver_none : shapeResolver false false = none ∧ shapeResolver true true = some true := ⟨rfl, rfl⟩

/-- `TryCreateShapedClusterGlyphRunPath` slice guard. -/
def sliceOk (start count glyphs points clusters : Nat) : Bool :=
  0 < count && start + count ≤ glyphs && points == glyphs && clusters == glyphs

theorem slice_ok_bounds (s c g p k : Nat) (h : sliceOk s c g p k = true) : s + c ≤ g ∧ 0 < c := by
  simp [sliceOk] at h; omega

/-- `TryCreateShapedStretchedTextPathClusters`: a cluster start may be emitted only once. -/
def emitOnce : List Nat → List Nat → Option (List Nat)
  | seen, [] => some seen
  | seen, c :: cs => if c ∈ seen then none else emitOnce (c :: seen) cs

theorem emit_once_nodup (cs : List Nat) : ∀ seen out, seen.Nodup → emitOnce seen cs = some out → out.Nodup := by
  induction cs with
  | nil => intro seen out hs h; simp [emitOnce] at h; subst h; exact hs
  | cons c cs ih =>
    intro seen out hs h
    simp only [emitOnce] at h
    split at h
    · simp at h
    · rename_i hc; exact ih _ _ (List.nodup_cons.mpr ⟨hc, hs⟩) h

/-- `TryCreateFallbackStretchedTextPathClusters`: advances are prefix-measurement differences,
    clamped at 0; with monotone prefix widths they add up to the full width. -/
def prefixAdvances : Rat → List Rat → List Rat
  | _, [] => []
  | prev, p :: ps => max 0 (p - prev) :: prefixAdvances p ps

theorem prefix_advances_sum (prev : Rat) (ps : List Rat) (h : List.Pairwise (· ≤ ·) (prev :: ps)) :
    (prefixAdvances prev ps).sum = (ps.getLast?.getD prev) - prev := by
  induction ps generalizing prev with
  | nil => simp [prefixAdvances]; grind
  | cons p ps ih =>
    have hp : prev ≤ p := List.rel_of_pairwise_cons h (by simp)
    have := ih p (List.Pairwise.of_cons h)
    simp only [prefixAdvances, List.sum_cons, this]
    cases ps with
    | nil => simp; grind
    | cons q qs => simp at this ⊢; grind

/-- `CreateStretchedTextPathDecorationRuns`: nothing without layers or advance; per layer the
    overline, line-through and underline attempts in that order. -/
def decorationAttempts (layers : Nat) (advance : Rat) : Nat := if layers = 0 ∨ advance ≤ 0 then 0 else 3 * layers

theorem decoration_attempts_none (a : Rat) : decorationAttempts 0 a = 0 := by simp [decorationAttempts]

/-- `AppendStretchedTextPathDecorationRun`: added only when declared, created and warped. -/
def appendDecoration (declared created warped : Bool) : Nat := if declared && created && warped then 1 else 0

theorem append_decoration_undeclared (c w : Bool) : appendDecoration false c w = 0 := rfl

/-- `TryCreateTextPathCodepointPlacements`: visibility of a glyph midpoint on the path. -/
inductive Vis | skip | stop | place
  deriving DecidableEq, Repr

def visibility (closed : Bool) (mid pathLength loopEnd : Rat) : Vis :=
  if loopEnd ≤ mid then .stop
  else if closed ∧ 0 < pathLength then .place
  else if mid ≤ 0 then .skip
  else if pathLength ≤ mid then .stop
  else .place

/-- On an open path only glyphs whose midpoint lies strictly inside the path are rendered. -/
theorem visible_on_path (mid L e : Rat) (h : visibility false mid L e = .place) : 0 < mid ∧ mid < L := by
  unfold visibility at h
  repeat' split at h
  all_goals simp_all
  all_goals grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs"
  let st := ["attribute.method", "text.TextpathLayoutRules"]
  [ ⟨``emit_once_nodup, .impl, s, f, "L21-L90", st, "Shaped stretch clusters are emitted at most once each."⟩,
    ⟨``slice_ok_bounds, .impl, s, f, "L92-L122", st, "Cluster glyph slices stay inside the shaped run."⟩,
    ⟨``find_range_contains, .impl, s, f, "L124-L146", st, "The found cluster range contains the character."⟩,
    ⟨``cluster_text_length, .impl, s, f, "L148-L163", st, "Cluster text spans exactly its non-empty range."⟩,
    ⟨``sorted_starts_in_range, .impl, s, f, "L165-L187", st, "Sorted cluster starts are in range."⟩,
    ⟨``text_of_cluster_vector, .impl, s, f, "L189-L213", st, "Cluster text runs to the next cluster start."⟩,
    ⟨``shape_resolver_none, .impl, s, f, "L215-L235", st, "The directed glyph resolver is preferred."⟩,
    ⟨``prefix_advances_sum, .impl, s, f, "L237-L276", st, "Fallback stretch clusters add up to the measured width."⟩,
    ⟨``decoration_attempts_none, .impl, s, f, "L278-L310", ["property.text-decoration"], "No decoration layers, no stretched decorations."⟩,
    ⟨``append_decoration_undeclared, .impl, s, f, "L312-L333", ["property.text-decoration"], "Undeclared decoration kinds are not added."⟩,
    ⟨``visible_on_path, .impl, s, f, "L349-L599", ["text.TextpathLayoutRules"], "Glyphs whose midpoint is off an open path are not rendered."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerStretchClusters
