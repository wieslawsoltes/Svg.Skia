import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneDocument.Part01.cs — quantified laws

  On-demand compilation roots by address prefix, root collection along parent chains, and the
  compilation-root stack discipline of dependency registration.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentPart01Depth

/-- `TryGetOnDemandSubtreeCompilationRoots` with the address key as its segments in reverse
    (last segment first), so `Substring(0, LastIndexOf('/'))` is `tail`. -/
def onDemandRoots {N : Type} (index : List String → Option N) (roots : N → Nat) : List String → Bool
  | [] => false
  | s :: rest =>
    match index (s :: rest) with
    | some n => decide (0 < roots n)
    | none => onDemandRoots index roots rest

/-- Success means some non-empty ancestor-or-self address is indexed and yields roots; the
    nearest indexed address decides, even when an ancestor would also have roots. -/
theorem on_demand_roots_nearest {N : Type} (index : List String → Option N) (roots : N → Nat)
    (key : List String) :
    (onDemandRoots index roots key = true →
      ∃ p, p <:+ key ∧ p ≠ [] ∧ ∃ n, index p = some n ∧ 0 < roots n) ∧
    (∀ n, key ≠ [] → index key = some n → onDemandRoots index roots key = decide (0 < roots n)) := by
  constructor
  · induction key with
    | nil => simp [onDemandRoots]
    | cons s rest ih =>
      intro h
      simp only [onDemandRoots] at h
      split at h
      · rename_i n hn
        exact ⟨s :: rest, List.suffix_refl _, by simp, n, hn, by simpa using h⟩
      · obtain ⟨p, hp, hne, n, hn, hr⟩ := ih h
        exact ⟨p, hp.trans (List.suffix_cons s rest), hne, n, hn, hr⟩
  · intro n hk hn
    cases key with
    | nil => exact absurd rfl hk
    | cons s rest => simp [onDemandRoots, hn]

/-- `AddOnDemandSubtreeCompilationRoots`: each node's chain is `(isBoundary, rootKey)` from the
    node up to the root; boundary keys that are not blank are collected. -/
def collectRoots (chains : List (List (Bool × String))) : List String :=
  chains.flatMap (fun chain => (chain.filter (fun e => e.1 && !e.2.isEmpty)).map (·.2))

theorem collect_roots_iff (chains : List (List (Bool × String))) (k : String) :
    k ∈ collectRoots chains ↔ k ≠ "" ∧ ∃ chain ∈ chains, (true, k) ∈ chain := by
  simp only [collectRoots, List.mem_flatMap, List.mem_map, List.mem_filter, Bool.and_eq_true,
    Bool.not_eq_true', String.isEmpty_eq_false_iff]
  constructor
  · rintro ⟨chain, hc, ⟨b, k'⟩, ⟨hm, hb, hne⟩, rfl⟩
    simp only at hb hne
    subst hb
    exact ⟨hne, chain, hc, hm⟩
  · rintro ⟨hne, chain, hc, hm⟩
    exact ⟨chain, hc, (true, k), ⟨hm, rfl, hne⟩, rfl⟩

/-- Scene nodes for dependency registration (the mask node is the first child here). -/
inductive DNode | mk (rootKey : Option String) (addr : Option String) (refs : List String) (children : List DNode)

mutual
/-- `RegisterNodeDependencies`: `(registrations (dependency, root key), active stack after)`. -/
def register (active : List String) : DNode → List (String × String) × List String
  | .mk rk addr refs ch =>
    let active1 := match rk with | some k => active ++ [k] | none => active
    let own := (match addr with | some a => active1.map (a, ·) | none => []) ++
      refs.flatMap (fun r => active1.map (r, ·))
    let sub := registerList active1 ch
    (own ++ sub.1, match rk with | some _ => sub.2.dropLast | none => sub.2)
def registerList (active : List String) : List DNode → List (String × String) × List String
  | [] => ([], active)
  | n :: ns =>
    let r := register active n
    let rs := registerList r.2 ns
    (r.1 ++ rs.1, rs.2)
end

mutual
theorem register_restores_stack : (active : List String) → (n : DNode) → (register active n).2 = active
  | active, .mk rk addr refs ch => by
    have h := register_list_restores_stack (match rk with | some k => active ++ [k] | none => active) ch
    cases rk <;> simp_all [register]
theorem register_list_restores_stack : (active : List String) → (ns : List DNode) → (registerList active ns).2 = active
  | active, [] => rfl
  | active, n :: ns => by
    have h1 := register_restores_stack active n
    have h2 := register_list_restores_stack (register active n).2 ns
    simp only [registerList]
    rw [h2, h1]
end

/-- Registering a subtree always leaves the compilation-root stack as it found it (a pushed
    boundary key is popped again), and a node without active roots registers nothing itself. -/
theorem register_node_dependencies_stack (active : List String) (n : DNode) :
    (register active n).2 = active ∧
    (∀ addr refs ch, active = [] → n = .mk none addr refs ch →
      (register active n).1 = (registerList [] ch).1) := by
  refine ⟨register_restores_stack active n, ?_⟩
  rintro addr refs ch rfl rfl
  cases addr <;> simp [register]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneDocument.Part01"
  let f := "src/Svg.SceneGraph/SvgSceneDocument.Part01.cs"
  [ ⟨``on_demand_roots_nearest, .impl, s, f, "L276-L299", [], "On-demand roots come from the nearest indexed ancestor-or-self address."⟩,
    ⟨``collect_roots_iff, .impl, s, f, "L301-L314", [], "Collected roots are exactly the non-blank boundary keys on the nodes' parent chains."⟩,
    ⟨``register_node_dependencies_stack, .impl, s, f, "L504-L569", [], "Dependency registration restores the compilation-root stack and registers nothing without roots."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentPart01Depth
