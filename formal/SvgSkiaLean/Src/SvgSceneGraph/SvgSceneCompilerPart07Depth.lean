import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part07.cs — quantified laws

  Marker children, marker/clip declaration scans, conditional features, direct visual elements
  and default hit-test targets.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart07Depth

/-- `HasMarkerVisualChildren` over "is a visual element" flags of the children. -/
def hasMarkerVisualChildren : List Bool → Bool
  | [] => false
  | v :: vs => if v then true else hasMarkerVisualChildren vs

theorem has_marker_visual_children_iff (children : List Bool) :
    hasMarkerVisualChildren children = true ↔ true ∈ children := by
  induction children with
  | nil => simp [hasMarkerVisualChildren]
  | cons v vs ih => cases v <;> simp [hasMarkerVisualChildren, ih]

/-- `GetComputedMarkerReferenceUri`. -/
def computedMarkerReferenceUri {U : Type} (create : String → Option U) (raw : Option String) : Option U :=
  match raw with
  | some r => create r
  | none => none

theorem computed_marker_reference_uri_source {U : Type} (create : String → Option U)
    (raw : Option String) (u : U) :
    computedMarkerReferenceUri create raw = some u ↔ ∃ r, raw = some r ∧ create r = some u := by
  cases raw <;> simp [computedMarkerReferenceUri]

/-- Element subtrees; `null` stands for a null child slot. -/
inductive Tree | null | node (candidate : Bool) (children : List Tree)

mutual
/-- `SubtreeMayContainMarkerReferenceDeclarations` (depth-first, stops at the first candidate). -/
def mayContain : Tree → Bool
  | .null => false
  | .node c ch => c || mayContainList ch
def mayContainList : List Tree → Bool
  | [] => false
  | t :: ts => mayContain t || mayContainList ts
end

mutual
/-- Number of candidate elements in a subtree. -/
def candidates : Tree → Nat
  | .null => 0
  | .node c ch => (if c then 1 else 0) + candidatesList ch
def candidatesList : List Tree → Nat
  | [] => 0
  | t :: ts => candidates t + candidatesList ts
end

mutual
theorem may_contain_iff_candidate : (t : Tree) → (mayContain t = true ↔ 0 < candidates t)
  | .null => by simp [mayContain, candidates]
  | .node c ch => by
    have := may_contain_list_iff ch
    cases c <;> simp [mayContain, candidates, this] <;> omega
theorem may_contain_list_iff : (ts : List Tree) → (mayContainList ts = true ↔ 0 < candidatesList ts)
  | [] => by simp [mayContainList, candidatesList]
  | t :: ts => by
    have h1 := may_contain_iff_candidate t
    have h2 := may_contain_list_iff ts
    simp only [mayContainList, candidatesList, Bool.or_eq_true, h1, h2]
    omega
end

/-- The scan answers `true` exactly when the subtree (root, descendants, skipping null slots)
    holds at least one marker declaration candidate; a missing element has none. -/
theorem subtree_may_contain_marker_refs (t : Option Tree) :
    (match t with | some t => mayContain t | none => false) = true ↔
      ∃ u, t = some u ∧ 0 < candidates u := by
  cases t with
  | none => simp
  | some u => simp [may_contain_iff_candidate]

def isBlank (s : String) : Bool := s.all Char.isWhitespace

/-- `HasOwnClipPathDeclarationCandidate`. -/
def hasOwnClipPathCandidate (style attr : Option String) : Bool :=
  (match style with | some s => !isBlank s | none => false) ||
  (match attr with | some a => !isBlank a | none => false)

theorem has_own_clip_path_candidate_iff (style attr : Option String) :
    hasOwnClipPathCandidate style attr = true ↔
      (∃ s, style = some s ∧ isBlank s = false) ∨ (∃ a, attr = some a ∧ isBlank a = false) := by
  cases style <;> cases attr <;> simp [hasOwnClipPathCandidate]

/-- `HasFeatures`: with no active (non-ignored) feature flags every element passes. -/
def hasFeatures (filterIgnored : Nat → Nat) (activeFlags : Nat) (passes : Bool) : Bool :=
  filterIgnored activeFlags == 0 || passes

theorem has_features_gate (filterIgnored : Nat → Nat) (activeFlags : Nat) (passes : Bool) :
    (filterIgnored activeFlags = 0 → hasFeatures filterIgnored activeFlags passes = true) ∧
    (filterIgnored activeFlags ≠ 0 → hasFeatures filterIgnored activeFlags passes = passes) := by
  constructor
  · intro h; simp [hasFeatures, h]
  · intro h; simp [hasFeatures, h]

inductive ElementKind | path | rect | circle | ellipse | line | polyline | polygon | text | use | group | other
  deriving DecidableEq

/-- `TryGetDirectVisualElement`: only basic shapes and paths compile directly. -/
def directVisual (k : ElementKind) : Bool :=
  match k with
  | .path | .rect | .circle | .ellipse | .line | .polyline | .polygon => true
  | _ => false

theorem direct_visual_basic_shapes (k : ElementKind) :
    directVisual k = true ↔
      k ∈ [.path, .rect, .circle, .ellipse, .line, .polyline, .polygon] := by
  cases k <;> simp [directVisual]

inductive NodeKind
  | unknown | fragment | group | anchor | use | switch | image | text | marker | path | shape | mask | container
  deriving DecidableEq

/-- `GetDefaultHitTestTargetElement` (`visualHint` is `HasLocalVisuals || HitTestPath != null ||
    SupportsFillHitTest || SupportsStrokeHitTest`). -/
def defaultHitTestTarget {E : Type} (k : NodeKind) (visualHint : Bool) (e : Option E) : Option E :=
  match e with
  | none => none
  | some el =>
    match k with
    | .path | .shape | .text | .image | .use => some el
    | .fragment | .group | .anchor | .switch | .marker | .mask | .container => none
    | .unknown => if visualHint then some el else none

theorem default_hit_test_target_cases {E : Type} (k : NodeKind) (hint : Bool) (e : Option E) :
    (∀ x, defaultHitTestTarget k hint e = some x → e = some x) ∧
    (k ∈ [.path, .shape, .text, .image, .use] → defaultHitTestTarget k hint e = e) ∧
    (k ∈ [.fragment, .group, .anchor, .switch, .marker, .mask, .container] →
      defaultHitTestTarget k hint e = none) ∧
    (k = .unknown → (defaultHitTestTarget k hint e = e ↔ hint = true ∨ e = none)) := by
  cases e with
  | none => cases k <;> simp [defaultHitTestTarget]
  | some el => cases k <;> cases hint <;> simp [defaultHitTestTarget]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part07"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part07.cs"
  [ ⟨``has_marker_visual_children_iff, .impl, s, f, "L17-L28", [], "A marker has visual children exactly when some child is a visual element."⟩,
    ⟨``computed_marker_reference_uri_source, .impl, s, f, "L103-L108", [], "A computed marker URI comes only from a present computed property value."⟩,
    ⟨``subtree_may_contain_marker_refs, .impl, s, f, "L117-L157", [], "The marker-reference scan is true exactly when some subtree element is a candidate."⟩,
    ⟨``has_own_clip_path_candidate_iff, .impl, s, f, "L190-L194", [], "An element is a clip-path candidate when its style or attribute value is non-blank."⟩,
    ⟨``has_features_gate, .impl, s, f, "L280-L290", [], "Without active feature flags every element passes conditional processing."⟩,
    ⟨``direct_visual_basic_shapes, .impl, s, f, "L416-L431", [], "Only paths and basic shapes are direct visual elements."⟩,
    ⟨``default_hit_test_target_cases, .impl, s, f, "L547-L572", [], "Drawable nodes hit-test their element, containers never do, unknown nodes only with visuals."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart07Depth
