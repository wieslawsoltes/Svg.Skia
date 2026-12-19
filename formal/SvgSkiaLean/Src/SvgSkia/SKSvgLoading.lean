import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.Part01.cs — loading, rebuilding, refreshing, cloning and reloading

  * `LoadSvgDocument`: a null document loads nothing; otherwise previous document state
    (fonts, selection, animation, retained scene) is cleared, scripts run, and documents with
    animations render their first frame through the animation controller (SVG 1.1 §19), others render
    statically.
  * Reload provenance: exactly one source is remembered (stream copy *or* path); `ReLoad` needs the
    stream cache and reuses the remembered source and format.
  * `RebuildFromModel` never installs a picture for a model that was replaced meanwhile.
  * `RefreshFromSourceDocument` creates, refreshes or drops the animation controller as animations
    appear or disappear; `Clone` copies the cached stream with its position preserved.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgLoading

/-! ## Rebuild and refresh -/

inductive Rebuild | cleared | stale | installed
  deriving DecidableEq, Repr

/-- `RebuildFromModel`. -/
def rebuild (hasModel modelUnchanged : Bool) : Rebuild :=
  if !hasModel then .cleared else if modelUnchanged then .installed else .stale

theorem no_model_clears_picture (u : Bool) : rebuild false u = .cleared := rfl
theorem replaced_model_not_installed : rebuild true false = .stale := rfl

inductive Controller | refreshed | dropped | created | none
  deriving DecidableEq, Repr

/-- `RefreshFromSourceDocument`: controller maintenance. -/
def refreshController (hadController stillAnimated : Bool) (documentHasAnimations : Bool) : Controller :=
  if hadController then (if stillAnimated then .refreshed else .dropped)
  else if documentHasAnimations then .created else .none

theorem last_animation_removed_drops (d : Bool) : refreshController true false d = .dropped := rfl
theorem first_animation_added_creates : refreshController false false true = .created := rfl
theorem static_stays_static : refreshController false false false = .none := rfl

def refreshResult (hasDocument : Bool) (picture : Option Nat) : Option Nat := if hasDocument then picture else none

theorem no_document_no_refresh (p : Option Nat) : refreshResult false p = none := rfl

/-! ## Clone -/

/-- `Clone`: the cached stream copy starts at 0 and the original keeps its position. -/
def cloneStream (position : Nat) (cached : Bool) : Option (Nat × Nat) := if cached then some (0, position) else none

theorem clone_stream_rewound (p : Nat) : cloneStream p true = some (0, p) := rfl
theorem clone_without_cache (p : Nat) : cloneStream p false = none := rfl

/-- `Clone`: animations are re-created only when the original has them. -/
def cloneAnimates (originalAnimated : Bool) : Bool := originalAnimated

theorem static_clone_not_animated : cloneAnimates false = false := rfl

/-! ## Load provenance -/

structure Provenance where
  path : Option String
  stream : Bool
  deriving DecidableEq, Repr

/-- `LoadInternal` / `LoadSvgInternal`: a stream load remembers a stream only when caching. -/
def streamLoad (cache : Bool) : Provenance := ⟨none, cache⟩

/-- `LoadPath` / `LoadSvgPath`: a path load remembers the path and drops any stream. -/
def pathLoad (p : Option String) : Option Provenance := p.map fun p => ⟨some p, false⟩

theorem stream_load_forgets_path (c : Bool) : (streamLoad c).path = none := rfl
theorem uncached_stream_not_kept : (streamLoad false).stream = false := rfl
theorem path_load_drops_stream (p : String) : pathLoad (some p) = some ⟨some p, false⟩ := rfl
theorem null_path_loads_nothing : pathLoad none = none := rfl

theorem provenance_single_source (c : Bool) (p : String) :
    ¬ ((streamLoad c).path.isSome ∧ (streamLoad c).stream = true) ∧ ¬ ((⟨some p, false⟩ : Provenance).stream = true) := by
  simp [streamLoad]

/-! ## Document loading -/

inductive Load | nothing | animated | static
  deriving DecidableEq, Repr

/-- `LoadSvgDocument`. -/
def load (hasDocument hasAnimations : Bool) : Load :=
  if !hasDocument then .nothing else if hasAnimations then .animated else .static

theorem null_document_loads_nothing (a : Bool) : load false a = .nothing := rfl
theorem animated_document_through_controller : load true true = .animated := rfl

/-- State cleared before a new document is shown. -/
structure Session where
  selections : Nat
  controller : Bool
  fonts : Nat
  deriving DecidableEq, Repr

def clearForLoad (_s : Session) : Session := ⟨0, false, 0⟩

theorem load_clears_previous_session (s : Session) : clearForLoad s = ⟨0, false, 0⟩ := rfl

/-- `CreateSystemColorProviderScope` / `PushDocumentFonts`: scopes exist only when configured. -/
def scope (configured : Bool) : Bool := configured

theorem unconfigured_no_scope : scope false = false := rfl

def fontScope (hasDocument fontLoader : Bool) : Bool := hasDocument && fontLoader

theorem no_document_no_font_scope (l : Bool) : fontScope false l = false := rfl

/-! ## ReLoad -/

inductive Reload | error | fromPath | fromStream
  deriving DecidableEq, Repr

/-- `ReLoad`: requires the stream cache; reloads from the stream when one is cached, else the path. -/
def reload (cacheEnabled hasStream : Bool) : Reload :=
  if !cacheEnabled then .error else if hasStream then .fromStream else .fromPath

theorem reload_requires_cache (s : Bool) : reload false s = .error := rfl
theorem reload_prefers_stream : reload true true = .fromStream := rfl

/-! ## Animation commands (Part01 overloads) -/

/-- `BeginAnimationElement(id, offset)` / `EndAnimationElement(id, offset)`: unknown ids schedule nothing. -/
def byId (found scheduled : Bool) : Bool := found && scheduled

theorem unknown_id_begin (s : Bool) : byId false s = false := rfl
theorem refused_end_not_scheduled : byId true false = false := rfl

/-- `NotifyPointerEvent` / `NotifyAccessKey`: a refresh only follows a recorded event. -/
def notifyRefresh (recorded : Bool) : Option Bool := if recorded then some true else none

theorem unrecorded_pointer_no_refresh : notifyRefresh false = none := rfl
theorem recorded_access_key_refreshes : notifyRefresh true = some true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.Model.Part01.cs"
  [ ⟨``no_model_clears_picture, .memory, s, f, "L30-L63", [], "Rebuilding without a model releases the pictures."⟩,
    ⟨``replaced_model_not_installed, .impl, s, f, "L30-L63", [], "A rebuild for a replaced model is discarded."⟩,
    ⟨``last_animation_removed_drops, .memory, s, f, "L70-L112", [], "Removing the last animation drops the controller."⟩,
    ⟨``first_animation_added_creates, .impl, s, f, "L70-L112", ["animate.Introduction"], "Adding the first animation creates a controller."⟩,
    ⟨``static_stays_static, .impl, s, f, "L70-L112", [], "Static documents stay static."⟩,
    ⟨``no_document_no_refresh, .impl, s, f, "L70-L112", [], "Without a source document nothing is refreshed."⟩,
    ⟨``clone_stream_rewound, .impl, s, f, "L118-L166", [], "Clones copy the cached stream without moving the original."⟩,
    ⟨``clone_without_cache, .impl, s, f, "L118-L166", [], "Clones of uncached instances copy no stream."⟩,
    ⟨``static_clone_not_animated, .impl, s, f, "L118-L166", [], "Static clones get no animation controller."⟩,
    ⟨``stream_load_forgets_path, .impl, s, f, "L207-L246", [], "Stream loads forget a previous path."⟩,
    ⟨``uncached_stream_not_kept, .memory, s, f, "L248-L282", [], "Uncached stream loads keep no copy."⟩,
    ⟨``null_path_loads_nothing, .impl, s, f, "L284-L300", [], "A null path loads nothing."⟩,
    ⟨``unconfigured_no_scope, .impl, s, f, "L315-L320", [], "Without a system colour provider no scope is pushed."⟩,
    ⟨``no_document_no_font_scope, .impl, s, f, "L322-L331", ["fonts.FontFaceElement"], "Document fonts need a document and a font loader."⟩,
    ⟨``path_load_drops_stream, .memory, s, f, "L333-L352", [], "Path loads drop any cached stream."⟩,
    ⟨``provenance_single_source, .impl, s, f, "L333-L352", [], "Exactly one reload source is remembered."⟩,
    ⟨``null_document_loads_nothing, .impl, s, f, "L369-L418", [], "A null document loads nothing."⟩,
    ⟨``animated_document_through_controller, .impl, s, f, "L369-L418", ["animate.Introduction"], "Animated documents render through the controller."⟩,
    ⟨``load_clears_previous_session, .memory, s, f, "L369-L418", [], "Loading clears the previous document's state."⟩,
    ⟨``reload_requires_cache, .impl, s, f, "L420-L455", [], "ReLoad needs the stream cache."⟩,
    ⟨``reload_prefers_stream, .impl, s, f, "L420-L455", [], "ReLoad prefers the cached stream."⟩,
    ⟨``unknown_id_begin, .impl, s, f, "L495-L499", ["animate.InterfaceElementTimeControl"], "beginElement on an unknown id schedules nothing."⟩,
    ⟨``refused_end_not_scheduled, .impl, s, f, "L516-L520", ["animate.InterfaceElementTimeControl"], "endElement reports a refused schedule."⟩,
    ⟨``unrecorded_pointer_no_refresh, .impl, s, f, "L543-L552", [], "Unrecorded pointer events do not refresh."⟩,
    ⟨``recorded_access_key_refreshes, .impl, s, f, "L554-L563", [], "Recorded access keys refresh the frame."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgLoading
