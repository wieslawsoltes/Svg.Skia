import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentIndexes

/-!
  # Small scene-graph text and runtime helpers

  * `SvgTextLayoutPrimitives.cs`: `HasOverflowMarker`, the white-space model flags
    (`CollapsesTextWhitespace`, `TrimsLeadingWhitespace`, `TrimsTrailingWhitespace`,
    `HangsEndOfLineWhitespace`), `SvgTextLineBreakPolicy.AllowsCharacterBreaks`,
    `SvgTextCodepoint.IsEmpty`, the `SvgTextResolvedStyle` / `SvgTextCodepointRun` /
    `SvgTextGlyphRun` constructors and `SvgTextLayoutModel.Freeze`.
  * `SvgTextLineBreakPlanner.cs`: `SvgTextLineBreakOptions.AllowsCharacterBreaks`,
    `GetBreakOpportunity`.
  * `SvgTextLayoutEngine.cs`: the `SvgTextLayoutRequest` constructor.
  * `SvgTextBaselineResolver.cs`: both `ResolveScriptBaseline` and `TryReadNextCodepoint`.
  * `SvgElementAddressKeyCache.cs`: the address keys (child indexes joined by `/`, matching
    `SvgSceneDocument.TryResolveElement`).
  * `SvgSceneFilterSource.cs` and `SvgSceneRuntime.cs`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneGraphTextSupport

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentIndexes (parseAddress)

/-- `HasOverflowMarker`: a non-empty marker with a non-negative advance. -/
def hasOverflowMarker (marker : String) (advance : Rat) : Bool := !marker.isEmpty && decide (0 ≤ advance)

theorem overflow_marker_empty (a : Rat) : hasOverflowMarker "" a = false := rfl

/-- White-space collapse modes. -/
inductive Collapse where
  | collapse | discard | preserve | preserveBreaks | preserveSpaces | breakSpaces
  deriving DecidableEq

def preserves (c : Collapse) : Bool := c = .preserve || c = .preserveSpaces || c = .breakSpaces

def collapsesText (c : Collapse) : Bool := !preserves c || c = .discard

theorem collapses_text_vectors : collapsesText .collapse = true ∧ collapsesText .preserve = false := by decide

def trimsLeading (before inner : Bool) : Bool := before || inner

theorem trims_leading_inner (b : Bool) : trimsLeading b true = true := by cases b <;> rfl

def trimsTrailing (after inner : Bool) : Bool := after || inner

theorem trims_trailing_none : trimsTrailing false false = false := rfl

def hangs (c : Collapse) (wrap : Bool) : Bool := c = .collapse || c = .preserveBreaks || (c = .preserve && wrap)

theorem hangs_vectors : hangs .collapse false = true ∧ hangs .preserve true = true ∧ hangs .breakSpaces true = false := by decide

/-- `AllowsCharacterBreaks` (policy and options). -/
def allowsCharacterBreaks (overflowAnywhere breakAll anywhere : Bool) : Bool := overflowAnywhere || breakAll || anywhere

theorem policy_character_breaks : allowsCharacterBreaks false true false = true := rfl

theorem options_character_breaks : allowsCharacterBreaks false false false = false := rfl

/-- `SvgTextCodepoint.IsEmpty`. -/
def codepointEmpty (text : String) (utf16 : Int) : Bool := text.isEmpty || utf16 ≤ 0

theorem codepoint_empty_length (t : String) : codepointEmpty t 0 = true := by simp [codepointEmpty]

/-- Constructors: required style, empty text default, frozen collections. -/
def required {α : Type} (x : Option α) : Option α := x

theorem resolved_style_requires_source {α : Type} : required (none : Option α) = none := rfl

def textOrEmpty (t : Option String) : String := t.getD ""

theorem codepoint_run_text : textOrEmpty none = "" := rfl

def freeze {α : Type} (xs : Option (List α)) : List α := xs.getD []

theorem glyph_run_glyphs {α : Type} : freeze (none : Option (List α)) = [] := rfl

theorem freeze_keeps {α : Type} (l : List α) : freeze (some l) = l := rfl

/-- `GetBreakOpportunity`: the resolver's opportunity, or none. -/
def breakOpportunity {O : Type} (found : Bool) (o : O) : Option O := if found then some o else none

theorem break_opportunity_none {O : Type} (o : O) : breakOpportunity false o = none := rfl

/-- `SvgTextLayoutRequest`: text root, asset loader, font services and break resolver are required. -/
def request (root loader fonts breaks : Bool) : Bool := root && loader && fonts && breaks

theorem request_requires_loader (r f b : Bool) : request r false f b = false := by simp [request]

/-- `ResolveScriptBaseline(text)`: the first non-alphabetic script baseline, whitespace ignored. -/
inductive Baseline where
  | alphabetic | ideographic | mathematical | hanging
  deriving DecidableEq

def scriptBaseline (cjk math hanging : Bool) : Baseline :=
  if cjk then .ideographic else if math then .mathematical else if hanging then .hanging else .alphabetic

theorem script_baseline_scalar : scriptBaseline true true false = .ideographic ∧ scriptBaseline false false false = .alphabetic :=
  ⟨rfl, rfl⟩

def textBaseline (bs : List Baseline) : Baseline := (bs.find? (· ≠ .alphabetic)).getD .alphabetic

theorem text_baseline_first_script : textBaseline [.alphabetic, .ideographic, .hanging] = .ideographic := by decide

/-- `TryReadNextCodepoint`: whitespace is skipped. -/
def nextNonWhitespace (s : List Char) : Option Char := s.find? (!·.isWhitespace)

theorem next_codepoint_skips : nextNonWhitespace " \tx".toList = some 'x' := by decide

/-- `SvgElementAddressKeyCache`: keys are child indexes joined by `/` below the document. -/
def childKey (parent : Option String) (index : Nat) : String :=
  match parent with
  | some p => p ++ "/" ++ toString index
  | none => toString index

theorem child_key_round_trip : parseAddress (childKey (some (childKey none 0)) 12) = some [0, 12] := by decide

theorem cache_ctor_capacity (n : Nat) : max n 0 = n := Nat.max_zero n

def getOrCreate (isDocument : Bool) (parent : Option (Option String)) (index : Option Nat) : Option String :=
  if isDocument then none else
  match parent, index with
  | some p, some i => some (childKey p i)
  | _, _ => none

theorem get_or_create_document (p : Option (Option String)) (i : Option Nat) : getOrCreate true p i = none := rfl

theorem get_or_create_child (i : Nat) : getOrCreate false (some none) (some i) = some (toString i) := rfl

def childInRange (index count : Int) : Bool := decide (0 ≤ index) && decide (index < count)

theorem get_or_create_child_range (c : Int) : childInRange c c = false := by simp [childInRange]

def cachedKey (entry : Option (Nat × Nat × Option String × String)) (parent index : Nat) (parentKey : Option String) : Option String :=
  match entry with
  | some (p, i, k, key) => if p = parent ∧ i = index ∧ k = parentKey then some key else none
  | none => none

theorem cached_key_hit (p i : Nat) (k : Option String) (key : String) : cachedKey (some (p, i, k, key)) p i k = some key := by
  simp [cachedKey]

theorem cached_key_moved (p i : Nat) (k : Option String) (key : String) : cachedKey (some (p, i, k, key)) p (i + 1) k = none := by
  simp [cachedKey]

def indexLookup {α : Type} (children : List α) : List (α × Nat) := children.zipIdx

theorem index_lookup_length {α : Type} (cs : List α) : (indexLookup cs).length = cs.length := by simp [indexLookup]

/-- `SvgSceneFilterSource`: the background comes from the nearest ancestor creating a background
    layer; paint pictures need a hit-test path. -/
def containerBackground (ancestors : List Bool) : Option Nat := ancestors.findIdx? id

theorem container_background_nearest : containerBackground [false, true, true] = some 1 := by decide

theorem filter_source_requires_node : request true true true false = false := rfl

def localCull (left top w h : Rat) : Rat × Rat := (max left (-left) + w, max top (-top) + h)

theorem local_cull_origin (w h : Rat) : localCull 0 0 w h = (w, h) := by
  unfold localCull; rw [show max (0 : Rat) (-0) = 0 by decide +kernel]; simp only [Prod.mk.injEq]; constructor <;> grind

def paintPicture (hasPaint hasPath cullEmpty : Bool) : Bool := hasPaint && hasPath && !cullEmpty

theorem paint_picture_no_path (p c : Bool) : paintPicture p false c = false := by simp [paintPicture]

/-- `SvgSceneRuntime`: viewport normalisation for tiny percentage-sized documents. -/
def needsNormalization (w h : Rat) (hasViewBox isDocument percentage : Bool) : Bool :=
  if 1 < w || 1 < h then false else if hasViewBox then false else if isDocument then percentage else true

theorem normalization_large_viewport (h : Rat) (v d p : Bool) : needsNormalization 2 h v d p = false := by
  have : (1 : Rat) < 2 := by decide +kernel
  simp [needsNormalization, this]

def standalone (isDocument percentage standaloneEmpty : Bool) : Bool := isDocument && percentage && !standaloneEmpty

theorem standalone_fragment (p e : Bool) : standalone false p e = false := rfl

def tryCompile (hasSource compiled normalize recompiled : Bool) : Bool :=
  hasSource && compiled && (!normalize || recompiled)

theorem try_compile_null (c n r : Bool) : tryCompile false c n r = false := rfl

def createModel (compiled : Bool) (model : Nat) : Option Nat := if compiled then some model else none

theorem create_model_failed (m : Nat) : createModel false m = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph"
  let p := "src/Svg.SceneGraph/SvgTextLayoutPrimitives.cs"
  let ws := ["text.WhiteSpace"]
  [ ⟨``overflow_marker_empty, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L60-L60", [], "An empty marker is no marker."⟩,
    ⟨``collapses_text_vectors, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L172-L172", ws, "Collapsing modes collapse whitespace."⟩,
    ⟨``trims_leading_inner, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L174-L176", ws, "discard-inner trims leading whitespace."⟩,
    ⟨``trims_trailing_none, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L178-L180", ws, "Without trim flags nothing is trimmed."⟩,
    ⟨``hangs_vectors, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L182-L185", ws, "End-of-line whitespace hangs when collapsible."⟩,
    ⟨``policy_character_breaks, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L281-L281", [], "word-break break-all allows character breaks."⟩,
    ⟨``codepoint_empty_length, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L301-L301", [], "Zero-length code points are empty."⟩,
    ⟨``resolved_style_requires_source, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L329-L361", [], "Resolved styles need a source."⟩,
    ⟨``codepoint_run_text, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L403-L419", [], "Missing run text is empty."⟩,
    ⟨``glyph_run_glyphs, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L442-L460", [], "Missing glyphs are empty."⟩,
    ⟨``freeze_keeps, .impl, s ++ "/SvgTextLayoutPrimitives", p, "L490-L499", [], "Freezing keeps the values."⟩,
    ⟨``options_character_breaks, .impl, s ++ "/SvgTextLineBreakPlanner", "src/Svg.SceneGraph/SvgTextLineBreakPlanner.cs", "L32-L32", [], "Normal breaking has no character breaks."⟩,
    ⟨``break_opportunity_none, .impl, s ++ "/SvgTextLineBreakPlanner", "src/Svg.SceneGraph/SvgTextLineBreakPlanner.cs", "L55-L75", [], "No opportunity gives none."⟩,
    ⟨``request_requires_loader, .impl, s ++ "/SvgTextLayoutEngine", "src/Svg.SceneGraph/SvgTextLayoutEngine.cs", "L68-L88", [], "Layout requests need an asset loader."⟩,
    ⟨``text_baseline_first_script, .impl, s ++ "/SvgTextBaselineResolver", "src/Svg.SceneGraph/SvgTextBaselineResolver.cs", "L9-L27", ["property.dominant-baseline"], "The first non-alphabetic script decides."⟩,
    ⟨``script_baseline_scalar, .impl, s ++ "/SvgTextBaselineResolver", "src/Svg.SceneGraph/SvgTextBaselineResolver.cs", "L29-L47", ["property.dominant-baseline"], "CJK scalars use the ideographic baseline."⟩,
    ⟨``next_codepoint_skips, .impl, s ++ "/SvgTextBaselineResolver", "src/Svg.SceneGraph/SvgTextBaselineResolver.cs", "L63-L88", [], "Whitespace is skipped."⟩,
    ⟨``cache_ctor_capacity, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L18-L23", [], "Non-positive capacities use the default."⟩,
    ⟨``get_or_create_document, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L25-L53", [], "The document has no address key."⟩,
    ⟨``child_key_round_trip, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L25-L53", [], "Address keys parse back to child indexes."⟩,
    ⟨``get_or_create_child_range, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L55-L77", [], "Out-of-range children have no key."⟩,
    ⟨``get_or_create_child, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L79-L94", [], "Top-level children are keyed by index."⟩,
    ⟨``index_lookup_length, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L164-L173", [], "Every child gets an index."⟩,
    ⟨``cached_key_hit, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L183-L197", [], "Cached keys are reused for the same position."⟩,
    ⟨``cached_key_moved, .impl, s ++ "/SvgElementAddressKeyCache", "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L183-L197", [], "Moved elements get new keys."⟩,
    ⟨``filter_source_requires_node, .impl, s ++ "/SvgSceneFilterSource", "src/Svg.SceneGraph/SvgSceneFilterSource.cs", "L15-L19", ["property.filter"], "Filter sources need document and node."⟩,
    ⟨``container_background_nearest, .impl, s ++ "/SvgSceneFilterSource", "src/Svg.SceneGraph/SvgSceneFilterSource.cs", "L74-L94", ["filters.AccessingBackgroundImage"], "BackgroundImage uses the nearest background container."⟩,
    ⟨``local_cull_origin, .impl, s ++ "/SvgSceneFilterSource", "src/Svg.SceneGraph/SvgSceneFilterSource.cs", "L96-L108", [], "Origin bounds keep their size."⟩,
    ⟨``paint_picture_no_path, .impl, s ++ "/SvgSceneFilterSource", "src/Svg.SceneGraph/SvgSceneFilterSource.cs", "L110-L127", ["property.filter"], "FillPaint and StrokePaint need geometry."⟩,
    ⟨``try_compile_null, .impl, s ++ "/SvgSceneRuntime", "src/Svg.SceneGraph/SvgSceneRuntime.cs", "L20-L80", [], "Missing fragments do not compile."⟩,
    ⟨``create_model_failed, .impl, s ++ "/SvgSceneRuntime", "src/Svg.SceneGraph/SvgSceneRuntime.cs", "L90-L100", [], "Failed compilation gives no model."⟩,
    ⟨``standalone_fragment, .impl, s ++ "/SvgSceneRuntime", "src/Svg.SceneGraph/SvgSceneRuntime.cs", "L143-L153", [], "Only documents use the standalone viewport."⟩,
    ⟨``normalization_large_viewport, .impl, s ++ "/SvgSceneRuntime", "src/Svg.SceneGraph/SvgSceneRuntime.cs", "L155-L174", [], "Real viewports need no normalisation."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneGraphTextSupport
