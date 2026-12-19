import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgDocument.DynamicStyles.cs — style state tracking

  To re-apply CSS (SVG 1.1 §6.4 author style sheets, §6.5 `style`) after mutations, a document
  keeps its style sources, per-element snapshots and two candidate lists: elements whose state
  must be captured and elements whose styles were applied. Candidates are recorded once;
  snapshots exist only for elements with state; clones map tracking positionally onto the
  cloned tree and give up when the trees differ in size.

  Elements are natural numbers; sets are lists; style text is a character list.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentStyleTracking

def blank (s : List Char) : Bool := s.all Char.isWhitespace

/-- Mark-once list (`MarkStateCandidate` / `MarkRestoreCandidate`). -/
def mark (e : Nat) (l : List Nat) : List Nat := if e ∈ l then l else l ++ [e]

theorem mark_idempotent (e : Nat) (l : List Nat) : mark e (mark e l) = mark e l := by
  unfold mark; split <;> simp_all

/-! ## Sources (L18-L50) -/

def setSources {α : Type} (styles : Option (List α)) (tracking : Bool) : Option (List α) × Bool :=
  match styles with
  | none | some [] => (none, tracking)
  | some s => (some s, true)

theorem set_sources_empty {α : Type} (t : Bool) : setSources (some ([] : List α)) t = (none, t) := rfl

theorem set_sources_enable_tracking {α : Type} (a : α) (r : List α) (t : Bool) :
    setSources (some (a :: r)) t = (some (a :: r), true) := rfl

def copySources {α : Type} (src : Option (List α)) (tracking : Bool) : Option (List α) × Bool :=
  match src with
  | none => (none, tracking)
  | s => setSources s tracking

theorem copy_sources_none {α : Type} (t : Bool) : copySources (none : Option (List α)) t = (none, t) := rfl

/-! ## Candidates (L52-L88) -/

def trackCandidate (e : Nat) (cands : List Nat) : Bool × List Nat := (true, mark e cands)

theorem track_candidate_once (e : Nat) (c : List Nat) :
    (trackCandidate e (trackCandidate e c).2).2 = (trackCandidate e c).2 := mark_idempotent e c

def preserve (e : Nat) (value : List Char) (tracking : Bool) (cands : List Nat) : Bool × List Nat :=
  if blank value then (tracking, cands) else (true, mark e cands)

theorem preserve_blank (e : Nat) (t : Bool) (c : List Nat) : preserve e [] t c = (t, c) := rfl

def trackApplication (e : Nat) (tracking : Bool) (restore : List Nat) : List Nat :=
  if tracking then mark e restore else restore

theorem track_application_disabled (e : Nat) (r : List Nat) : trackApplication e false r = r := rfl

/-! ## Snapshot maps (L96-L140, L371-L430, L547-L578) -/

/-- `CaptureCompatibilityStyleState(root)`: elements with state are stored, others removed. -/
def capture (has : Nat → Bool) (keys : List Nat) : List Nat → List Nat
  | [] => keys
  | e :: es => capture has (if has e then mark e keys else keys.erase e) es

theorem capture_keeps_stateful (has : Nat → Bool) (e : Nat) (h : has e = true) :
    e ∈ capture has [] [e] := by simp [capture, h, mark]

/-- `EnsureCompatibilityStyleState`: only missing stateful elements are added. -/
def ensure (has : Nat → Bool) (keys : List Nat) : List Nat → List Nat
  | [] => keys
  | e :: es => ensure has (if e ∈ keys then keys else if has e then keys ++ [e] else keys) es

theorem ensure_keeps_keys (has : Nat → Bool) (es keys : List Nat) (k : Nat) (h : k ∈ keys) : k ∈ ensure has keys es := by
  induction es generalizing keys with
  | nil => exact h
  | cons e es ih =>
    simp only [ensure]
    apply ih
    split
    · exact h
    · split <;> simp [h]

/-- `GetOrCreateCompatibilityStyleSnapshot` / `GetOrCreateCompatibilityRawStyleState`: get or insert. -/
def getOrCreate (e : Nat) (keys : List Nat) : List Nat := mark e keys

theorem get_or_create_present (e : Nat) (k : List Nat) : e ∈ getOrCreate e k := by
  unfold getOrCreate mark; split <;> simp_all

theorem get_or_create_raw_stable (e : Nat) (k : List Nat) : getOrCreate e (getOrCreate e k) = getOrCreate e k :=
  mark_idempotent e k

/-- `EnsureCompatibilityStyleStateInitialized`: an initialised document keeps its map. -/
def ensureInitialized (initialized : Bool) (current : Option (List Nat)) (fresh : List Nat) : List Nat :=
  if initialized then current.getD [] else fresh

theorem ensure_initialized_keeps (c : List Nat) (f : List Nat) : ensureInitialized true (some c) f = c := rfl

/-- `CreateCompatibilityStyleSnapshot`: the raw state is passed when one is recorded. -/
def snapshotInput (raw : Nat → Option Nat) (e : Nat) : Option Nat := raw e

theorem snapshot_input_raw (raw : Nat → Option Nat) (e r : Nat) (h : raw e = some r) : snapshotInput raw e = some r := h

/-- `CreateCompatibilityStyleStateMap`: candidates when tracked, otherwise every element. -/
def stateMap (has : Nat → Bool) (tracking : Bool) (cands all : List Nat) : List Nat :=
  (if tracking && !cands.isEmpty then cands else all).filter has

theorem state_map_untracked (has : Nat → Bool) (c a : List Nat) : stateMap has false c a = a.filter has := rfl

def baseSnapshot (stored : Nat → Option Nat) (e : Nat) : Option Nat := stored e

theorem base_snapshot_empty (e : Nat) : baseSnapshot (fun _ => none) e = none := rfl

/-! ## Copies to cloned documents (L142-L188, L432-L570) -/

/-- Positional correspondence between source and target pre-order element lists. -/
def correspond (src tgt : List Nat) : Option (List (Nat × Nat)) :=
  if src.length = tgt.length then some (src.zip tgt) else none

theorem correspond_mismatch : correspond [1, 2] [7] = none := rfl

/-- `CopyCompatibilityStyleStateTo`: uninitialised or mismatching trees copy nothing. -/
def copyState (initialized : Bool) (src tgt : List Nat) (stored : List Nat) : Option (List Nat) :=
  if !initialized then none
  else match correspond src tgt with
    | none => none
    | some m => some (m.filterMap fun (s, t) => if s ∈ stored then some t else none)

theorem copy_state_maps_positions : copyState true [1, 2, 3] [7, 8, 9] [2, 3] = some [8, 9] := rfl

theorem copy_state_uninitialized (s t k : List Nat) : copyState false s t k = none := rfl

/-- `CopyCompatibilityStyleTrackingTo` with `AddTrackedElements` / `CopyTrackedElements`. -/
def copyTracking (tracking : Bool) (src tgt cands : List Nat) : Bool × List Nat :=
  if !tracking then (false, [])
  else match correspond src tgt with
    | none => (false, [])
    | some m => (true, cands.filterMap fun c => (m.find? (·.1 == c)).map (·.2))

theorem copy_tracking_examples :
    copyTracking true [1, 2, 3] [7, 8, 9] [3, 1] = (true, [9, 7]) ∧ copyTracking true [1, 2] [7] [1] = (false, []) := by
  decide

def addTracked (acc : List Nat) (src : Option (List Nat)) : List Nat := (src.getD []).foldl (fun a e => mark e a) acc

theorem add_tracked_none (a : List Nat) : addTracked a none = a := rfl

def copyTrackedList (m : List (Nat × Nat)) (src : Option (List Nat)) : List Nat :=
  (src.getD []).filterMap fun c => (m.find? (·.1 == c)).map (·.2)

theorem copy_tracked_skips_unmapped : copyTrackedList [(1, 7)] (some [1, 5]) = [7] := rfl

/-- `CopyCompatibilityRawStyleStateTo`: a missing source state removes the target's. -/
def copyRaw (srcState : Option Nat) (tgt : Option Nat) : Option Nat := match srcState with
  | none => none
  | some s => if tgt = some s then tgt else some s

theorem copy_raw_missing (t : Option Nat) : copyRaw none t = none := rfl

/-! ## Updates, restore and application (L194-L369, L585-L634) -/

/-- `UpdateCompatibilityStyleAttribute`: only style attribute names; blank removes. -/
inductive Update where
  | ignored | removed | set
  deriving DecidableEq

def updateAttribute (isStyleName : Bool) (value : List Char) : Update :=
  if !isStyleName then .ignored else if blank value then .removed else .set

theorem update_attribute_cases : updateAttribute false "red".toList = .ignored ∧ updateAttribute true " ".toList = .removed ∧
    updateAttribute true "red".toList = .set := by decide

def updateText (e : Nat) (text : Option (List Char)) (cands : List Nat) : List Char × List Nat :=
  let t := text.getD []
  (t, if blank t then cands else mark e cands)

theorem update_text_null (e : Nat) (c : List Nat) : updateText e none c = ([], c) := rfl

/-- `ApplyCompatibilityStyles`: style sheets only with sources, then inline styles, then flush. -/
def applySteps (hasSources : Bool) : List Nat := (if hasSources then [0] else []) ++ [1, 2, 3]

theorem apply_without_sources : applySteps false = [1, 2, 3] := rfl

/-- `BeginUseInstanceStyleScope`: no sources, no scope; otherwise one snapshot per element and
    the scope root's parent restored afterwards. -/
def beginScope (hasSources : Bool) (elements : List Nat) (parent : Nat) : Option (Nat × Nat) :=
  if hasSources then some (elements.length, parent) else none

theorem begin_scope_without_sources (e : List Nat) (p : Nat) : beginScope false e p = none := rfl

theorem begin_scope_parent_restored (e : List Nat) (p : Nat) : (beginScope true e p).map (·.2) = some p := rfl

/-- `RestoreCompatibilityStyleState`: what each element is restored to. -/
def restore (initialized tracking : Bool) (stored : Nat → Option Nat) (all restoreCands : List Nat) :
    List (Nat × Option Nat) :=
  if !initialized then []
  else if !tracking then all.map fun e => (e, stored e)
  else (all.filterMap fun e => (stored e).map (e, some ·)) ++
    (restoreCands.filter fun e => (stored e).isNone).map (·, none)

theorem restore_uninitialized (t : Bool) (s : Nat → Option Nat) (a r : List Nat) : restore false t s a r = [] := rfl

theorem restore_tracked_example :
    restore true true (fun e => if e = 1 then some 10 else none) [1, 2, 3] [2, 1] = [(1, some 10), (2, none)] := by decide

/-- `RestoreCompatibilityStyleStateAfterSelectorMutation`: raw presentation state, then the
    stored snapshot, then the inline style, then empty. -/
inductive Source where
  | raw | stored | inline | empty
  deriving DecidableEq

def mutationSource (hasRaw hasStored hasInline : Bool) : Source :=
  if hasRaw then .raw else if hasStored then .stored else if hasInline then .inline else .empty

theorem mutation_source_priority (s i : Bool) : mutationSource true s i = .raw ∧ mutationSource false true i = .stored ∧
    mutationSource false false true = .inline := ⟨rfl, rfl, rfl⟩

def hasInlineStyle (style : Option (List Char)) : Bool := match style with
  | some t => !blank t
  | none => false

theorem has_inline_style_blank : hasInlineStyle (some " ".toList) = false ∧ hasInlineStyle none = false := by decide

/-- `GetInlineStyleCandidateElements` and `ApplyInlineStyles`. -/
def inlineCandidates (tracking : Bool) (cands : Option (List Nat)) (all : List Nat) : List Nat :=
  match tracking, cands with
  | true, some c => c
  | _, _ => all

theorem inline_candidates_untracked (c : Option (List Nat)) (a : List Nat) : inlineCandidates false c a = a := rfl

def applyInline (style : Nat → Option (List Char)) (scope : Option (List Nat)) (cands : List Nat) : List Nat :=
  (scope.getD cands).filter fun e => hasInlineStyle (style e)

theorem apply_inline_scope (s : Nat → Option (List Char)) (sc c : List Nat) :
    applyInline s (some sc) c = sc.filter fun e => hasInlineStyle (s e) := rfl

inductive Tree where
  | node (id : Nat) (children : List Tree)

/-- `EnumerateElements`: pre-order from the scope root. -/
def walk : Nat → List Tree → List Nat
  | 0, _ => []
  | _ + 1, [] => []
  | fuel + 1, .node i cs :: rest => i :: walk fuel (cs ++ rest)

theorem enumerate_preorder : walk 10 [.node 0 [.node 1 [.node 3 []], .node 2 []]] = [0, 1, 3, 2] := by simp [walk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocument.DynamicStyles"
  let f := "src/Svg.Custom/Compatibility/SvgDocument.DynamicStyles.cs"
  let r := ["styling.StylingWithCSS"]
  [ ⟨``set_sources_empty, .impl, s, f, "L18-L39", r, "No style sources are kept as null."⟩,
    ⟨``set_sources_enable_tracking, .impl, s, f, "L18-L39", r, "Style sources enable tracking."⟩,
    ⟨``copy_sources_none, .impl, s, f, "L41-L50", r, "Missing sources copy as null."⟩,
    ⟨``track_candidate_once, .impl, s, f, "L52-L59", r, "Candidates are recorded once."⟩,
    ⟨``mark_idempotent, .impl, s, f, "L52-L59", r, "Marking is idempotent."⟩,
    ⟨``preserve_blank, .impl, s, f, "L61-L75", ["styling.UsingPresentationAttributes"], "Blank attributes are not preserved."⟩,
    ⟨``track_application_disabled, .impl, s, f, "L77-L88", r, "Untracked documents record nothing."⟩,
    ⟨``capture_keeps_stateful, .impl, s, f, "L96-L116", r, "Stateful elements are captured."⟩,
    ⟨``ensure_keeps_keys, .impl, s, f, "L118-L140", r, "Existing snapshots are kept."⟩,
    ⟨``copy_state_maps_positions, .impl, s, f, "L142-L188", r, "Snapshots map by position."⟩,
    ⟨``copy_state_uninitialized, .impl, s, f, "L142-L188", r, "Uninitialised state copies nothing."⟩,
    ⟨``update_attribute_cases, .impl, s, f, "L194-L212", ["styling.UsingPresentationAttributes"], "Only style names update snapshots."⟩,
    ⟨``update_text_null, .impl, s, f, "L214-L222", ["styling.StyleAttribute"], "Null style text is empty."⟩,
    ⟨``apply_without_sources, .impl, s, f, "L240-L251", r, "Without sources only inline styles apply."⟩,
    ⟨``begin_scope_without_sources, .impl, s, f, "L253-L293", ["struct.UseElement"], "No sources, no use scope."⟩,
    ⟨``begin_scope_parent_restored, .impl, s, f, "L253-L293", ["struct.UseElement"], "The scope root parent is restored."⟩,
    ⟨``restore_uninitialized, .impl, s, f, "L295-L340", r, "Nothing to restore before capture."⟩,
    ⟨``restore_tracked_example, .impl, s, f, "L295-L340", r, "Unsnapshotted candidates restore empty."⟩,
    ⟨``mutation_source_priority, .impl, s, f, "L342-L369", r, "Raw state wins after selector mutation."⟩,
    ⟨``get_or_create_present, .impl, s, f, "L371-L388", r, "Snapshots are created on demand."⟩,
    ⟨``ensure_initialized_keeps, .impl, s, f, "L390-L400", r, "Initialised maps are kept."⟩,
    ⟨``snapshot_input_raw, .impl, s, f, "L402-L409", r, "Raw state feeds snapshots."⟩,
    ⟨``state_map_untracked, .impl, s, f, "L411-L430", r, "Untracked maps scan all elements."⟩,
    ⟨``copy_tracking_examples, .impl, s, f, "L432-L545", r, "Tracking maps by position or stops."⟩,
    ⟨``copy_tracked_skips_unmapped, .impl, s, f, "L504-L531", r, "Unmapped candidates are skipped."⟩,
    ⟨``add_tracked_none, .impl, s, f, "L533-L544", r, "Null lists add nothing."⟩,
    ⟨``get_or_create_raw_stable, .impl, s, f, "L547-L557", r, "Raw states are created once."⟩,
    ⟨``copy_raw_missing, .impl, s, f, "L559-L570", r, "Missing raw state is removed."⟩,
    ⟨``base_snapshot_empty, .impl, s, f, "L572-L578", r, "No snapshot means the empty one."⟩,
    ⟨``apply_inline_scope, .impl, s, f, "L585-L599", ["styling.StyleAttribute"], "Scoped inline styles cover the scope."⟩,
    ⟨``has_inline_style_blank, .impl, s, f, "L601-L605", ["styling.StyleAttribute"], "Blank style is no inline style."⟩,
    ⟨``inline_candidates_untracked, .impl, s, f, "L607-L612", ["styling.StyleAttribute"], "Untracked documents scan all."⟩,
    ⟨``enumerate_preorder, .impl, s, f, "L614-L634", r, "Elements are enumerated in pre-order."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentStyleTracking
