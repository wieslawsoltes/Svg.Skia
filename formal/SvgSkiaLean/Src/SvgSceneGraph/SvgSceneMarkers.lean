import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.cs — `AppendDirectMarkers`, `GetMarkerAngle`,
  `AverageAngles`, `TryCompileDirectMarkerNode`

  SVG 1.1 §11.6: `marker-start` is drawn at the first vertex, `marker-end` at the last and
  `marker-mid` at every other vertex; `none` draws nothing, an invalid reference draws nothing;
  `orient="auto"` points along the bisector of the incoming and outgoing tangents, or along the
  only tangent there is; a negative (or zero) `markerWidth`/`markerHeight` renders no marker.

  * `AppendDirectMarkers`: a property whose effective URI is `null` (`none`/absent) or whose
    `GetReference<SvgMarker>` is `null` adds no node; `marker-start` uses vertex `0`,
    `marker-mid` the vertices `1 … n-2` (only when `n > 2`), `marker-end` vertex `n-1`.
  * `GetMarkerAngle`: the switch on placement × available tangents; `AverageAngles(a, b) =
    a + NormalizeSignedAngle(b - a) / 2`.
  * `TryCompileDirectMarkerNode`: `markerWidth <= 0f || markerHeight <= 0f` → no marker node.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneMarkers

/-! ## Placement -/

/-- One marker property: its effective URI (`none` when `none`/absent) and the resolver
    `GetReference<SvgMarker>` (`none` when the target is missing or not a `marker`). -/
def resolveMarker {M : Type} (uri : Option String) (get : String → Option M) : Option M :=
  uri.bind get

/-- The `(vertex index, marker)` pairs `AppendDirectMarkers` compiles for `n` vertices. -/
def placements {M : Type} (n : Nat) (get : String → Option M)
    (startUri midUri endUri : Option String) : List (Nat × M) :=
  if n = 0 then [] else
  ((resolveMarker startUri get).map (fun m => [(0, m)])).getD [] ++
  (if n > 2 then ((resolveMarker midUri get).map
      (fun m => (List.range (n - 2)).map (fun i => (i + 1, m)))).getD [] else []) ++
  ((resolveMarker endUri get).map (fun m => [(n - 1, m)])).getD []

/-- `marker-start` → first vertex, `marker-end` → last vertex, `marker-mid` → every interior
    vertex, each with the referenced marker. -/
theorem start_mid_end_vertices {M : Type} (n : Nat) (hn : 2 < n) (get : String → Option M)
    (s m e : String) (ms mm me : M) (hs : get s = some ms) (hm : get m = some mm)
    (he : get e = some me) :
    placements n get (some s) (some m) (some e) =
      [(0, ms)] ++ (List.range (n - 2)).map (fun i => (i + 1, mm)) ++ [(n - 1, me)] := by
  have h0 : n ≠ 0 := by omega
  simp [placements, resolveMarker, hs, hm, he, h0, hn]

/-- `none` (no effective URI) draws no marker at the vertices it governs. -/
theorem none_draws_nothing {M : Type} (n : Nat) (get : String → Option M) :
    placements n get none none none = [] := by
  unfold placements; split <;> simp [resolveMarker]

/-- A reference to something that is not a `marker` (or to nothing) draws no marker. -/
theorem invalid_reference_draws_nothing {M : Type} (n : Nat) (get : String → Option M)
    (s m e : String) (hs : get s = none) (hm : get m = none) (he : get e = none) :
    placements n get (some s) (some m) (some e) = [] := by
  unfold placements; split <;> simp [resolveMarker, hs, hm, he]

/-- Every placed marker sits on an existing vertex. -/
theorem placements_on_vertices {M : Type} (n : Nat) (get : String → Option M)
    (s m e : Option String) : ∀ p ∈ placements n get s m e, p.1 < n := by
  intro p hp
  unfold placements at hp
  split at hp
  · simp at hp
  · simp only [List.mem_append] at hp
    rcases hp with (h | h) | h
    · cases h' : resolveMarker s get <;> simp_all; omega
    · split at h
      · cases h' : resolveMarker m get <;> simp_all
        obtain ⟨i, hi, rfl⟩ := h; simp; omega
      · simp at h
    · cases h' : resolveMarker e get <;> simp_all; omega

/-! ## The `marker` shorthand (`GetEffectiveMarkerReferenceUri`) -/

/-- An own cascaded marker declaration: `none`/`initial`, or a `url(...)`. -/
inductive Decl | none | url (u : String)

def declUri : Decl → Option String
  | .none => Option.none
  | .url u => some u

/-- `TryGetOwnMarkerReferenceDeclaration(element, longhand)` falls back to the own `marker`
    declaration; without either, the computed/attribute value (`fallback`) is used. -/
def effectiveUri (longhand shorthand : Option Decl) (fallback : Option String) : Option String :=
  match longhand with
  | some d => declUri d
  | Option.none =>
    match shorthand with
    | some d => declUri d
    | Option.none => fallback

/-- `marker: url(#m)` alone sets the marker of all three vertex classes to `#m`. -/
theorem marker_shorthand_applies_to_all (u : String) (fs fm fe : Option String) :
    effectiveUri Option.none (some (.url u)) fs = some u ∧
    effectiveUri Option.none (some (.url u)) fm = some u ∧
    effectiveUri Option.none (some (.url u)) fe = some u := ⟨rfl, rfl, rfl⟩

/-- `marker: none` alone removes the markers at all vertices. -/
theorem marker_shorthand_none (f : Option String) :
    effectiveUri Option.none (some .none) f = Option.none := rfl

/-! ## Orientation (`orient="auto"`) -/

inductive Placement | start | mid | finish

/-- `GetMarkerAngle`, over resolved tangent angles (`none` = no usable tangent). -/
def markerAngle (p : Placement) (incoming outgoing : Option Rat) (avg : Rat → Rat → Rat) : Rat :=
  match p, incoming, outgoing with
  | .start, _, some o => o
  | .start, some i, none => i
  | .finish, some i, _ => i
  | .finish, none, some o => o
  | .mid, some i, some o => avg i o
  | .mid, none, some o => o
  | .mid, some i, none => i
  | _, none, none => 0

/-- `NormalizeSignedAngle` for `|d| < 360` (the `%= 360f` is then the identity). -/
def normalizeSigned (d : Rat) : Rat :=
  if d > 180 then d - 360 else if d ≤ -180 then d + 360 else d

/-- `AverageAngles`. -/
def averageAngles (a b : Rat) : Rat := a + normalizeSigned (b - a) / 2

/-- With both tangents (the interior vertices), the marker uses `AverageAngles`. -/
theorem mid_uses_average (i o : Rat) :
    markerAngle .mid (some i) (some o) averageAngles = averageAngles i o := rfl

/-- `AverageAngles` is the bisector of the smaller angle between the two tangent directions
    (`atan2` angles lie in `(-180, 180]`): it turns from the incoming direction by half of the
    signed turn to the outgoing direction (modulo a full turn), never more than 90°. -/
theorem average_is_bisector (a b : Rat) (ha : -180 < a ∧ a ≤ 180) (hb : -180 < b ∧ b ≤ 180) :
    (2 * (averageAngles a b - a) = b - a ∨ 2 * (averageAngles a b - a) = b - a - 360 ∨
      2 * (averageAngles a b - a) = b - a + 360) ∧
    -90 < averageAngles a b - a ∧ averageAngles a b - a ≤ 90 := by
  unfold averageAngles normalizeSigned
  split <;> (try split) <;> constructor <;> grind

/-- Only an incoming tangent (e.g. the last vertex of an open path): follow it. -/
theorem only_incoming_follows_incoming (p : Placement) (i : Rat) (avg : Rat → Rat → Rat) :
    markerAngle p (some i) none avg = i := by cases p <;> rfl

/-- Only an outgoing tangent (e.g. the first vertex of an open path): follow it. -/
theorem only_outgoing_follows_outgoing (p : Placement) (o : Rat) (avg : Rat → Rat → Rat) :
    markerAngle p none (some o) avg = o := by cases p <;> rfl

/-! ## Marker viewport size -/

/-- `TryCompileDirectMarkerNode`: the marker is compiled only for positive width and height. -/
def compiles (markerWidth markerHeight : Rat) : Bool :=
  !(markerWidth ≤ 0 || markerHeight ≤ 0)

/-- A negative (or zero) `markerWidth`/`markerHeight` renders no marker. -/
theorem nonpositive_size_not_rendered (w h : Rat) (hw : w < 0 ∨ h < 0) : compiles w h = false := by
  rcases hw with hw | hw <;> simp [compiles] <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  [ ⟨``start_mid_end_vertices, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs", "L182-L295",
      ["painting.MarkerProperties#1", "painting.MarkerProperties#3", "painting.MarkersIntroduction#1",
       "property.marker-start", "property.marker-mid", "property.marker-end"],
      "marker-start/mid/end are drawn at the first/interior/last vertices with the referenced marker."⟩,
    ⟨``none_draws_nothing, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs", "L182-L295", ["painting.MarkerProperties#2"],
      "A marker property of none draws no marker."⟩,
    ⟨``invalid_reference_draws_nothing, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs", "L182-L295",
      ["painting.MarkerProperties#4", "linking.processingIRI#15"],
      "A marker reference to a missing or non-marker element draws no marker."⟩,
    ⟨``placements_on_vertices, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs", "L182-L295", ["painting.MarkerProperties"],
      "Markers are only placed on path vertices."⟩,
    ⟨``marker_shorthand_applies_to_all, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part07.cs", "L30-L100",
      ["painting.MarkerProperties#5", "property.marker"],
      "The marker shorthand supplies marker-start, marker-mid and marker-end."⟩,
    ⟨``marker_shorthand_none, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part07.cs", "L30-L100", ["painting.MarkerProperties#2"],
      "marker: none removes the markers at all vertices."⟩,
    ⟨``mid_uses_average, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs", "L57-L73", ["painting.MarkerElement#2"],
      "orient=auto at a vertex with incoming and outgoing tangents uses AverageAngles."⟩,
    ⟨``average_is_bisector, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs", "L156-L173", ["painting.MarkerElement#2", "attribute.orient"],
      "AverageAngles is the bisector of the angle between the incoming and outgoing tangents."⟩,
    ⟨``only_incoming_follows_incoming, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs", "L57-L73", ["painting.MarkerElement#3"],
      "With only an incoming tangent the marker follows it."⟩,
    ⟨``only_outgoing_follows_outgoing, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs", "L57-L73", ["painting.MarkerElement#4"],
      "With only an outgoing tangent the marker follows it."⟩,
    ⟨``nonpositive_size_not_rendered, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs", "L395-L402",
      ["painting.MarkerElement#1", "attribute.markerWidth"],
      "A negative markerWidth/markerHeight renders no marker."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneMarkers
