import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs — text drawing entry points and paint phases

  `TryDrawSimpleScaledTextLengthRun` (`lengthAdjust="spacingAndGlyphs"`: the font is scaled by
  `textLength / natural` and the run advances by exactly `textLength`),
  `IsFinitePositionedTextBlobCoordinate`, `EstimateGeometryBounds`, `DrawText` / `CreateClipPath`
  (start at the first `x`/`y` or 0; an empty geometry has no clip path), `DrawTextBase` (fast
  layouts tried in order, baseline shift removed again), `TryAppendSequentialTextRunsClipPath`,
  `PushTextCommandSource` / `ResolveTextCommandSourceElement` (an anonymous text inside `<a>`
  reports the anchor), `ShouldDrawDecorationKind` (decoration pass filter), `GetTextPaintPhase`
  (`paint-order`: every order is a permutation of fill, stroke and decorations) and
  `ShouldDrawTextPaintPhase`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDrawing

/-- `TryDrawSimpleScaledTextLengthRun`: scale and resulting advance (`none` = not applicable). -/
def absR (r : Rat) : Rat := if r < 0 then -r else r

def scaledRun (eligible : Bool) (natural specified : Rat) : Option (Rat × Rat) :=
  if !eligible || natural ≤ 3/2 || absR (natural - specified) ≤ 3/2 then none
  else if specified / natural ≤ 0 then none
  else some (specified / natural, specified)

/-- The scaled run is exactly `textLength` wide. -/
theorem scaled_run_width (e : Bool) (n s k a : Rat) (h : scaledRun e n s = some (k, a)) : n * k = a ∧ a = s := by
  unfold scaledRun at h
  split at h
  · simp at h
  · rename_i h1
    split at h
    · simp at h
    · simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl⟩ := h
      have : n ≠ 0 := by simp at h1; grind
      constructor <;> grind

/-- `IsFinitePositionedTextBlobCoordinate` (`none` = NaN or infinite). -/
def finite (v : Option Rat) : Bool := v.isSome

theorem finite_nan : finite none = false ∧ finite (some 0) = true := ⟨rfl, rfl⟩

/-- `EstimateGeometryBounds` / `DrawText` / `CreateClipPath`: the first `x`/`y`, else 0. -/
def startPos (xs ys : List Rat) : Rat × Rat := (xs.head?.getD 0, ys.head?.getD 0)

theorem start_pos_default : startPos [] [] = (0, 0) := rfl

theorem start_pos_first (x y : Rat) (xs ys : List Rat) : startPos (x :: xs) (y :: ys) = (x, y) := rfl

theorem start_pos_draw (xs : List Rat) (y : Rat) : (startPos xs [y]).2 = y := rfl

/-- `CreateClipPath`: no clip for empty geometry or an empty path. -/
def clipPath (geometryEmpty pathEmpty : Bool) : Bool := !geometryEmpty && !pathEmpty

theorem clip_path_empty_geometry (p : Bool) : clipPath true p = false := rfl

/-- `DrawTextBase`: shared inline-size, wrapped textLength, flattened textLength, rotated SVG
    font, sequential runs, else the node traversal; the baseline shift is removed afterwards. -/
inductive Path | shared | wrapped | flattened | rotatedSvgFont | sequential | nodes
  deriving DecidableEq, Repr

def drawPath (shared wrapped flattened rotated sequential : Bool) : Path :=
  if shared then .shared else if wrapped then .wrapped else if flattened then .flattened
  else if rotated then .rotatedSvgFont else if sequential then .sequential else .nodes

theorem draw_path_fallback : drawPath false false false false false = .nodes ∧ drawPath true true true true true = .shared :=
  ⟨rfl, rfl⟩

def unshift (shift : Rat) (body : Rat → Rat) (cur : Rat) : Rat := body (cur + shift) - shift

theorem unshift_translation (s d c : Rat) : unshift s (· + d) c = c + d := by simp [unshift]; grind

/-- `TryAppendSequentialTextRunsClipPath`: barriers or failed collection abort. -/
def sequentialClip (barriers collected : Bool) : Bool := !barriers && collected

theorem sequential_clip_barrier (c : Bool) : sequentialClip true c = false := rfl

/-- `ResolveTextCommandSourceElement`: an id-less text directly inside `<a>` reports the anchor. -/
def commandSource (hasId parentIsAnchor : Bool) : Bool := !hasId && parentIsAnchor

theorem command_source_with_id (p : Bool) : commandSource true p = false := rfl

/-- `PushTextCommandSource` uses the resolved source's address key. -/
def pushedSource {E : Type} (text anchor : E) (hasId parentIsAnchor : Bool) : E :=
  if commandSource hasId parentIsAnchor then anchor else text

theorem pushed_source_anchor {E : Type} (t a : E) : pushedSource t a false true = a := rfl

/-- `ShouldDrawDecorationKind`: everything without a filter, else the filtered kinds. -/
def shouldDrawKind (filter : Option Nat) (kind : Nat) : Bool :=
  match filter with | none => true | some f => (f &&& kind) != 0

theorem should_draw_no_filter (k : Nat) : shouldDrawKind none k = true := rfl

theorem should_draw_filtered : shouldDrawKind (some 6) 8 = false ∧ shouldDrawKind (some 6) 2 = true := by decide

/-- `GetTextPaintPhase`. -/
inductive Order | normal | fillMarkersStroke | strokeFillMarkers | strokeMarkersFill | markersFillStroke | markersStrokeFill
  deriving DecidableEq, Repr

inductive Phase | fill | stroke | decorations
  deriving DecidableEq, Repr

def phase : Order → Nat → Phase
  | .fillMarkersStroke, 0 => .fill | .fillMarkersStroke, 1 => .decorations | .fillMarkersStroke, _ => .stroke
  | .strokeFillMarkers, 0 => .stroke | .strokeFillMarkers, 1 => .fill | .strokeFillMarkers, _ => .decorations
  | .strokeMarkersFill, 0 => .stroke | .strokeMarkersFill, 1 => .decorations | .strokeMarkersFill, _ => .fill
  | .markersFillStroke, 0 => .decorations | .markersFillStroke, 1 => .fill | .markersFillStroke, _ => .stroke
  | .markersStrokeFill, 0 => .decorations | .markersStrokeFill, 1 => .stroke | .markersStrokeFill, _ => .fill
  | .normal, 0 => .fill | .normal, 1 => .stroke | .normal, _ => .decorations

/-- Every `paint-order` paints fill, stroke and the decoration (markers) slot exactly once. -/
theorem phase_permutation (o : Order) :
    [phase o 0, phase o 1, phase o 2].Nodup ∧ ∀ p : Phase, p ∈ [phase o 0, phase o 1, phase o 2] := by
  cases o <;> refine ⟨by decide, fun p => by cases p <;> decide⟩

/-- `ShouldDrawTextPaintPhase`. -/
def shouldDraw (p : Phase) (fill stroke deco : Bool) : Bool :=
  match p with | .fill => fill | .stroke => stroke | .decorations => deco

theorem should_draw_only_included (p : Phase) : shouldDraw p false false false = false := by cases p <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs"
  [ ⟨``scaled_run_width, .impl, s, f, "L21-L85", ["attribute.textLength", "attribute.lengthAdjust"], "Scaled textLength runs are exactly textLength wide."⟩,
    ⟨``finite_nan, .impl, s, f, "L87-L88", [], "NaN and infinite coordinates are rejected."⟩,
    ⟨``start_pos_default, .impl, s, f, "L96-L105", ["attribute.x", "attribute.y"], "Geometry estimation starts at the first x/y or 0."⟩,
    ⟨``start_pos_first, .impl, s, f, "L107-L133", ["attribute.x", "attribute.y"], "DrawText starts at the first x and y."⟩,
    ⟨``clip_path_empty_geometry, .impl, s, f, "L135-L182", ["element.clipPath"], "Text with empty geometry has no clip path."⟩,
    ⟨``unshift_translation, .impl, s, f, "L184-L268", ["property.baseline-shift"], "DrawTextBase removes its baseline shift from the cursor."⟩,
    ⟨``sequential_clip_barrier, .impl, s, f, "L270-L331", ["element.clipPath"], "Barriers disable the sequential clip path."⟩,
    ⟨``pushed_source_anchor, .impl, s, f, "L344-L352", ["element.a"], "Commands of an anonymous text in <a> are attributed to the link."⟩,
    ⟨``command_source_with_id, .impl, s, f, "L354-L359", ["element.a"], "Text with an id is its own command source."⟩,
    ⟨``should_draw_filtered, .impl, s, f, "L413-L414", ["property.text-decoration"], "The decoration pass draws only filtered kinds."⟩,
    ⟨``phase_permutation, .impl, s, f, "L416-L457", ["text.TextDecorationProperties"], "Every paint-order is a permutation of fill, stroke and decorations."⟩,
    ⟨``should_draw_only_included, .impl, s, f, "L459-L472", [], "Excluded phases are not drawn."⟩,
    ⟨``draw_path_fallback, .impl, s, f, "L184-L268", [], "DrawTextBase falls back to the node traversal."⟩,
    ⟨``start_pos_draw, .impl, s, f, "L107-L133", ["attribute.y"], "DrawText uses the first y."⟩,
    ⟨``should_draw_no_filter, .impl, s, f, "L413-L414", ["property.text-decoration"], "Without a filter every decoration kind is drawn."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDrawing
