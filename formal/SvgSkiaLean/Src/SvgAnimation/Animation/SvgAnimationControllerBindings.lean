import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part02.cs — bindings, dependencies, pruning

  * Binding discovery: an animation binds only with a resolved target and attribute name
    (`animateMotion` and unnamed `animateTransform` animate `transform`), namespaced names are
    canonicalised to `xlink:`/`xml:` by the nearest namespace declaration (SVG 1.1 §19.2.5);
    `animateColor` of inherited paint colours inside `<defs>` paint servers is skipped.
  * Evaluation order: `color` animations first (they feed `currentColor`), otherwise document order.
  * Lookups keep the first binding per key; event keys exist only for pointer events and access keys.
  * `begin`/`end` parsing: an absent `begin` means `0` (SMIL 3 §5.4.3), tokens are tried as clock,
    wallclock, accessKey, then event values; unparsable tokens are dropped.
  * Event-instance pruning keeps only times that still matter (a future instance or the current
    interval's source), bounding memory for long-running interactive documents.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerBindings

/-! ## Binding discovery -/

inductive Anim | motion | transform (attr : Option String) | attribute (attr : Option String) | other
  deriving DecidableEq, Repr

/-- `ResolveAttributeName` (namespacing applied separately). -/
def attributeName : Anim → Option String
  | .motion => some "transform"
  | .transform none => some "transform"
  | .transform (some a) => some a
  | .attribute a => a
  | .other => none

theorem motion_animates_transform : attributeName .motion = some "transform" := rfl

theorem unnamed_transform_animates_transform : attributeName (.transform none) = some "transform" := rfl

/-- `ResolveNamespacedAnimationAttributeName`: `p:local` with `p` bound to XLink/XML becomes
    `xlink:local` / `xml:local`; other names are kept. -/
inductive Ns | xlink | xml | other | unbound
  deriving DecidableEq, Repr

def canonicalName (pfx : Option String) (local_ : String) (ns : Ns) (original : String) : String :=
  match pfx with
  | none => original
  | some _ => match ns with | .xlink => "xlink:" ++ local_ | .xml => "xml:" ++ local_ | _ => original

theorem custom_prefix_xlink (p l o : String) : canonicalName (some p) l .xlink o = "xlink:" ++ l := rfl

theorem unprefixed_kept (l o : String) (n : Ns) : canonicalName none l n o = o := rfl

/-- `TryResolveNamespace`: the nearest declaration wins, then the document's. -/
def resolveNamespace (chain : List (Option String)) (document : Option String) : Option String :=
  (chain.findSome? id) <|> document

theorem nearest_namespace_wins (n : String) (rest : List (Option String)) (d : Option String) :
    resolveNamespace (some n :: rest) d = some n := rfl

theorem document_namespace_fallback (d : Option String) : resolveNamespace [] d = d := by
  simp [resolveNamespace]

/-- `DiscoverBindings` / `ShouldIgnorePaintServerDefinitionAnimateColorBinding`. -/
def binds (targetResolved : Bool) (attr : Option String) (isAnimateColor inheritedPaintAttr insideDefs subtreeHasPaintServer : Bool) : Bool :=
  targetResolved && attr.isSome && !(isAnimateColor && inheritedPaintAttr && insideDefs && subtreeHasPaintServer)

theorem unresolved_target_unbound (a : Option String) (c i d p : Bool) : binds false a c i d p = false := rfl

theorem defs_gradient_color_skipped (a : String) : binds true (some a) true true true true = false := rfl

theorem regular_animate_color_bound (a : String) (p : Bool) : binds true (some a) true true false p = true := by
  cases p <;> rfl

/-- `IsInsideDefinitions` / `SubtreeContainsPaintServer` are `any` over ancestors / descendants. -/
def insideDefs (ancestorsAreDefs : List Bool) : Bool := ancestorsAreDefs.any id

theorem root_not_inside_defs : insideDefs [] = false := rfl

/-- `SubtreeContainsPaintServer` over the pre-order flags of the subtree (root first). -/
def subtreeHasPaintServer (preorder : List Bool) : Bool := preorder.any id

theorem paint_server_root_found (rest : List Bool) : subtreeHasPaintServer (true :: rest) = true := rfl

theorem no_paint_server_found (n : Nat) : subtreeHasPaintServer (List.replicate n false) = false := by
  simp [subtreeHasPaintServer]

/-- `HasExplicitAnimationBaseAttribute` / `IsHrefAnimationAttribute`. -/
def isHref (a : String) : Bool := a == "href" || a == "xlink:href"

def explicitBase (declared : Bool) (attr : String) (hasBase : Bool) : Bool := declared || (isHref attr && hasBase)

theorem declared_is_explicit (a : String) (b : Bool) : explicitBase true a b = true := rfl

theorem href_base_explicit : explicitBase false "xlink:href" true = true := rfl

/-! ## Evaluation order and lookups -/

/-- `CreateFrameEvaluationBindings`: `color` first (stable), then document order. -/
def evaluationOrder (attrs : List String) : List String :=
  attrs.filter (· == "color") ++ attrs.filter (· != "color")

theorem color_evaluated_first : evaluationOrder ["fill", "color", "stroke"] = ["color", "fill", "stroke"] := by decide

theorem evaluation_order_complete (attrs : List String) : (evaluationOrder attrs).length = attrs.length := by
  unfold evaluationOrder
  induction attrs with
  | nil => rfl
  | cons a as ih => by_cases h : a = "color" <;> simp [h] at ih ⊢ <;> omega

/-- `BuildBindingLookup` / `BuildAnimationBindingLookup`: the first binding per key wins. -/
def firstPerKey (entries : List (String × Nat)) (k : String) : Option Nat := (entries.find? (·.1 == k)).map (·.2)

theorem first_binding_wins (k : String) (a b : Nat) (rest : List (String × Nat)) :
    firstPerKey ((k, a) :: (k, b) :: rest) k = some a := by simp [firstPerKey]

/-- `DiscoverTimelineTrackedBindings`: every binding is tracked. -/
def tracked (bs : List Nat) : List Nat := bs.map id

theorem all_bindings_tracked (bs : List Nat) : tracked bs = bs := by simp [tracked]

/-- `DiscoverAnimatedTopLevelChildIndexes`: any target outside the root's children disables the
    optimisation (`none`); otherwise the sorted distinct indexes. -/
def topLevelIndexes (targets : List (Option Nat)) : Option (List Nat) :=
  if targets.isEmpty then none else (targets.mapM id).map fun is => (is.mergeSort).eraseDups

theorem detached_target_disables (rest : List (Option Nat)) : topLevelIndexes (none :: rest) = none := by
  simp [topLevelIndexes]

/-! ## Event keys -/

/-- `TryGetPointerEventInstanceKey` / `TryGetAccessKeyEventInstanceKey` / `AddEventDependencies`. -/
inductive Spec | offset | pointer (key : String) | syncbase (key : String) | accessKey (key : String)
  deriving DecidableEq, Repr

def pointerKey : Spec → Option String | .pointer k => some k | _ => none
def accessKeyKey : Spec → Option String | .accessKey k => some k | _ => none

def pointerDependencies (specs : List Spec) : List String := specs.filterMap pointerKey
def accessKeyDependencies (specs : List Spec) : List String := specs.filterMap accessKeyKey

theorem syncbase_not_pointer (k : String) : pointerKey (.syncbase k) = none := rfl

theorem pointer_key_only_pointer (s : Spec) (k : String) (h : pointerKey s = some k) : s = .pointer k := by
  cases s <;> simp_all [pointerKey]

theorem access_key_only_access_key (s : Spec) (k : String) (h : accessKeyKey s = some k) : s = .accessKey k := by
  cases s <;> simp_all [accessKeyKey]

theorem offsets_listen_to_nothing (n : Nat) : pointerDependencies (List.replicate n .offset) = [] ∧ accessKeyDependencies (List.replicate n .offset) = [] := by
  induction n with
  | zero => simp [pointerDependencies, accessKeyDependencies]
  | succ n ih => simp [pointerDependencies, accessKeyDependencies, List.replicate_succ, pointerKey, accessKeyKey] at ih ⊢

/-- `AddAccessKeyEventDependents`: a binding is listed once per key. -/
def addOnce (existing : List Nat) (b : Nat) : List Nat := if existing.contains b then existing else existing ++ [b]

theorem add_once_no_duplicate (l : List Nat) (b : Nat) (h : l.Nodup) : (addOnce l b).Nodup := by
  unfold addOnce; split
  · exact h
  · rename_i hb; simp at hb
    exact List.nodup_append.mpr ⟨h, by simp, by intro x hx y hy; simp at hy; subst hy; intro e; subst e; exact hb hx⟩

/-! ## Timing parsing -/

inductive Token | clock | wallclock | accessKey | event | junk
  deriving DecidableEq, Repr

/-- `ParseTimingSpecifications`: blank `begin` means `0`; junk tokens are dropped. -/
def parseTiming (blank implicitBegin : Bool) (tokens : List Token) : List Token :=
  if blank then (if implicitBegin then [.clock] else []) else tokens.filter (· != .junk)

theorem absent_begin_is_zero : parseTiming true true [] = [.clock] := rfl

theorem absent_end_is_empty : parseTiming true false [] = [] := rfl

theorem junk_dropped : parseTiming false true [.junk, .clock, .junk] = [.clock] := by decide

/-- `TryParseEventTimingSpec`: unparsable event values produce no spec. -/
def eventSpec (parsed : Option Spec) : Option Spec := parsed

theorem unparsable_event_dropped : eventSpec none = none := rfl

/-! ## Pruning -/

/-- `PrunePointerEventInstances` / `PruneAccessKeyEventInstances` / `PruneUserEventInstances`:
    nothing to prune with ≤ 1 time; no dependents clears; otherwise keep the relevant times. -/
def prune (times : List Nat) (hasDependents : Bool) (relevant : Nat → Bool) : List Nat :=
  if times.length ≤ 1 then times else if !hasDependents then [] else times.filter relevant

theorem single_time_kept (t : Nat) (d : Bool) (r : Nat → Bool) : prune [t] d r = [t] := rfl

theorem no_dependents_cleared (ts : List Nat) (r : Nat → Bool) (h : 1 < ts.length) : prune ts false r = [] := by
  simp [prune]; omega

theorem prune_never_grows (ts : List Nat) (d : Bool) (r : Nat → Bool) : (prune ts d r).length ≤ ts.length := by
  unfold prune; split
  · exact Nat.le_refl _
  · split
    · simp
    · exact List.length_filter_le _ _

/-- `PreserveFutureEventInstances` / `CollectRelevantEventTimesForBinding`: a source time is relevant
    if it produced an instance after now, or the current interval's begin or end. -/
def relevantSources (key : String) (now : Nat) (instances : List (Nat × String × Option Nat)) : List Nat :=
  instances.filterMap fun (t, k, src) => if t > now ∧ k = key then src else none

theorem past_instances_not_preserved (k : String) (now t s : Nat) (h : t ≤ now) :
    relevantSources k now [(t, k, some s)] = [] := by
  simp [relevantSources]; omega

theorem future_instance_preserved (k : String) (now t s : Nat) (h : now < t) :
    relevantSources k now [(t, k, some s)] = [s] := by
  simp [relevantSources, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs"
  [ ⟨``add_once_no_duplicate, .memory, s, f, "L16-L41", [],
      "Access-key dependents list each binding once."⟩,
    ⟨``color_evaluated_first, .impl, s, f, "L43-L51", ["color.ColorProperty"],
      "color animations are evaluated first so currentColor sees them."⟩,
    ⟨``evaluation_order_complete, .impl, s, f, "L43-L51", [],
      "Every binding is evaluated."⟩,
    ⟨``first_binding_wins, .impl, s, f, "L53-L81", [],
      "Binding lookups keep the first binding per key."⟩,
    ⟨``all_bindings_tracked, .impl, s, f, "L83-L93", [],
      "Every binding is tracked for timeline events."⟩,
    ⟨``detached_target_disables, .perf, s, f, "L95-L122", [],
      "A target outside the root's children disables partial re-rendering."⟩,
    ⟨``pointer_key_only_pointer, .impl, s, f, "L146-L156", ["animate.TimingAttributes#1"],
      "Only pointer event specs have pointer event keys."⟩,
    ⟨``access_key_only_access_key, .impl, s, f, "L158-L168", ["animate.TimingAttributes#1"],
      "Only accessKey specs have access-key event keys."⟩,
    ⟨``syncbase_not_pointer, .impl, s, f, "L124-L133", [],
      "Syncbase timing is not a pointer dependency."⟩,
    ⟨``offsets_listen_to_nothing, .perf, s, f, "L135-L144", [],
      "Offset timing listens to no events."⟩,
    ⟨``custom_prefix_xlink, .impl, s, f, "L487-L519", ["animate.TargetAttributes#1"],
      "Any prefix bound to the XLink namespace resolves to xlink:."⟩,
    ⟨``unprefixed_kept, .impl, s, f, "L487-L519", ["animate.TargetAttributes"],
      "Unprefixed attribute names are kept."⟩,
    ⟨``nearest_namespace_wins, .impl, s, f, "L521-L541", ["animate.TargetAttributes#1"],
      "The nearest namespace declaration wins."⟩,
    ⟨``document_namespace_fallback, .impl, s, f, "L521-L541", [],
      "Undeclared prefixes fall back to the document's namespaces."⟩,
    ⟨``motion_animates_transform, .impl, s, f, "L465-L485", ["animate.AnimateMotionElement"],
      "animateMotion animates the transform."⟩,
    ⟨``unnamed_transform_animates_transform, .impl, s, f, "L465-L485", ["animate.AnimateTransformElement"],
      "animateTransform without attributeName animates transform."⟩,
    ⟨``declared_is_explicit, .impl, s, f, "L170-L178", [],
      "A declared attribute is an explicit base value."⟩,
    ⟨``href_base_explicit, .impl, s, f, "L170-L178", [],
      "A resolved href is an explicit base value."⟩,
    ⟨``unresolved_target_unbound, .impl, s, f, "L187-L210", ["animate.TargetElement"],
      "Animations without a resolvable target do not bind."⟩,
    ⟨``defs_gradient_color_skipped, .impl, s, f, "L212-L229", [],
      "animateColor of inherited colour in defs paint servers is skipped."⟩,
    ⟨``regular_animate_color_bound, .impl, s, f, "L212-L229", ["animate.AnimateColorElement"],
      "animateColor outside defs binds."⟩,
    ⟨``root_not_inside_defs, .impl, s, f, "L242-L253", [],
      "An element without ancestors is not inside defs."⟩,
    ⟨``paint_server_root_found, .impl, s, f, "L255-L271", [],
      "A paint server anywhere in the subtree is found."⟩,
    ⟨``no_paint_server_found, .impl, s, f, "L255-L271", [],
      "A subtree without paint servers is not flagged."⟩,
    ⟨``absent_begin_is_zero, .impl, s, f, "L279-L316", ["animate.TimingAttributes"],
      "An absent begin means 0."⟩,
    ⟨``absent_end_is_empty, .impl, s, f, "L279-L316", ["animate.TimingAttributes"],
      "An absent end has no instances."⟩,
    ⟨``junk_dropped, .impl, s, f, "L279-L316", ["animate.TimingAttributes"],
      "Unparsable begin/end tokens are dropped."⟩,
    ⟨``single_time_kept, .impl, s, f, "L318-L338", [],
      "A single event time is not pruned."⟩,
    ⟨``no_dependents_cleared, .memory, s, f, "L340-L363", [],
      "Event times without dependents are cleared."⟩,
    ⟨``prune_never_grows, .memory, s, f, "L340-L363", [],
      "Pruning never grows the event list."⟩,
    ⟨``past_instances_not_preserved, .memory, s, f, "L395-L413", [],
      "Past event instances are not preserved."⟩,
    ⟨``future_instance_preserved, .impl, s, f, "L365-L393", ["animate.TimingAttributes#1"],
      "Future event instances are preserved."⟩,
    ⟨``unparsable_event_dropped, .impl, s, f, "L415-L426", [],
      "Unparsable event values produce no timing spec."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerBindings
