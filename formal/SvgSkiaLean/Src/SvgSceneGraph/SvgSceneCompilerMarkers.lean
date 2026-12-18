import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs — marker vertices, tangents and marker nodes

  SVG 1.1 §11.6 markers: vertex construction with per-subpath tangents (a zero-length segment
  does not define a direction, so the tangent is searched within the subpath only), elliptical arc
  tangents via the implementation notes' centre parameterisation (F.6.5; degenerate arcs and
  out-of-range radii per F.6.2/F.6.6), `orient="auto"`/`auto-start-reverse`, `markerWidth`/
  `markerHeight` ≤ 0 disabling the marker, `overflow` clipping and `markerUnits`. Coordinates are
  integers scaled by 1000 (the 0.001 tolerance is `1`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerMarkers

def absI (v : Int) : Int := if v < 0 then -v else v

/-! ## Vectors and points -/

/-- `IsUsableVector`: some component exceeds the tolerance. -/
def usable (x y : Int) : Bool := decide (absI x > 1) || decide (absI y > 1)

theorem zero_vector_unusable : usable 0 0 = false := by decide

theorem abs_neg_eq (x : Int) : absI (-x) = absI x := by unfold absI; split <;> split <;> omega

theorem abs_sub_symm (a b : Int) : absI (a - b) = absI (b - a) := by unfold absI; split <;> split <;> omega

theorem usable_negation (x y : Int) : usable (-x) (-y) = usable x y := by
  simp only [usable, abs_neg_eq]

/-- `IsUsableVector(SKPoint?, out)`: missing vectors are unusable. -/
def usableOpt (v : Option (Int × Int)) : Option (Int × Int) := v.bind fun p => if usable p.1 p.2 then some p else none

theorem missing_vector_unusable : usableOpt none = none := rfl

/-- `FirstUsableVector`. -/
def firstUsable (vs : List (Int × Int)) : Int × Int := (vs.find? fun p => usable p.1 p.2).getD (0, 0)

theorem first_usable_skips_zero (v : Int × Int) (rest : List (Int × Int)) : firstUsable ((0, 0) :: v :: rest) = firstUsable (v :: rest) := by
  simp [firstUsable, zero_vector_unusable]

/-- `AreSamePoint` with the 0.001 tolerance. -/
def samePoint (a b : Int × Int) : Bool := decide (absI (a.1 - b.1) ≤ 1) && decide (absI (a.2 - b.2) ≤ 1)

theorem same_point_refl (a : Int × Int) : samePoint a a = true := by simp [samePoint, absI]

theorem same_point_symm (a b : Int × Int) : samePoint a b = samePoint b a := by
  simp only [samePoint]; rw [abs_sub_symm a.1 b.1, abs_sub_symm a.2 b.2]

/-! ## Vertices and tangents -/

structure Vertex where
  startsSubpath : Bool
  incoming : Option (Int × Int)
  outgoing : Option (Int × Int)

/-- `SetIncomingTangent` / `SetOutgoingTangent`: unusable tangents are ignored. -/
def setIncoming (v : Vertex) (t : Int × Int) : Vertex := if usable t.1 t.2 then { v with incoming := some t } else v

def setOutgoing (v : Vertex) (t : Int × Int) : Vertex := if usable t.1 t.2 then { v with outgoing := some t } else v

theorem zero_incoming_ignored (v : Vertex) : setIncoming v (0, 0) = v := by simp [setIncoming, zero_vector_unusable]

theorem zero_outgoing_ignored (v : Vertex) : setOutgoing v (0, 0) = v := by simp [setOutgoing, zero_vector_unusable]

/-- `AddMarkerSegment`: a new subpath vertex is added unless the segment continues from the last vertex. -/
def segmentVertices (continues : Bool) : Nat := if continues then 1 else 2

theorem continued_segment_adds_one : segmentVertices true = 1 := rfl

theorem detached_segment_starts_subpath : segmentVertices false = 2 := rfl

/-- `TryGetIncomingTangent`: the vertex's own incoming tangent, else the nearest earlier usable
    tangent in the same subpath (`before` is listed nearest first, ending at the subpath start). -/
def incomingTangent (own : Option (Int × Int)) (before : List Vertex) : Option (Int × Int) :=
  match usableOpt own with
  | some t => some t
  | none =>
    let rec go : List Vertex → Option (Int × Int)
      | [] => none
      | v :: vs => match usableOpt v.incoming <|> usableOpt v.outgoing with
        | some t => some t
        | none => if v.startsSubpath then none else go vs
    go before

theorem own_incoming_wins (t : Int × Int) (h : usable t.1 t.2 = true) (vs : List Vertex) :
    incomingTangent (some t) vs = some t := by
  simp [incomingTangent, usableOpt, h]

theorem incoming_stops_at_subpath (v : Vertex) (vs : List Vertex) (hs : v.startsSubpath = true)
    (hi : v.incoming = none) (ho : v.outgoing = none) : incomingTangent none (v :: vs) = none := by
  simp [incomingTangent, incomingTangent.go, usableOpt, hs, hi, ho]

/-- `TryGetOutgoingTangent` (symmetric: later vertices until the next subpath start). -/
def outgoingTangent (own : Option (Int × Int)) (after : List Vertex) : Option (Int × Int) :=
  match usableOpt own with
  | some t => some t
  | none =>
    let rec go : List Vertex → Option (Int × Int)
      | [] => none
      | v :: vs => if v.startsSubpath then none else
        match usableOpt v.outgoing <|> usableOpt v.incoming with
        | some t => some t
        | none => go vs
    go after

theorem outgoing_not_from_next_subpath (v : Vertex) (vs : List Vertex) (hs : v.startsSubpath = true) :
    outgoingTangent none (v :: vs) = none := by
  simp [outgoingTangent, outgoingTangent.go, usableOpt, hs]

theorem own_outgoing_wins (t : Int × Int) (h : usable t.1 t.2 = true) (vs : List Vertex) :
    outgoingTangent (some t) vs = some t := by
  simp [outgoingTangent, usableOpt, h]

/-! ## Arcs -/

/-- `TryGetArcParameters` degenerate cases: zero radius or coincident endpoints (F.6.2). -/
def arcDefined (rx ry : Int) (sameEnds : Bool) : Bool := absI rx > 0 && absI ry > 0 && !sameEnds

theorem zero_radius_arc_undefined (ry : Int) (s : Bool) : arcDefined 0 ry s = false := by simp [arcDefined, absI]

theorem same_endpoints_arc_undefined (rx ry : Int) : arcDefined rx ry true = false := by simp [arcDefined]

/-- Out-of-range radii are scaled up by `√Λ` only when `Λ > 1` (F.6.6); here the squared factor. -/
def radiusScaleSquared (lambda : Nat) : Nat := if lambda > 1 then lambda else 1

theorem in_range_radii_kept (l : Nat) (h : l ≤ 1) : radiusScaleSquared l = 1 := by simp [radiusScaleSquared]; omega

/-- Sweep normalisation of `Δθ` (period `p` = 2π): clockwise sweeps are non-negative,
    counter-clockwise ones non-positive. -/
def normalizeSweep (clockwise : Bool) (p d : Int) : Int :=
  if !clockwise && d > 0 then d - p else if clockwise && d < 0 then d + p else d

theorem clockwise_sweep_nonneg (p d : Int) (h : -p < d) : 0 ≤ normalizeSweep true p d := by
  unfold normalizeSweep; split <;> (try split) <;> simp_all <;> omega

theorem counter_clockwise_sweep_nonpos (p d : Int) (h : d < p) : normalizeSweep false p d ≤ 0 := by
  unfold normalizeSweep; split <;> (try split) <;> simp_all <;> omega

/-- `TryGetArcTangents` fails exactly when the arc is undefined. -/
def arcTangents (defined : Bool) (s e : Int × Int) : Option ((Int × Int) × (Int × Int)) := if defined then some (s, e) else none

theorem undefined_arc_no_tangents (s e : Int × Int) : arcTangents false s e = none := rfl

/-! ## Marker orientation and nodes -/

/-- Two-point `TryCompileDirectMarkerNode`: `auto-start-reverse` flips only the start marker. -/
def markerAngle (auto startReverse isStart : Bool) (direction fixed : Int) : Int :=
  if auto then (if isStart && startReverse then direction + 180 else direction) else fixed

theorem start_reverse_flips_start (d f : Int) : markerAngle true true true d f = d + 180 := rfl

theorem start_reverse_keeps_end (d f : Int) : markerAngle true true false d f = d := rfl

theorem fixed_orient_ignores_direction (s i : Bool) (d f : Int) : markerAngle false s i d f = f := rfl

/-- Three-point overload: the bisector of the incoming and outgoing directions. -/
def bisector (a1 a2 : Int) : Int := a1 + (a2 - a1) / 2

theorem straight_line_bisector (a : Int) : bisector a a = a := by simp [bisector]

/-- Main overload: the conditions under which a marker node is produced. -/
def markerProduced (hasVisualChildren : Bool) (width height : Int) (compiledChildren : Nat) : Bool :=
  hasVisualChildren && decide (width > 0) && decide (height > 0) && decide (compiledChildren > 0)

theorem zero_marker_width_disables (v : Bool) (c : Nat) (hh : Int) : markerProduced v 0 hh c = false := by
  simp [markerProduced]

theorem empty_marker_not_produced (w h : Int) (c : Nat) : markerProduced false w h c = false := rfl

theorem marker_without_compiled_children (v : Bool) (w h : Int) : markerProduced v w h 0 = false := by
  simp [markerProduced]

/-- `markerUnits="strokeWidth"` scales by the stroke width, `userSpaceOnUse` does not. -/
inductive Units | strokeWidth | userSpaceOnUse
  deriving DecidableEq, Repr

def markerScale (u : Units) (strokeWidth : Int) : Int := match u with | .strokeWidth => strokeWidth | .userSpaceOnUse => 1

theorem user_space_unscaled (w : Int) : markerScale .userSpaceOnUse w = 1 := rfl

/-! ## Overflow and clipping -/

inductive Overflow | visible | auto | inherit | hidden | scroll
  deriving DecidableEq, Repr

/-- `GetMarkerOverflow`: a specified value wins over the property default. -/
def markerOverflow (specified : Option Overflow) (dflt : Overflow) : Overflow := specified.getD dflt

theorem specified_overflow_wins (o d : Overflow) : markerOverflow (some o) d = o := rfl

/-- `TryParseOverflow`: unparsable values report `hidden` and fail. -/
def parseOverflow (parsed : Option Overflow) : Bool × Overflow :=
  match parsed with | some o => (true, o) | none => (false, .hidden)

theorem unparsable_overflow_hidden : parseOverflow none = (false, .hidden) := rfl

/-- Overflow clipping: only `visible`, `auto` and `inherit` leave the marker unclipped. -/
def clips (o : Overflow) : Bool := match o with | .visible | .auto | .inherit => false | _ => true

theorem hidden_clips : clips .hidden = true ∧ clips .scroll = true ∧ clips .visible = false := ⟨rfl, rfl, rfl⟩

/-- `HasValidViewBox`. -/
def validViewBox (isEmpty : Bool) (w h : Int) : Bool := !isEmpty && decide (w > 0) && decide (h > 0)

theorem zero_view_box_invalid (e : Bool) (h : Int) : validViewBox e 0 h = false := by simp [validViewBox]

/-- `GetMarkerInnerClip`: a singular view-box transform keeps the marker viewport. -/
def innerClip {R : Type} (inverse : Option (R → R)) (viewport : R) : R := match inverse with | some f => f viewport | none => viewport

theorem singular_clip_viewport {R : Type} (v : R) : innerClip none v = v := rfl

/-- `ResetGeneratedDisplayState`: every node of the marker subtree becomes displayed. -/
def resetDisplay (flags : List Bool) : List Bool := flags.map fun _ => false

theorem reset_display_all (fs : List Bool) : ∀ f ∈ resetDisplay fs, f = false := by simp [resetDisplay]

theorem reset_display_keeps_size (fs : List Bool) : (resetDisplay fs).length = fs.length := by simp [resetDisplay]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs"
  [ ⟨``continued_segment_adds_one, .impl, s, f, "L17-L32", ["painting.MarkerElement"],
      "A continuing segment adds one marker vertex."⟩,
    ⟨``detached_segment_starts_subpath, .impl, s, f, "L17-L32", ["painting.MarkerElement"],
      "A detached segment starts a new subpath vertex."⟩,
    ⟨``zero_incoming_ignored, .impl, s, f, "L41-L47", ["attribute.orient"],
      "Zero incoming tangents are ignored."⟩,
    ⟨``zero_outgoing_ignored, .impl, s, f, "L49-L55", ["attribute.orient"],
      "Zero outgoing tangents are ignored."⟩,
    ⟨``own_incoming_wins, .impl, s, f, "L75-L93", ["attribute.orient"],
      "A vertex's own incoming tangent is used first."⟩,
    ⟨``incoming_stops_at_subpath, .impl, s, f, "L75-L93", ["attribute.orient"],
      "Incoming tangent search stops at the subpath start."⟩,
    ⟨``own_outgoing_wins, .impl, s, f, "L95-L113", ["attribute.orient"],
      "A vertex's own outgoing tangent is used first."⟩,
    ⟨``outgoing_not_from_next_subpath, .impl, s, f, "L95-L113", ["attribute.orient"],
      "Outgoing tangent search never crosses into the next subpath."⟩,
    ⟨``first_usable_skips_zero, .impl, s, f, "L115-L126", [],
      "FirstUsableVector skips zero vectors."⟩,
    ⟨``zero_vector_unusable, .impl, s, f, "L128-L132", ["attribute.orient"],
      "Zero vectors do not define a direction."⟩,
    ⟨``usable_negation, .impl, s, f, "L128-L132", [],
      "Usability does not depend on direction."⟩,
    ⟨``missing_vector_unusable, .impl, s, f, "L134-L144", [],
      "Missing vectors are unusable."⟩,
    ⟨``undefined_arc_no_tangents, .impl, s, f, "L176-L190", ["implnote.ArcImplementationNotes"],
      "Undefined arcs give no tangents."⟩,
    ⟨``zero_radius_arc_undefined, .impl, s, f, "L201-L275", ["implnote.ArcOutOfRangeParameters"],
      "A zero radius makes the arc a line (no arc parameters)."⟩,
    ⟨``same_endpoints_arc_undefined, .impl, s, f, "L201-L275", ["implnote.ArcOutOfRangeParameters"],
      "Coincident endpoints omit the arc."⟩,
    ⟨``in_range_radii_kept, .impl, s, f, "L201-L275", ["implnote.ArcCorrectionOutOfRangeRadii"],
      "Radii large enough are not scaled."⟩,
    ⟨``clockwise_sweep_nonneg, .impl, s, f, "L201-L275", ["implnote.ArcConversionEndpointToCenter"],
      "sweep-flag=1 yields a non-negative angle extent."⟩,
    ⟨``counter_clockwise_sweep_nonpos, .impl, s, f, "L201-L275", ["implnote.ArcConversionEndpointToCenter"],
      "sweep-flag=0 yields a non-positive angle extent."⟩,
    ⟨``same_point_refl, .impl, s, f, "L286-L290", [],
      "A point is the same as itself."⟩,
    ⟨``same_point_symm, .impl, s, f, "L286-L290", [],
      "AreSamePoint is symmetric."⟩,
    ⟨``start_reverse_flips_start, .impl, s, f, "L292-L333", ["attribute.orient"],
      "auto-start-reverse flips the start marker."⟩,
    ⟨``start_reverse_keeps_end, .impl, s, f, "L292-L333", ["attribute.orient"],
      "auto-start-reverse does not flip other markers."⟩,
    ⟨``fixed_orient_ignores_direction, .impl, s, f, "L292-L333", ["attribute.orient"],
      "A fixed orient angle ignores the path direction."⟩,
    ⟨``straight_line_bisector, .impl, s, f, "L335-L371", ["attribute.orient"],
      "On a straight line the mid-marker angle is the line's angle."⟩,
    ⟨``zero_marker_width_disables, .impl, s, f, "L373-L509", ["attribute.markerWidth"],
      "markerWidth ≤ 0 disables the marker."⟩,
    ⟨``empty_marker_not_produced, .impl, s, f, "L373-L509", ["painting.MarkerElement"],
      "A marker without visual children renders nothing."⟩,
    ⟨``marker_without_compiled_children, .impl, s, f, "L373-L509", [],
      "A marker whose children all fail to compile renders nothing."⟩,
    ⟨``user_space_unscaled, .impl, s, f, "L373-L509", ["attribute.markerUnits"],
      "markerUnits=userSpaceOnUse does not scale by the stroke width."⟩,
    ⟨``specified_overflow_wins, .impl, s, f, "L511-L516", ["masking.OverflowAndClipProperties"],
      "A specified overflow wins over the default."⟩,
    ⟨``unparsable_overflow_hidden, .impl, s, f, "L536-L552", ["masking.OverflowAndClipProperties"],
      "Unparsable overflow values fall back to hidden."⟩,
    ⟨``hidden_clips, .impl, s, f, "L373-L509", ["masking.OverflowAndClipProperties"],
      "overflow hidden/scroll clip the marker; visible does not."⟩,
    ⟨``zero_view_box_invalid, .impl, s, f, "L554-L559", ["coords.ViewBoxAttribute"],
      "A zero-width viewBox is invalid."⟩,
    ⟨``singular_clip_viewport, .impl, s, f, "L561-L566", [],
      "A singular viewBox transform clips to the marker viewport."⟩,
    ⟨``reset_display_all, .impl, s, f, "L568-L577", ["painting.MarkerElement"],
      "Marker content is displayed regardless of its own display state."⟩,
    ⟨``reset_display_keeps_size, .impl, s, f, "L568-L577", [],
      "Resetting display state visits every node."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerMarkers
