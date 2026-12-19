import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs — compilation entry points, mutations, references

  * Document/fragment compilation fails cleanly for a missing source, an empty viewport (after the
    document's own size), a re-entered document (reference cycle, SVG 1.1 §5.3.1 circular
    references are errors) or a root that compiles to nothing.
  * Incremental mutation: the root element forces a full rebuild; otherwise only the pruned
    compilation roots containing the element are recompiled, and the result reports how many.
  * Resource kinds and dependency discovery: every referenced element is visited at most once.
  * Element address keys exist only for elements inside the document tree (not the document).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerMutations

/-! ## Compilation entry points -/

inductive Compile | ok | noSource | emptyViewport | reentered | nothingCompiled
  deriving DecidableEq, Repr

/-- `TryCompileNodeTree` / `TryCompileFragment`. -/
def compile (hasSource : Bool) (cullEmpty documentSizeEmpty : Bool) (entered : Bool) (rootCompiled : Bool) : Compile :=
  if !hasSource then .noSource
  else if cullEmpty && documentSizeEmpty then .emptyViewport
  else if !entered then .reentered
  else if !rootCompiled then .nothingCompiled
  else .ok

theorem missing_source_fails (c d e r : Bool) : compile false c d e r = .noSource := rfl

theorem empty_viewport_fails (e r : Bool) : compile true true true e r = .emptyViewport := rfl

theorem document_size_rescues_cull : compile true true false true true = .ok := rfl

theorem cyclic_document_fails (c d r : Bool) (h : (c && d) = false) : compile true c d false r = .reentered := by
  simp [compile, h]

/-- `TryCompileFragment` (public overload): a missing fragment compiles to nothing. -/
theorem missing_fragment_fails (c d e r : Bool) : compile false c d e r ≠ .ok := by simp [compile]

/-- `EstimateInitialAddressKeyCapacity`: 0 without a root; otherwise grows with the first two levels,
    saturating at the cap. -/
def estimate (cap : Nat) (root : Option (Bool × List Nat)) : Nat :=
  match root with
  | none => 0
  | some (isDocument, grandchildCounts) =>
    let start := if isDocument then 0 else 1
    let addCap (c a : Nat) := if a = 0 ∨ cap ≤ c then c else min cap (c + a)
    grandchildCounts.foldl addCap (addCap start grandchildCounts.length)

theorem no_root_no_capacity (cap : Nat) : estimate cap none = 0 := rfl

theorem estimate_bounded (cap : Nat) (d : Bool) (gs : List Nat) (h : 1 ≤ cap) : estimate cap (some (d, gs)) ≤ cap := by
  simp only [estimate]
  have step : ∀ c a, c ≤ cap → (if a = 0 ∨ cap ≤ c then c else min cap (c + a)) ≤ cap := by
    intro c a hc; split <;> omega
  have hs : (if d then 0 else 1) ≤ cap := by split <;> omega
  generalize hinit : (if gs.length = 0 ∨ cap ≤ (if d then 0 else 1) then (if d then 0 else 1)
    else min cap ((if d then 0 else 1) + gs.length)) = init
  have hi : init ≤ cap := by rw [← hinit]; exact step _ _ hs
  clear hinit
  induction gs generalizing init with
  | nil => simpa
  | cons g gs ih => simp only [List.foldl_cons]; exact ih _ (step _ _ hi)

/-! ## Mutations -/

structure Result where
  ok : Bool
  recompiled : Nat
  resources : Nat
  deriving DecidableEq, Repr

/-- `ApplyMutation` outcome: `failAt` is the first root whose recompilation failed. -/
def mutate (hasAddress isRoot : Bool) (roots : Nat) (failAt : Option Nat) (resources : Nat) : Result :=
  if !hasAddress then ⟨true, 0, 0⟩
  else if isRoot then ⟨false, 0, resources⟩
  else if roots = 0 then ⟨true, 0, resources⟩
  else match failAt with
    | some i => if i < roots then ⟨false, i, resources⟩ else ⟨true, roots, resources⟩
    | none => ⟨true, roots, resources⟩

theorem unaddressed_mutation_noop (r : Bool) (n : Nat) (f : Option Nat) (res : Nat) : mutate false r n f res = ⟨true, 0, 0⟩ := rfl

theorem root_mutation_needs_rebuild (n : Nat) (f : Option Nat) (res : Nat) : (mutate true true n f res).ok = false := rfl

theorem mutation_recompiles_each_root (n res : Nat) (h : 0 < n) : mutate true false n none res = ⟨true, n, res⟩ := by
  simp [mutate]; omega

theorem failed_root_reports_progress (n i res : Nat) (h : i < n) : mutate true false n (some i) res = ⟨false, i, res⟩ := by
  simp [mutate, h]; omega

/-- `RequiresRootSceneRebuild`. -/
def rootRebuild (rootElement : Option Nat) (element : Nat) : Bool := rootElement == some element

theorem elementless_root_no_rebuild (e : Nat) : rootRebuild none e = false := rfl

/-! ## Resources and references -/

inductive Kind | clipPath | mask | filter | gradient | pattern | marker | symbol | paintServer | other
  deriving DecidableEq, Repr

/-- `TryGetResourceKind`. -/
def resourceKind (k : Kind) : Option Kind := if k = .other then none else some k

theorem non_resource_unknown : resourceKind .other = none := rfl

theorem gradient_is_resource : resourceKind .gradient = some .gradient := rfl

/-- `VisitReferencedElements` with `Add` / `TryAddSeen`: the three inline slots plus the overflow set
    behave as one seen-set, so a dependency key is visited at most once. -/
def visit : List String → List String → List String
  | [], _ => []
  | k :: ks, seen => if k.isEmpty || seen.contains k then visit ks seen else k :: visit ks (k :: seen)

theorem visited_once (ks seen : List String) (k : String) (h : k ∈ seen) : k ∉ visit ks seen := by
  induction ks generalizing seen with
  | nil => simp [visit]
  | cons x xs ih =>
    simp only [visit]
    split
    · exact ih seen h
    · simp only [List.mem_cons, not_or]
      rename_i hx
      refine ⟨?_, ih (x :: seen) (by simp [h])⟩
      intro e; subst e; simp_all

theorem visit_nodup (ks : List String) : (visit ks []).Nodup := by
  suffices ∀ seen, (visit ks seen).Nodup by exact this []
  intro seen
  induction ks generalizing seen with
  | nil => simp [visit]
  | cons x xs ih =>
    simp only [visit]
    split
    · exact ih seen
    · exact List.nodup_cons.mpr ⟨visited_once xs (x :: seen) x (by simp), ih _⟩

theorem blank_dependency_skipped (ks seen : List String) : visit ("" :: ks) seen = visit ks seen := by
  simp [visit]

theorem fourth_dependency_example : visit ["a", "b", "c", "d", "a", "d"] [] = ["a", "b", "c", "d"] := by decide

/-- `MayReferenceOtherElements`: by element kind (pure-reference kinds) or by referencing properties. -/
inductive Elem | use (hasRef : Bool) | gradient (inherits : Bool) | textPath (inline : Bool) (hasRef : Bool) | visual (refs : Bool) | other
  deriving DecidableEq, Repr

def mayReference : Elem → Bool
  | .use r | .gradient r | .visual r => r
  | .textPath inline r => !inline && r
  | .other => false

theorem inline_text_path_no_reference (r : Bool) : mayReference (.textPath true r) = false := rfl

theorem plain_element_no_reference : mayReference .other = false := rfl

/-- `TryGetElementAddressKey`: documents and detached elements (negative or empty index paths) have none. -/
def addressKey (isDocument : Bool) (indexes : List Int) : Option (List Int) :=
  if isDocument || indexes.isEmpty || indexes.any (· < 0) then none else some indexes

theorem document_has_no_address (is : List Int) : addressKey true is = none := rfl

theorem detached_has_no_address (is : List Int) : addressKey false ((-1) :: is) = none := by
  simp [addressKey]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs"
  [ ⟨``missing_source_fails, .impl, s, f, "L17-L76", [],
      "Compiling without a document fails."⟩,
    ⟨``empty_viewport_fails, .impl, s, f, "L17-L76", ["coords.ViewportSpace"],
      "A document without a viewport compiles to nothing."⟩,
    ⟨``document_size_rescues_cull, .impl, s, f, "L17-L76", ["coords.ViewportSpace"],
      "An empty cull rect falls back to the document size."⟩,
    ⟨``cyclic_document_fails, .impl, s, f, "L150-L203", ["struct.UseElement"],
      "Re-entering a document being compiled fails (reference cycle)."⟩,
    ⟨``missing_fragment_fails, .impl, s, f, "L78-L101", [],
      "Compiling a missing fragment fails."⟩,
    ⟨``no_root_no_capacity, .perf, s, f, "L119-L135", [],
      "Without a root no address keys are reserved."⟩,
    ⟨``estimate_bounded, .memory, s, f, "L119-L135", [],
      "The initial address-key capacity is bounded by the cap."⟩,
    ⟨``unaddressed_mutation_noop, .impl, s, f, "L205-L275", [],
      "Mutating an element outside the tree changes nothing."⟩,
    ⟨``root_mutation_needs_rebuild, .impl, s, f, "L205-L275", [],
      "Mutating the root element requires a full rebuild."⟩,
    ⟨``mutation_recompiles_each_root, .perf, s, f, "L205-L275", [],
      "A mutation recompiles exactly its pruned compilation roots."⟩,
    ⟨``failed_root_reports_progress, .impl, s, f, "L205-L275", [],
      "A failed recompilation reports how many roots succeeded."⟩,
    ⟨``elementless_root_no_rebuild, .impl, s, f, "L277-L285", [],
      "A root without an element never forces a rebuild."⟩,
    ⟨``non_resource_unknown, .impl, s, f, "L287-L303", [],
      "Non-resource elements have no resource kind."⟩,
    ⟨``gradient_is_resource, .impl, s, f, "L287-L303", ["pservers.Introduction"],
      "Gradients are resources."⟩,
    ⟨``visit_nodup, .perf, s, f, "L331-L483", [],
      "Each referenced element is visited at most once."⟩,
    ⟨``fourth_dependency_example, .impl, s, f, "L331-L483", [],
      "Deduplication also holds past the three inline slots."⟩,
    ⟨``blank_dependency_skipped, .impl, s, f, "L344-L363", [],
      "Dependencies without an address key are skipped."⟩,
    ⟨``visited_once, .impl, s, f, "L365-L412", [],
      "An already seen dependency key is not visited again."⟩,
    ⟨``inline_text_path_no_reference, .impl, s, f, "L495-L532", ["text.TextPathElement"],
      "A textPath with inline path data references nothing."⟩,
    ⟨``plain_element_no_reference, .impl, s, f, "L495-L532", [],
      "Elements without references are not dependency sources."⟩,
    ⟨``document_has_no_address, .impl, s, f, "L534-L556", [],
      "The document itself has no element address key."⟩,
    ⟨``detached_has_no_address, .impl, s, f, "L534-L556", [],
      "Detached elements have no address key."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerMutations
