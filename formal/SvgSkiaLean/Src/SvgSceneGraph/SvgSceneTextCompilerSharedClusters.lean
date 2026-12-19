import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part01.cs — shared inline-size clusters and segments

  `TryFindSharedClusterCodepointRange` (map a shaped cluster's character range onto code point
  starts), `HasSharedInlinePositionAdjustment`, `TryGetSharedShapedCluster`,
  `IsSharedShapedClusterContinuation`, the local `FlushSegment` / `AppendCodepoint` of
  `CreateSharedInlineSizeWrapSegments` (segments of one white-space kind; wrap advances clamped
  at 0) and `GetSharedLineSourceIndexes`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedClusters

/-- The loop of `TryFindSharedClusterCodepointRange` (`cs` = cluster start, `ce` = cluster end). -/
def findRange (ls : List Int) (cs ce : Int) : Nat → Nat → Option Nat → Option (Nat × Nat)
  | 0, _, _ => none
  | fuel + 1, i, st =>
    if i + 1 < ls.length then
      let st' := if ls.getD i 0 = cs then some i else st
      match st' with
      | some s => if ls.getD (i + 1) 0 = ce then some (s, i - s + 1) else findRange ls cs ce fuel (i + 1) st'
      | none => findRange ls cs ce fuel (i + 1) st'
    else none

/-- A found range starts at the cluster start and ends at the cluster end. -/
theorem find_range_sound (ls : List Int) (cs ce : Int) : ∀ fuel i st s c,
    (∀ s0, st = some s0 → ls.getD s0 0 = cs ∧ s0 ≤ i) → findRange ls cs ce fuel i st = some (s, c) →
    ls.getD s 0 = cs ∧ ls.getD (s + c) 0 = ce ∧ 0 < c := by
  intro fuel
  induction fuel with
  | zero => intro i st s c _ h; simp [findRange] at h
  | succ n ih =>
    intro i st s c hinv h
    simp only [findRange] at h
    split at h
    · split at h
      · rename_i s1 hs1
        have hs1' : ls.getD s1 0 = cs ∧ s1 ≤ i := by
          split at hs1
          · rename_i heq; simp only [Option.some.injEq] at hs1; subst hs1; exact ⟨heq, Nat.le_refl _⟩
          · exact hinv s1 hs1
        split at h
        · rename_i hce
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          obtain ⟨rfl, rfl⟩ := h
          refine ⟨hs1'.1, ?_, by omega⟩
          have : s1 + (i - s1 + 1) = i + 1 := by omega
          rw [this]; exact hce
        · exact ih (i + 1) _ s c (fun s0 h0 => by rw [hs1] at h0; simp at h0; subst h0; exact ⟨hs1'.1, by omega⟩) h
      · rename_i hnone
        exact ih (i + 1) _ s c (fun s0 h0 => by rw [hnone] at h0; simp at h0) h
    · simp at h

def tryFindRange (ls : List Int) (cs len : Int) : Option (Nat × Nat) :=
  if len ≤ 0 then none else findRange ls cs (cs + len) ls.length 0 none

theorem find_range_vectors : tryFindRange [0, 1, 3, 4] 1 3 = some (1, 2) ∧ tryFindRange [0, 1, 3, 4] 2 1 = none ∧
    tryFindRange [0, 1] 0 0 = none := by decide

/-- `HasSharedInlinePositionAdjustment`. -/
def hasAdjustment (x y : Option Rat) (dx dy : Rat) : Bool := x.isSome || y.isSome || dx != 0 || dy != 0

theorem no_adjustment_iff (x y : Option Rat) (dx dy : Rat) :
    hasAdjustment x y dx dy = false ↔ x = none ∧ y = none ∧ dx = 0 ∧ dy = 0 := by
  cases x <;> cases y <;> simp [hasAdjustment]

/-- `TryGetSharedShapedCluster`: index in range and the cluster valid; `IsSharedShapedClusterContinuation`. -/
def getCluster (clusters : Option (List (Bool × Nat))) (i : Int) : Option Nat :=
  match clusters with
  | none => none
  | some cs => if i < 0 then none else match cs[i.toNat]? with
    | some (true, start) => some start
    | _ => none

def isContinuation (clusters : Option (List (Bool × Nat))) (i : Nat) : Bool :=
  match getCluster clusters i with | some start => start != i | none => false

theorem cluster_guards (cs : List (Bool × Nat)) : getCluster none 0 = none ∧ getCluster (some cs) (-1) = none ∧
    getCluster (some cs) cs.length = none := by
  simp [getCluster]

theorem continuation_start (cs : List (Bool × Nat)) (i : Nat) (h : cs[i]? = some (true, i)) :
    isContinuation (some cs) i = false := by
  have : ¬ ((i : Int) < 0) := by omega
  simp [isContinuation, getCluster, h, this]

/-- `AppendCodepoint` adds the clamped wrap advance; `FlushSegment` emits the open segment. -/
def appendAdvance (segAdvance wrap : Rat) : Rat := segAdvance + max 0 wrap

theorem append_advance_mono (a w : Rat) : a ≤ appendAdvance a w := by unfold appendAdvance; grind

def segAdvance (wraps : List Rat) : Rat := wraps.foldl appendAdvance 0

theorem seg_advance_nonneg (ws : List Rat) : 0 ≤ segAdvance ws := by
  unfold segAdvance
  suffices ∀ a, 0 ≤ a → 0 ≤ ws.foldl appendAdvance a by exact this 0 Rat.le_refl
  induction ws with
  | nil => intro a h; exact h
  | cons w ws ih => intro a h; exact ih _ (by have := append_advance_mono a w; grind)

/-- `FlushSegment` only emits non-empty segments with a known kind. -/
def flush (runs : Nat) (kind : Option Bool) : Bool := runs != 0 && kind.isSome

theorem flush_empty (k : Option Bool) : flush 0 k = false ∧ flush 3 none = false := by
  cases k <;> simp [flush]

/-- `GetSharedLineSourceIndexes`. -/
def sourceIndexes (idx : List Int) : List Int := idx.filter (0 ≤ ·)

theorem source_indexes_nonneg (idx : List Int) : ∀ i ∈ sourceIndexes idx, 0 ≤ i := by
  intro i hi; simp [sourceIndexes] at hi; exact hi.2

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part01.cs"
  [ ⟨``find_range_sound, .impl, s, f, "L89-L119", [], "Shared cluster ranges start and end on cluster boundaries."⟩,
    ⟨``find_range_vectors, .impl, s, f, "L89-L119", [], "Cluster ranges map onto code point starts."⟩,
    ⟨``no_adjustment_iff, .impl, s, f, "L121-L127", ["attribute.x", "attribute.dx"], "No position adjustment means no x, y, dx or dy."⟩,
    ⟨``cluster_guards, .impl, s, f, "L129-L145", [], "TryGetSharedShapedCluster rejects missing and out-of-range clusters."⟩,
    ⟨``continuation_start, .impl, s, f, "L147-L153", [], "A cluster's first code point is not a continuation."⟩,
    ⟨``flush_empty, .impl, s, f, "L165-L176", [], "FlushSegment emits nothing for an empty segment."⟩,
    ⟨``append_advance_mono, .impl, s, f, "L184-L195", [], "AppendCodepoint never shrinks the segment advance."⟩,
    ⟨``seg_advance_nonneg, .impl, s, f, "L155-L316", [], "Shared wrap segment advances are non-negative."⟩,
    ⟨``source_indexes_nonneg, .impl, s, f, "L564-L577", [], "GetSharedLineSourceIndexes keeps only real source indexes."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedClusters
