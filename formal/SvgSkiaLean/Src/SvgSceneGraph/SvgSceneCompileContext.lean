import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.cs (+ Part09 `CompileMaskNode`) — the compile context

  * Active-document tracking (`TryEnter`/`Exit`/`IsActive` with the single-slot + set
    representation): a document already being compiled cannot be entered again, which cuts
    cross-document reference cycles (SVG 1.1 §5.3.1); exiting makes it enterable again.
  * Scoped state (`PushMarkerReferenceDeclarationScope`, fragment viewport overrides) is restored on
    dispose.
  * Caches (references, solid fill paints, marker-declaration scans) return the first computed value.
  * Public entry points reject null arguments; masks (§14.4) without a region produce no node, and
    `maskContentUnits="objectBoundingBox"` content uses the unit square as its viewport.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompileContext

/-! ## Active documents -/

/-- `TryEnterDocumentKey`: set insertion (the inline slot is an optimisation of the same set). -/
def enter (active : List String) (k : String) : Option (List String) := if k ∈ active then none else some (k :: active)

/-- `ExitDocumentKey`. -/
def exit (active : List String) (k : String) : List String := active.erase k

/-- `IsActive`. -/
def isActive (active : List String) (k : Option String) : Bool := match k with | some k => active.contains k | none => false

theorem reentry_rejected (a a' : List String) (k : String) (h : enter a k = some a') : enter a' k = none := by
  unfold enter at h; split at h
  · simp at h
  · simp at h; subst h; simp [enter]

theorem exit_allows_reentry (k : String) : (enter [] k).bind (fun a => enter (exit a k) k) = some [k] := by
  simp [enter, exit]

theorem entered_is_active (a a' : List String) (k : String) (h : enter a k = some a') : isActive a' (some k) = true := by
  unfold enter at h; split at h
  · simp at h
  · simp at h; subst h; simp [isActive]

theorem keyless_document_inactive (a : List String) : isActive a none = false := rfl

/-- `TryEnter` / `Exit`: per-document marker/feature state is saved on a stack and restored. -/
def pushState {S : Type} (stack : List S) (current : S) (fresh : S) : S × List S := (fresh, current :: stack)

def popState {S : Type} (dflt : S) (stack : List S) : S × List S :=
  match stack with | s :: rest => (s, rest) | [] => (dflt, [])

theorem enter_exit_restores {S : Type} (stack : List S) (cur fresh dflt : S) :
    popState dflt (pushState stack cur fresh).2 = (cur, stack) := rfl

theorem exit_without_enter_resets {S : Type} (dflt : S) : popState dflt ([] : List S) = (dflt, []) := rfl

/-! ## Scopes -/

/-- `PushMarkerReferenceDeclarationScope`: the candidate flag is sticky inside the scope and the
    document flag only grows; disposing restores the previous candidate. -/
def pushMarker (previousCandidate ownFlag documentFlag : Bool) : Bool × Bool × Bool :=
  let own := !previousCandidate && ownFlag
  (previousCandidate || own, documentFlag || own, previousCandidate)

theorem marker_scope_document_flag_monotone (p o d : Bool) (h : d = true) : (pushMarker p o d).2.1 = true := by
  simp [pushMarker, h]

theorem marker_scope_restores (p o d : Bool) : (pushMarker p o d).2.2 = p := rfl

/-- `TryGetFragmentViewportSizeOverride` and its scope: lookups see the innermost override, and
    disposing restores the previous one (or removes it). -/
def withOverride {K V : Type} [DecidableEq K] (m : K → Option V) (k : K) (v : V) : K → Option V :=
  fun k' => if k' = k then some v else m k'

def restoreOverride {K V : Type} [DecidableEq K] (m : K → Option V) (k : K) (previous : Option V) : K → Option V :=
  fun k' => if k' = k then previous else m k'

theorem override_visible {K V : Type} [DecidableEq K] (m : K → Option V) (k : K) (v : V) : withOverride m k v k = some v := by
  simp [withOverride]

theorem override_scope_restores {K V : Type} [DecidableEq K] (m : K → Option V) (k : K) (v : V) :
    restoreOverride (withOverride m k v) k (m k) = m := by
  funext k'; by_cases h : k' = k <;> simp [restoreOverride, withOverride, h]

theorem no_overrides_none {K V : Type} (k : K) : (fun _ => (none : Option V)) k = none := rfl

/-! ## Caches and resource keys -/

/-- `ResolveReference<T>` / `TryGetCachedSolidFillPaint` / `MayContainMarkerReferenceDeclarations`:
    a memoised lookup returns the cached value after the first computation. -/
def memo {K V : Type} [DecidableEq K] (cache : List (K × V)) (k : K) (compute : K → V) : V × List (K × V) :=
  match cache.lookup k with
  | some v => (v, cache)
  | none => let v := compute k; (v, (k, v) :: cache)

theorem memo_stable {K V : Type} [DecidableEq K] (c : List (K × V)) (k : K) (f g : K → V) :
    (memo (memo c k f).2 k g).1 = (memo c k f).1 := by
  unfold memo; cases h : c.lookup k <;> simp [h, List.lookup]

/-- A memoised lookup never recomputes a cached key (solid fill paints, marker scans). -/
theorem memo_cached_hit {K V : Type} [DecidableEq K] (c : List (K × V)) (k : K) (v : V) (f : K → V)
    (h : c.lookup k = some v) : memo c k f = (v, c) := by
  simp [memo, h]

/-- `GetResourceKey<T>` / `GetClipResourceKey`: a key only for resolved, conditionally included
    targets on clip-applicable elements. -/
def resourceKey (applicable : Bool) (resolved : Option Nat) (passes : Bool) (key : Nat → String) : Option String :=
  if !applicable then none else match resolved with | some e => if passes then some (key e) else none | none => none

theorem inapplicable_no_clip_key (r : Option Nat) (p : Bool) (k : Nat → String) : resourceKey false r p k = none := rfl

theorem excluded_target_no_key (e : Nat) (k : Nat → String) : resourceKey true (some e) false k = none := rfl

/-! ## Entry points -/

/-- `TryMeasureTextBounds`: null text or asset loader is an argument error. -/
def measureGuard (hasText hasLoader : Bool) : Except String Unit :=
  if !hasText then .error "svgTextBase" else if !hasLoader then .error "assetLoader" else .ok ()

theorem null_text_rejected (l : Bool) : measureGuard false l = .error "svgTextBase" := rfl

/-- `TryCompile` / `TryCompileNodeTree` (public): a missing document compiles to nothing. -/
def publicCompile (hasDocument treeCompiled : Bool) : Bool := hasDocument && treeCompiled

theorem null_document_not_compiled (t : Bool) : publicCompile false t = false := rfl

theorem failed_tree_not_compiled (d : Bool) : publicCompile d false = false := by cases d <;> rfl

/-! ## Masks -/

/-- `CompileMaskNode`: no region, no node; the content viewport by `maskContentUnits`. -/
inductive Units | userSpaceOnUse | objectBoundingBox
  deriving DecidableEq, Repr

def maskContentViewport (u : Units) (compilation target : Int × Int × Int × Int) (compilationEmpty : Bool) : Int × Int × Int × Int :=
  match u with
  | .objectBoundingBox => (0, 0, 1, 1)
  | .userSpaceOnUse => if compilationEmpty then target else compilation

theorem bbox_mask_unit_square (c t : Int × Int × Int × Int) (e : Bool) : maskContentViewport .objectBoundingBox c t e = (0, 0, 1, 1) := rfl

theorem user_space_mask_viewport (c t : Int × Int × Int × Int) : maskContentViewport .userSpaceOnUse c t false = c := rfl

def maskNode (region : Option (Int × Int × Int × Int)) : Bool := region.isSome

theorem no_region_no_mask_node : maskNode none = false := rfl

theorem exit_removes_key (k : String) : exit [k] k = [] := by simp [exit]

theorem marker_scan_cached {V : Type} (c : List (Nat × V)) (doc : Nat) (v : V) (scan : Nat → V)
    (h : c.lookup doc = some v) : (memo c doc scan).1 = v := by
  simp [memo, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.cs"
  [ ⟨``exit_removes_key, .impl, s, f, "L229-L241", [],
      "Exiting removes the document key."⟩,
    ⟨``marker_scan_cached, .perf, s, f, "L326-L343", [],
      "Marker-declaration scans are cached per document."⟩,
    ⟨``marker_scope_document_flag_monotone, .impl, s, f, "L102-L110", [],
      "Marker declaration detection only grows within a document."⟩,
    ⟨``marker_scope_restores, .impl, s, f, "L476-L482", [],
      "Leaving a marker scope restores the previous candidate flag."⟩,
    ⟨``no_overrides_none, .impl, s, f, "L112-L121", [],
      "Without overrides a fragment has no viewport override."⟩,
    ⟨``override_visible, .impl, s, f, "L112-L121", [],
      "An active override is visible to lookups."⟩,
    ⟨``override_scope_restores, .impl, s, f, "L450-L460", [],
      "Disposing an override scope restores the previous override."⟩,
    ⟨``reentry_rejected, .impl, s, f, "L123-L153", ["struct.UseElement"],
      "A document being compiled cannot be entered again."⟩,
    ⟨``enter_exit_restores, .impl, s, f, "L168-L200", [],
      "Exiting a document restores the enclosing document's state."⟩,
    ⟨``exit_without_enter_resets, .impl, s, f, "L168-L200", [],
      "Exiting the outermost document resets the state."⟩,
    ⟨``entered_is_active, .impl, s, f, "L155-L166", [],
      "An entered document is active."⟩,
    ⟨``keyless_document_inactive, .impl, s, f, "L155-L166", [],
      "A document without a key is never active."⟩,
    ⟨``exit_allows_reentry, .impl, s, f, "L202-L227", [],
      "A document can be entered again after exiting."⟩,
    ⟨``inapplicable_no_clip_key, .impl, s, f, "L253-L262", ["masking.EstablishingANewClippingPath"],
      "Elements clip paths do not apply to have no clip key."⟩,
    ⟨``excluded_target_no_key, .impl, s, f, "L270-L278", ["struct.ConditionalProcessing"],
      "Conditionally excluded resources have no key."⟩,
    ⟨``memo_stable, .perf, s, f, "L280-L301", [],
      "Reference resolution is cached per owner and URI."⟩,
    ⟨``memo_cached_hit, .perf, s, f, "L303-L324", [],
      "Solid fill paints are cached per key."⟩,
    ⟨``null_text_rejected, .impl, s, f, "L503-L522", [],
      "Measuring text without a text element is an argument error."⟩,
    ⟨``null_document_not_compiled, .impl, s, f, "L524-L565", [],
      "Compiling without a document fails."⟩,
    ⟨``failed_tree_not_compiled, .impl, s, f, "L567-L592", [],
      "A node tree that fails to compile yields no scene."⟩,
    ⟨``bbox_mask_unit_square, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part09.cs", "L31-L123", ["attribute.maskContentUnits"],
      "objectBoundingBox mask content uses the unit square."⟩,
    ⟨``user_space_mask_viewport, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part09.cs", "L31-L123", ["attribute.maskContentUnits"],
      "userSpaceOnUse mask content uses the compilation viewport."⟩,
    ⟨``no_region_no_mask_node, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part09.cs", "L31-L123", ["element.mask"],
      "A mask without a region produces no node."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompileContext
