import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part02.cs / Part03.cs — shared line advances

  A shaped cluster spans source indexes `[start, end)` and carries one advance, attributed to its
  first source index (`GetSharedSourceNaturalAdvance`); spacing is only added between units, not
  inside a cluster (`ShouldAddSharedInterUnitSpacing`, `GetSharedTextLengthGapStepIndexes`,
  `CreateSharedStepAdvances`). Also `HasSameSourceOrder`, `GetSharedSourceRangeNaturalAdvance`,
  `GetSharedAdjustedLineAdvance`, `CountSharedRenderedPlacementGroups`, and from Part03
  `CreateSharedLayoutPlacements`, `SumSharedNaturalAdvances`, `IsSharedRenderedCodepoint`,
  `ToSharedLayoutFlow`, `CreateFlattenedUtf16Starts`, `CreateSharedRenderedUtf16Starts` and
  `GetSharedLineFinalX/Y`. Clusters are a lookup `index → (start, end, advance)`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLineAdvances

abbrev Clusters := Nat → Option (Nat × Nat × Rat)

/-- `GetSharedSourceNaturalAdvance`. -/
def sourceAdvance (cl : Clusters) (natural : List Rat) (i : Nat) : Rat :=
  match cl i with
  | some (start, _, adv) => if start = i then adv else 0
  | none => natural.getD i 0

theorem indicator_sum (adv : Rat) : ∀ n : Nat, ((List.range (n + 1)).map fun k => if k = 0 then adv else 0).sum = adv
  | 0 => by simp <;> grind
  | n + 1 => by
    rw [List.range_succ, List.map_append, List.sum_append, indicator_sum adv n]
    simp <;> grind

/-- A cluster's advance is counted exactly once over its source indexes. -/
theorem cluster_advance_once (cl : Clusters) (nat : List Rat) (start n : Nat) (e : Nat) (adv : Rat)
    (h : ∀ k, k < n + 1 → cl (start + k) = some (start, e, adv)) :
    ((List.range (n + 1)).map fun k => sourceAdvance cl nat (start + k)).sum = adv := by
  have hk : ∀ k ∈ List.range (n + 1), sourceAdvance cl nat (start + k) = if k = 0 then adv else 0 := by
    intro k hk
    simp only [List.mem_range] at hk
    simp only [sourceAdvance, h k hk]
    by_cases k0 : k = 0 <;> simp [k0] <;> omega
  rw [List.map_congr_left hk]
  exact indicator_sum adv n

/-- `ShouldAddSharedInterUnitSpacing`: spacing only after the last code point of a cluster. -/
def addSpacing (cl : Clusters) (i next : Nat) : Bool :=
  match cl i with | some (_, e, _) => decide (e ≤ next) | none => true

theorem add_spacing_inside_cluster (cl : Clusters) (i next s e : Nat) (a : Rat) (h : cl i = some (s, e, a))
    (hn : next < e) : addSpacing cl i next = false := by
  simp [addSpacing, h]; omega

/-- `GetSharedTextLengthGapStepIndexes`. -/
def gapSteps (cl : Clusters) (src : List Nat) (start count : Nat) : List Nat :=
  ((List.range (start + count - 1)).filter (start ≤ ·)).filter fun i => addSpacing cl (src.getD i 0) (src.getD (i + 1) 0)

theorem gap_steps_range (cl : Clusters) (src : List Nat) (st c i : Nat) (h : i ∈ gapSteps cl src st c) :
    st ≤ i ∧ i + 1 < st + c := by
  simp [gapSteps] at h; omega

/-- `CreateSharedStepAdvances`: one step per source index; the last step is 0. -/
def steps (cl : Clusters) (src : List Nat) (step : Nat → Rat) : List Rat :=
  (List.range src.length).map fun i =>
    if i + 1 < src.length then
      (match cl (src.getD i 0) with
       | some (_, e, _) => if src.getD (i + 1) 0 < e then 0 else step i
       | none => step i)
    else 0

theorem steps_last_zero (cl : Clusters) (src : List Nat) (f : Nat → Rat) (h : 0 < src.length) :
    (steps cl src f).length = src.length ∧ (steps cl src f)[src.length - 1]? = some 0 := by
  refine ⟨by simp [steps], ?_⟩
  have hlt : src.length - 1 < src.length := by omega
  have hn : ¬ (src.length - 1 + 1 < src.length) := by omega
  simp [steps, List.getElem?_range hlt, hn]

/-- `HasSameSourceOrder`. -/
def sameOrder (a b : List Int) : Bool := a.length == b.length && (List.zip a b).all fun p => p.1 == p.2

theorem same_order_iff (a b : List Int) : sameOrder a b = true ↔ a = b := by
  constructor
  · intro h
    simp only [sameOrder, Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at h
    obtain ⟨hl, hz⟩ := h
    apply List.ext_getElem hl
    intro i h1 h2
    have := hz (a[i], b[i]) (List.mem_iff_getElem.mpr ⟨i, by simp; omega, by simp⟩)
    simpa using this
  · rintro rfl
    simp only [sameOrder, beq_self_eq_true, Bool.true_and]
    induction a with
    | nil => rfl
    | cons x xs ih => simp [List.zip_cons_cons, ih]

/-- `GetSharedSourceRangeNaturalAdvance` without clusters and spacing. -/
theorem range_natural_plain (nat : List Rat) (src : List Nat) :
    (src.map fun i => sourceAdvance (fun _ => none) nat i).sum = (src.map fun i => nat.getD i 0).sum := by
  simp [sourceAdvance]

/-- `GetSharedAdjustedLineAdvance` contribution of a cluster continuation: only the extra step
    beyond the cluster advance, clamped at 0. -/
def continuationExtra (step clusterAdvance : Rat) : Rat := max 0 (step - clusterAdvance)

theorem continuation_extra_nonneg (s a : Rat) : 0 ≤ continuationExtra s a ∧ continuationExtra a a = 0 := by
  unfold continuationExtra; constructor <;> grind

/-- `CountSharedRenderedPlacementGroups`: one per successful `TryGetNext…` call (with fuel). -/
def countGroups (next : Nat → Option Nat) : Nat → Nat → Nat
  | 0, _ => 0
  | fuel + 1, s => match next s with | some s' => 1 + countGroups next fuel s' | none => 0

theorem count_groups_le (next : Nat → Option Nat) (fuel s : Nat) : countGroups next fuel s ≤ fuel := by
  induction fuel generalizing s with
  | zero => simp [countGroups]
  | succ n ih =>
    simp only [countGroups]
    cases hn : next s with
    | none => simp
    | some s' => have := ih s'; simp; omega

/-- `CreateSharedLayoutPlacements`. -/
theorem layout_placements_len {P : Type} (ps : List P) (s e : Nat) (h : e ≤ ps.length) :
    ((ps.drop s).take (e - s)).length = e - s := by simp; omega

/-- `SumSharedNaturalAdvances`. -/
def sumNatural (nat : List Rat) (src : List Nat) : Rat := (src.map fun i => nat.getD i 0).sum

theorem sum_natural_append (nat : List Rat) (a b : List Nat) :
    sumNatural nat (a ++ b) = sumNatural nat a + sumNatural nat b := by simp [sumNatural]

/-- `IsSharedRenderedCodepoint`. -/
def rendered (breakWs preserve : Bool) : Bool := !breakWs || preserve

theorem rendered_collapsed_space : rendered true false = false ∧ rendered true true = true ∧ rendered false false = true := by
  decide

/-- `ToSharedLayoutFlow` is injective on the four flows. -/
inductive Flow | hLtr | hRtl | vRl | vLr
  deriving DecidableEq, Repr

def toShared : Flow → Nat | .hLtr => 0 | .hRtl => 1 | .vRl => 2 | .vLr => 3

theorem to_shared_injective (a b : Flow) (h : toShared a = toShared b) : a = b := by
  cases a <;> cases b <;> simp_all [toShared]

/-- `CreateFlattenedUtf16Starts` / `CreateSharedRenderedUtf16Starts`: prefix sums of UTF-16
    lengths, counting only rendered code points in the second. -/
def starts : Nat → List (Nat × Bool) → List Nat
  | acc, [] => [acc]
  | acc, (len, r) :: cs => acc :: starts (if r then acc + len else acc) cs

theorem starts_last (acc : Nat) (cs : List (Nat × Bool)) (h : ∀ c ∈ cs, c.2 = true) :
    (starts acc cs).getLast? = some (acc + (cs.map Prod.fst).sum) := by
  induction cs generalizing acc with
  | nil => simp [starts]
  | cons c cs ih =>
    obtain ⟨len, r⟩ := c
    have hr : r = true := h (len, r) (by simp)
    subst hr
    have := ih (acc + len) (fun x hx => h x (by simp [hx]))
    simp only [starts, ite_true, List.map_cons, List.sum_cons]
    rw [List.getLast?_cons, this]; simp; omega

theorem starts_length (acc : Nat) (cs : List (Nat × Bool)) : (starts acc cs).length = cs.length + 1 := by
  induction cs generalizing acc with
  | nil => rfl
  | cons c cs ih => simp [starts, ih]

/-- `GetSharedLineFinalX` / `GetSharedLineFinalY`: the fallback when there is no placement. -/
def finalPos (lastPlacement : Option Rat) (fallback : Rat) (after : Rat → Rat) : Rat :=
  match lastPlacement with | some p => after p | none => fallback

theorem final_pos_fallback (f : Rat) (g : Rat → Rat) : finalPos none f g = f := rfl

theorem final_pos_y_placement (p f : Rat) (g : Rat → Rat) : finalPos (some p) f g = g p := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part02.cs"
  let g := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part03.cs"
  [ ⟨``same_order_iff, .impl, s, f, "L103-L119", ["property.direction"], "HasSameSourceOrder is list equality."⟩,
    ⟨``steps_last_zero, .impl, s, f, "L121-L147", ["property.letter-spacing"], "Shared step advances have no step after the last unit."⟩,
    ⟨``range_natural_plain, .impl, s, f, "L253-L278", [], "Without clusters the range natural advance sums natural advances."⟩,
    ⟨``continuation_extra_nonneg, .impl, s, f, "L280-L311", [], "Cluster continuations add only non-negative extra spacing."⟩,
    ⟨``cluster_advance_once, .impl, s, f, "L313-L324", [], "A shaped cluster's advance is counted once."⟩,
    ⟨``add_spacing_inside_cluster, .impl, s, f, "L326-L337", ["property.letter-spacing"], "No spacing is added inside a shaped cluster."⟩,
    ⟨``gap_steps_range, .impl, s, f, "L339-L356", ["attribute.textLength"], "textLength gap steps lie inside the range."⟩,
    ⟨``count_groups_le, .impl, s, f, "L504-L516", [], "Rendered placement groups are counted with progress."⟩,
    ⟨``layout_placements_len, .impl, s, g, "L15-L27", [], "CreateSharedLayoutPlacements copies end − start placements."⟩,
    ⟨``sum_natural_append, .impl, s, g, "L29-L42", [], "SumSharedNaturalAdvances is additive."⟩,
    ⟨``rendered_collapsed_space, .impl, s, g, "L44-L48", ["text.WhiteSpace"], "Collapsible break spaces are not rendered unless preserved."⟩,
    ⟨``to_shared_injective, .impl, s, g, "L101-L110", ["property.writing-mode"], "ToSharedLayoutFlow keeps the four flows apart."⟩,
    ⟨``starts_length, .impl, s, g, "L112-L121", [], "UTF-16 starts have one entry per code point plus the end."⟩,
    ⟨``starts_last, .impl, s, g, "L123-L138", [], "The final UTF-16 start is the total rendered length."⟩,
    ⟨``final_pos_fallback, .impl, s, g, "L267-L283", [], "GetSharedLineFinalX falls back without placements."⟩,
    ⟨``final_pos_y_placement, .impl, s, g, "L285-L301", [], "GetSharedLineFinalY moves after the last placement."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLineAdvances
