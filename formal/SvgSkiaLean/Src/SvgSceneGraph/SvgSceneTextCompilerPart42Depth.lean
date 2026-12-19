import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs — quantified laws

  Fixed `textLength` owners of codepoints and gaps inside one owner.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart42Depth

/-- The inner walk of `GetFixedTextLengthDescendants`: from the codepoint's style source up to
    (excluding) the length source, remember the last element with its own `textLength`. -/
def outermost {E : Type} : List (E × Bool) → Option E → Option E
  | [], acc => acc
  | (e, has) :: rest, acc => outermost rest (if has then some e else acc)

theorem outermost_last {E : Type} (chain : List (E × Bool)) (acc : Option E) :
    outermost chain acc = match (chain.filter (·.2)).getLast? with
      | some p => some p.1
      | none => acc := by
  induction chain generalizing acc with
  | nil => simp [outermost]
  | cons p rest ih =>
    obtain ⟨e, has⟩ := p
    simp only [outermost, ih]
    cases h : (rest.filter (·.2)).getLast? with
    | some q =>
      cases has <;> simp [List.getLast?_cons, h]
    | none =>
      have : rest.filter (·.2) = [] := by simpa using h
      cases has <;> simp [this]

/-- `GetFixedTextLengthDescendants`: owners per codepoint in the range, `none` when none has an
    owner (no array is allocated). -/
def fixedOwners {E : Type} (chains : List (List (E × Bool))) : Option (List (Option E)) :=
  let owners := chains.map (fun c => outermost c none)
  if owners.all Option.isNone then none else some owners

/-- Each codepoint's owner is the outermost element below the length source that has its own
    `textLength`; no array exists when no codepoint has an owner. -/
theorem fixed_owners_outermost {E : Type} (chains : List (List (E × Bool))) :
    (fixedOwners chains = none ↔ ∀ c ∈ chains, ∀ p ∈ c, p.2 = false) ∧
    (∀ os, fixedOwners chains = some os → os.length = chains.length ∧
      ∀ i (hi : i < chains.length), os[i]? = some (((chains[i].filter (·.2)).getLast?).map (·.1))) := by
  have key : ∀ c : List (E × Bool), (outermost c none).isNone = true ↔ ∀ p ∈ c, p.2 = false := by
    intro c
    rw [outermost_last]
    cases h : (c.filter (·.2)).getLast? with
    | some q =>
      simp only [Option.isNone_some, Bool.false_eq_true, false_iff, Classical.not_forall]
      have hm := List.mem_of_getLast? h
      simp only [List.mem_filter] at hm
      exact ⟨q, hm.1, by simp [hm.2]⟩
    | none =>
      have : c.filter (·.2) = [] := by simpa using h
      simp only [Option.isNone_none, true_iff]
      intro p hp
      have := List.filter_eq_nil_iff.mp this p hp
      simpa using this
  constructor
  · unfold fixedOwners
    simp only
    split
    · rename_i h
      simp only [List.all_eq_true, List.mem_map, forall_exists_index, and_imp, forall_apply_eq_imp_iff₂] at h
      simp only [true_iff]
      intro c hc; exact (key c).mp (h c hc)
    · rename_i h
      simp only [reduceCtorEq, false_iff]
      intro hall
      apply h
      simp only [List.all_eq_true, List.mem_map, forall_exists_index, and_imp, forall_apply_eq_imp_iff₂]
      intro c hc; exact (key c).mpr (hall c hc)
  · intro os h
    unfold fixedOwners at h
    simp only at h
    split at h
    · simp at h
    · simp only [Option.some.injEq] at h
      subst h
      refine ⟨by simp, fun i hi => ?_⟩
      simp only [List.getElem?_map, List.getElem?_eq_getElem hi, Option.map_some, outermost_last]
      cases (chains[i].filter (·.2)).getLast? <;> rfl

/-- `IsFixedTextLengthGap`: both codepoints around the step have the same fixed owner. -/
def isFixedGap {E : Type} [DecidableEq E] (owners : Option (List (Option E))) (start step : Nat) : Bool :=
  match owners with
  | none => false
  | some os =>
    let left := step - start
    match os[left]?, os[left + 1]? with
    | some (some a), some (some b) => a = b
    | _, _ => false

theorem is_fixed_gap_iff {E : Type} [DecidableEq E] (owners : Option (List (Option E))) (start step : Nat) :
    isFixedGap owners start step = true ↔
      ∃ os o, owners = some os ∧ os[step - start]? = some (some o) ∧ os[step - start + 1]? = some (some o) := by
  cases owners with
  | none => simp [isFixedGap]
  | some os =>
    simp only [isFixedGap]
    constructor
    · intro h
      split at h
      · rename_i a b ha hb
        simp only [decide_eq_true_eq] at h
        subst h
        exact ⟨os, a, rfl, ha, hb⟩
      · simp at h
    · rintro ⟨os', o, h1, h2, h3⟩
      simp only [Option.some.injEq] at h1
      subst h1
      simp [h2, h3]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part42"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs"
  [ ⟨``fixed_owners_outermost, .impl, s, f, "L544-L571", [], "Fixed textLength owners are the outermost own-textLength ancestors; none means no owners."⟩,
    ⟨``is_fixed_gap_iff, .impl, s, f, "L573-L585", [], "A fixed textLength gap lies between two codepoints with the same owner."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart42Depth
