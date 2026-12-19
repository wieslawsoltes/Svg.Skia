import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs — `SvgTextContentMetrics` (SVG DOM text queries)

  SVG 1.1 §10.17 `SVGTextContentElement`: `getSubStringLength(charnum, nchars)` (the span of the
  clusters overlapping `[charnum, min(charnum+nchars, n))`), caret metadata, `getCharNumAtPosition`
  and selection extents. Modelled: the constructor's hit-test flag, `GetSubStringLength`,
  `TryGetCaretMetadata`, `GetCharNumAtPosition`, `HitTestCharacterCell`, `GetSelectionExtents`,
  `GetCluster`, `GetHitCells` (memoised), `ValidateCharacterIndex`, `GetClampedEndCharIndex`,
  `TryGetCharacterIndexAtPosition`, `CreateHitCells`, `HasHitCellCandidate`, `ContainsPoint`
  (0.25 tolerance), `MergeSelectionExtents`, `AreSameSelectionLine`, and the builder's
  `AppendRun`, `AppendRunAtCharacterIndex` and `AppendExtraHitCell`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextContentMetrics

/-- A cluster: start char, char length, start/end offsets. -/
structure Cl where
  start : Nat
  len : Nat
  s : Rat
  e : Rat
  deriving DecidableEq, Repr

/-- `GetClampedEndCharIndex` (computed in 64 bits, so no overflow). -/
def clampedEnd (n charnum nchars : Nat) : Nat := if charnum + nchars ≥ n then n else charnum + nchars

theorem clamped_end_le (n c k : Nat) : clampedEnd n c k ≤ n ∧ clampedEnd n c k ≤ c + k := by
  unfold clampedEnd; split <;> omega

/-- `ValidateCharacterIndex`. -/
def validIndex (n : Nat) (c : Int) : Bool := decide (0 ≤ c) && decide (c < n)

theorem valid_index_bounds (n : Nat) : validIndex n (-1) = false ∧ validIndex n n = false := by simp [validIndex]

/-- `GetSubStringLength` over the clusters that overlap the clamped range (`none` = no cluster). -/
def subStringLength (cs : List Cl) (charnum stop : Nat) : Rat :=
  let sel := cs.filter fun c => c.start < stop && charnum < c.start + c.len
  match sel with
  | [] => 0
  | c :: rest => max 0 (rest.foldl (fun m x => max m x.e) c.e - rest.foldl (fun m x => min m x.s) c.s)

theorem sub_string_length_nonneg (cs : List Cl) (a b : Nat) : 0 ≤ subStringLength cs a b := by
  unfold subStringLength; dsimp only; split
  · exact Rat.le_refl
  · grind

theorem sub_string_length_none (cs : List Cl) (a : Nat) : subStringLength cs a 0 = 0 := by
  have h : ∀ l : List Cl, l.filter (fun _ => false) = [] := by intro l; induction l <;> simp_all
  simp [subStringLength, h]

/-- `TryGetCaretMetadata`: indexes `0 … n`, the caret after the last character uses its end. -/
inductive Caret | start (i : Nat) | endOfLast | none
  deriving DecidableEq, Repr

def caret (n : Nat) (c : Int) : Caret :=
  if n = 0 ∨ c < 0 ∨ (n : Int) < c then .none else if c = n then .endOfLast else .start c.toNat

theorem caret_after_last (n : Nat) (h : 0 < n) : caret n n = .endOfLast := by
  simp [caret]; omega

theorem caret_empty (c : Int) : caret 0 c = .none := by simp [caret]

/-- `GetCluster`: the cluster containing the character. -/
def getCluster (cs : List Cl) (c : Nat) : Option Cl := cs.find? fun x => x.start ≤ c && c < x.start + x.len

theorem get_cluster_contains (cs : List Cl) (c : Nat) (x : Cl) (h : getCluster cs c = some x) :
    x.start ≤ c ∧ c < x.start + x.len := by
  have := List.find?_some h; simp at this; omega

/-- `TryGetCharacterIndexAtPosition` along the cluster: `inline` ∈ [0, distance]. -/
def charAt (start len : Nat) (inline distance : Rat) (floorIdx : Rat → Nat) : Option Nat :=
  if len = 0 ∨ distance ≤ 0 ∨ inline < 0 ∨ distance < inline then none
  else some (start + min (floorIdx (inline / (distance / len))) (len - 1))

theorem char_at_in_cluster (s l : Nat) (i d : Rat) (f : Rat → Nat) (k : Nat) (h : charAt s l i d f = some k) :
    s ≤ k ∧ k < s + l := by
  unfold charAt at h; split at h
  · simp at h
  · rename_i hc; simp only [Option.some.injEq] at h; subst h
    have : l ≠ 0 := fun e => hc (Or.inl e)
    omega

/-- `GetCharNumAtPosition`: the first hit cluster, else −1. -/
def charNumAt (hits : List (Option Nat)) : Int := match hits.findSome? id with | some i => i | none => -1

theorem char_num_none : charNumAt [none, none] = -1 ∧ charNumAt [none, some 3, some 5] = 3 := by decide

/-- `ContainsPoint` with tolerance 0.25. -/
def containsPoint (empty : Bool) (l t r b x y : Rat) : Bool :=
  !empty && decide (l - 1/4 ≤ x) && decide (x ≤ r + 1/4) && decide (t - 1/4 ≤ y) && decide (y ≤ b + 1/4)

theorem contains_point_corner (l t r b : Rat) (hl : l ≤ r) (ht : t ≤ b) :
    containsPoint false l t r b (l - 1/4) (t - 1/4) = true := by
  simp [containsPoint]; constructor <;> grind

theorem contains_point_empty (l t r b x y : Rat) : containsPoint true l t r b x y = false := rfl

/-- `HitTestCharacterCell`: any hit cell contains the point (none without cells). -/
def hitTest (has : Bool) (cells : List Bool) : Bool := has && cells.any id

theorem hit_test_no_cells (cs : List Bool) : hitTest false cs = false := rfl

/-- `HasHitCellCandidate` and the constructor flag. -/
def hasCandidate (hitEmpty : List Bool) : Bool := hitEmpty.any (!·)

def hasHitCells (extras : Nat) (hitEmpty : List Bool) : Bool := extras > 0 || hasCandidate hitEmpty

theorem has_hit_cells_extras (n : Nat) (h : 0 < n) (hs : List Bool) : hasHitCells n hs = true := by
  simp [hasHitCells]; omega

theorem has_candidate_all_empty (n : Nat) : hasCandidate (List.replicate n true) = false := by
  simp [hasCandidate]

/-- `CreateHitCells`: the extra cells followed by the non-empty cluster hit extents. -/
def createHitCells {R : Type} (extras : List R) (clusters : List (R × Bool)) : List R :=
  extras ++ (clusters.filter (!·.2)).map Prod.fst

theorem create_hit_cells_extras_first {R : Type} (e : List R) (c : List (R × Bool)) :
    (createHitCells e c).take e.length = e := by simp [createHitCells]

/-- `GetHitCells`: computed once, then reused. -/
def hitCellsMemo {R : Type} (cached : Option (List R)) (compute : List R) : List R := cached.getD compute

theorem hit_cells_memo {R : Type} (c x : List R) : hitCellsMemo (some c) x = c := rfl

/-- `AreSameSelectionLine` on `(l, t, r, b)` boxes. -/
def sameLine (a b : Rat × Rat × Rat × Rat) : Bool :=
  let overlap := min a.2.2.2 b.2.2.2 - max a.2.1 b.2.1
  let h := min (a.2.2.2 - a.2.1) (b.2.2.2 - b.2.1)
  let gap := max 0 (max a.1 b.1 - min a.2.2.1 b.2.2.1)
  decide (0 < h) && decide (h * (1/2) ≤ overlap) && decide (gap ≤ max (3/2) (h * (1/4)))

theorem same_line_touching : sameLine (0, 0, 10, 10) (10, 0, 20, 10) = true ∧
    sameLine (0, 0, 10, 10) (0, 20, 10, 30) = false := by decide +kernel

/-- `MergeSelectionExtents`: adjacent extents on one line are unioned. -/
def unionB (a b : Rat × Rat × Rat × Rat) : Rat × Rat × Rat × Rat :=
  (min a.1 b.1, min a.2.1 b.2.1, max a.2.2.1 b.2.2.1, max a.2.2.2 b.2.2.2)

def merge : List (Rat × Rat × Rat × Rat) → List (Rat × Rat × Rat × Rat) → List (Rat × Rat × Rat × Rat)
  | acc, [] => acc.reverse
  | [], e :: es => merge [e] es
  | last :: acc, e :: es => if sameLine last e then merge (unionB last e :: acc) es else merge (e :: last :: acc) es

theorem merge_never_grows (acc es : List (Rat × Rat × Rat × Rat)) : (merge acc es).length ≤ acc.length + es.length := by
  induction es generalizing acc with
  | nil => simp [merge]
  | cons e es ih =>
    cases acc with
    | nil => have := ih [e]; simp [merge] at *; omega
    | cons l acc =>
      simp only [merge]; split
      · have := ih (unionB l e :: acc); simp at *; omega
      · have := ih (e :: l :: acc); simp at *; omega

/-- `GetSelectionExtents`: zero characters give no extents. -/
def selectionExtents (nchars : Nat) (ext : List (Rat × Rat × Rat × Rat)) : List (Rat × Rat × Rat × Rat) :=
  if nchars = 0 then [] else merge [] ext

theorem selection_extents_zero (e : List (Rat × Rat × Rat × Rat)) : selectionExtents 0 e = [] := rfl

/-- `SvgTextContentMetricsBuilder.AppendRun`: clusters are shifted by the run start, the char
    count grows by the cluster lengths, and the text length by the clamped run length. -/
def appendRun (n : Nat) (len : Rat) (clusterLens : List Nat) (runLength : Rat) : Nat × Rat :=
  (n + clusterLens.sum, len + max 0 runLength)

theorem append_run_monotone (n : Nat) (l : Rat) (cs : List Nat) (r : Rat) :
    n ≤ (appendRun n l cs r).1 ∧ l ≤ (appendRun n l cs r).2 := by
  simp [appendRun]; grind

/-- `AppendRunAtCharacterIndex`: counts and length only grow (max). -/
def appendAt (n : Nat) (len : Rat) (start : Nat) (clusterLens : List Nat) (runStart runLength : Rat) : Nat × Rat :=
  (max n (start + clusterLens.sum), max len (runStart + max 0 runLength))

theorem append_at_monotone (n : Nat) (l : Rat) (s : Nat) (cs : List Nat) (a b : Rat) :
    n ≤ (appendAt n l s cs a b).1 ∧ l ≤ (appendAt n l s cs a b).2 := by
  simp [appendAt]; grind

/-- `AppendExtraHitCell`: only non-empty hit extents are kept. -/
def extraHit {R : Type} (cells : List R) (r : R) (empty : Bool) : List R := if empty then cells else cells ++ [r]

theorem extra_hit_empty {R : Type} (c : List R) (r : R) : extraHit c r true = c := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs"
  let dom := ["text.InterfaceSVGTextContentElement"]
  [ ⟨``has_hit_cells_extras, .impl, s, f, "L32-L43", dom, "Extra hit cells enable hit testing."⟩,
    ⟨``sub_string_length_nonneg, .impl, s, f, "L51-L88", dom, "getSubStringLength is non-negative."⟩,
    ⟨``caret_after_last, .impl, s, f, "L107-L131", dom, "The caret after the last character uses its end point."⟩,
    ⟨``char_num_none, .impl, s, f, "L138-L151", dom, "getCharNumAtPosition returns the first hit or −1."⟩,
    ⟨``hit_test_no_cells, .impl, s, f, "L153-L170", dom, "Without hit cells nothing is hit."⟩,
    ⟨``selection_extents_zero, .impl, s, f, "L172-L206", dom, "Zero characters have no selection extents."⟩,
    ⟨``get_cluster_contains, .impl, s, f, "L208-L233", dom, "GetCluster returns the cluster containing the character."⟩,
    ⟨``hit_cells_memo, .impl, s, f, "L235-L245", dom, "Hit cells are computed once."⟩,
    ⟨``valid_index_bounds, .impl, s, f, "L247-L253", dom, "Character indexes must lie in [0, n)."⟩,
    ⟨``clamped_end_le, .impl, s, f, "L255-L261", dom, "The substring end is clamped to the character count."⟩,
    ⟨``char_at_in_cluster, .impl, s, f, "L263-L320", dom, "A position maps to a character inside its cluster."⟩,
    ⟨``create_hit_cells_extras_first, .impl, s, f, "L322-L347", dom, "Extra hit cells come first."⟩,
    ⟨``has_candidate_all_empty, .impl, s, f, "L349-L360", dom, "Clusters without hit extents are no candidates."⟩,
    ⟨``contains_point_corner, .impl, s, f, "L362-L374", dom, "ContainsPoint tolerates 0.25 units."⟩,
    ⟨``merge_never_grows, .impl, s, f, "L376-L410", dom, "Merging selection extents never adds extents."⟩,
    ⟨``same_line_touching, .impl, s, f, "L412-L423", dom, "Touching extents on one line merge; extents on other lines do not."⟩,
    ⟨``append_run_monotone, .impl, s, f, "L442-L480", dom, "AppendRun only grows the character count and text length."⟩,
    ⟨``append_at_monotone, .impl, s, f, "L482-L517", dom, "AppendRunAtCharacterIndex only grows the metrics."⟩,
    ⟨``extra_hit_empty, .impl, s, f, "L529-L537", dom, "Empty extra hit extents are dropped."⟩,
    ⟨``sub_string_length_none, .impl, s, f, "L51-L88", dom, "An empty range has length 0."⟩,
    ⟨``caret_empty, .impl, s, f, "L107-L131", dom, "Empty text has no caret metadata."⟩,
    ⟨``contains_point_empty, .impl, s, f, "L362-L374", dom, "Empty bounds contain no point."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextContentMetrics
