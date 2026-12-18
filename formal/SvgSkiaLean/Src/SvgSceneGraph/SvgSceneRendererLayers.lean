import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneRenderer.Part02.cs — layer bounds, clipping and save/restore

  `CreateTransformedPolygonPath`, `IsSelfOrAncestor`, `TryGetLocalLayerBounds`,
  `TryGetLocalFilterBounds`, `TryGetLocalVisualBounds` (stroke inflation), `ApplyLocalClipBounds`,
  `TryIntersect`, `HasPositiveArea`, `SaveLayerToCanvas`, `SaveFilterLayerToCanvas` and
  `RestoreNode` (restores exactly what `RenderBackgroundToCanvasCore` saved).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererLayers

/-- `CreateTransformedPolygonPath`: every point is mapped. -/
def mapPoints (f : Rat × Rat → Rat × Rat) (ps : List (Rat × Rat)) : List (Rat × Rat) := ps.map f

theorem map_points_length (f : Rat × Rat → Rat × Rat) (ps : List (Rat × Rat)) : (mapPoints f ps).length = ps.length := by
  simp [mapPoints]

/-- `IsSelfOrAncestor`: the node is on the descendant's parent chain (the chain starts at the
    descendant itself). -/
def selfOrAncestor (node : Nat) (chain : List Nat) : Bool := chain.contains node

theorem self_is_self_or_ancestor (n : Nat) (rest : List Nat) : selfOrAncestor n (n :: rest) = true := by
  simp [selfOrAncestor]

/-- Intervals `(lo, hi)` per axis stand for rectangles. -/
def positive (r : Rat × Rat) : Bool := decide (r.1 < r.2)

theorem positive_empty (a : Rat) : positive (a, a) = false := by simp [positive]

/-- `TryIntersect`. -/
def intersect (b : Rat × Rat) (clip : Option (Rat × Rat)) : Option (Rat × Rat) :=
  match clip with
  | none => none
  | some c =>
    if !positive b then none
    else
      let lo := max b.1 c.1
      let hi := min b.2 c.2
      some (if lo < hi then (lo, hi) else (0, 0))

theorem intersect_inside (b c r : Rat × Rat) (h : intersect b (some c) = some r) (hp : positive r = true) :
    b.1 ≤ r.1 ∧ r.2 ≤ b.2 ∧ c.1 ≤ r.1 ∧ r.2 ≤ c.2 := by
  unfold intersect at h
  simp only at h
  split at h
  · simp at h
  · simp only [Option.some.injEq] at h
    split at h
    · subst h
      refine ⟨?_, ?_, ?_, ?_⟩
      · rw [Rat.max_def]; split <;> grind
      · rw [Rat.min_def]; split <;> grind
      · rw [Rat.max_def]; split <;> grind
      · rw [Rat.min_def]; split <;> grind
    · subst h; simp [positive] at hp

theorem intersect_no_clip (b : Rat × Rat) : intersect b none = none := rfl

/-- `ApplyLocalClipBounds`: overflow, clip and inner clip are applied in turn. -/
def applyClip (b : Rat × Rat) (c : Option (Rat × Rat)) : Rat × Rat := (intersect b c).getD b

def applyClips (b : Rat × Rat) (overflow clip inner : Option (Rat × Rat)) : Rat × Rat :=
  applyClip (applyClip (applyClip b overflow) clip) inner

theorem apply_clips_none (b : Rat × Rat) : applyClips b none none none = b := rfl

/-- `TryGetLocalVisualBounds`: positive strokes inflate the bounds by half the width. -/
def inflate (b : Rat × Rat) (strokeWidth scale : Rat) : Rat × Rat :=
  if positive b && decide (0 < strokeWidth) then (b.1 - strokeWidth / 2 * scale, b.2 + strokeWidth / 2 * scale) else b

theorem inflate_contains (b : Rat × Rat) (w s : Rat) (hw : 0 ≤ w) (hs : 0 ≤ s) :
    (inflate b w s).1 ≤ b.1 ∧ b.2 ≤ (inflate b w s).2 := by
  unfold inflate
  split
  · have : 0 ≤ w / 2 * s := Rat.mul_nonneg (by have := hw; grind) hs
    constructor <;> simp <;> grind
  · exact ⟨Rat.le_refl, Rat.le_refl⟩

theorem inflate_no_stroke (b : Rat × Rat) (s : Rat) : inflate b 0 s = b := by simp [inflate]

/-- `TryGetLocalFilterBounds`: the filter clip, else the inverted global clip. -/
def filterBounds (filterClip : Option Nat) (global : Bool) (globalClip : Option Nat) (invertible : Bool) : Option Nat :=
  match filterClip with
  | some c => some c
  | none => if global && invertible then globalClip else none

theorem filter_bounds_clip (c : Nat) (g : Bool) (gc : Option Nat) (i : Bool) : filterBounds (some c) g gc i = some c := rfl

theorem filter_bounds_singular (gc : Option Nat) : filterBounds none true gc false = none := rfl

/-- `TryGetLocalLayerBounds`: hidden subtrees contribute empty bounds successfully. -/
def layerBounds (hidden : Bool) (filter : Option (Option Nat)) (content : Option Nat) : Option (Option Nat) :=
  if hidden then some none else
  match filter with
  | some fb => fb.map some
  | none => content.map some

theorem layer_bounds_hidden (f : Option (Option Nat)) (c : Option Nat) : layerBounds true f c = some none := rfl

theorem layer_bounds_filter_fails (c : Option Nat) : layerBounds false (some none) c = none := rfl

/-- `SaveLayerToCanvas`: bounded only with a positive rectangle. -/
def bounded (b : Option (Rat × Rat)) : Bool := match b with | some r => positive r | none => false

theorem save_layer_unbounded_empty (a : Rat) : bounded (some (a, a)) = false := by simp [bounded, positive]

/-- `SaveFilterLayerToCanvas`: the global layer needs an invertible total transform; it pushes one
    extra save. -/
def filterSaves (global invertible : Bool) : Nat × Bool := if global && invertible then (2, true) else (1, false)

theorem filter_saves_local (i : Bool) : filterSaves false i = (1, false) := rfl

/-- `RestoreNode` balances the saves of `RenderBackgroundToCanvasCore`. -/
def saves (mask opacity filter blend isolation globalLayer : Bool) : Nat :=
  1 + (if isolation then 1 else 0) + (if blend then 1 else 0) + (if mask then 1 else 0) + (if opacity then 1 else 0) +
    (if filter then (if globalLayer then 2 else 1) else 0)

def restores (mask opacity filter blend isolation globalLayer : Bool) : Nat :=
  (if filter then 1 + (if globalLayer then 1 else 0) else 0) + (if opacity then 1 else 0) + (if mask then 1 else 0) +
    (if blend then 1 else 0) + (if isolation then 1 else 0) + 1

theorem restore_balances (m o f b i g : Bool) : restores m o f b i g = saves m o f b i g := by
  cases m <;> cases o <;> cases f <;> cases b <;> cases i <;> cases g <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRenderer"
  let f := "src/Svg.SceneGraph/SvgSceneRenderer.Part02.cs"
  [ ⟨``map_points_length, .impl, s, f, "L13-L50", ["coords.TransformAttribute"], "Transformed polygons keep their points."⟩,
    ⟨``self_is_self_or_ancestor, .impl, s, f, "L52-L63", [], "A node is its own ancestor-or-self."⟩,
    ⟨``layer_bounds_hidden, .impl, s, f, "L65-L111", ["property.display"], "Hidden subtrees have empty layer bounds."⟩,
    ⟨``layer_bounds_filter_fails, .impl, s, f, "L65-L111", ["filters.FilterEffectsRegion"], "Unknown filter bounds give no layer bounds."⟩,
    ⟨``filter_bounds_clip, .impl, s, f, "L113-L131", ["filters.FilterEffectsRegion"], "The filter region bounds the filter layer."⟩,
    ⟨``filter_bounds_singular, .impl, s, f, "L113-L131", ["filters.FilterEffectsRegion"], "Singular transforms give no global filter bounds."⟩,
    ⟨``inflate_contains, .impl, s, f, "L133-L165", ["painting.StrokeProperties"], "Stroke inflation contains the geometry."⟩,
    ⟨``inflate_no_stroke, .impl, s, f, "L133-L165", ["painting.StrokeProperties"], "Without stroke the bounds are unchanged."⟩,
    ⟨``apply_clips_none, .impl, s, f, "L167-L183", ["masking.OverflowAndClipProperties"], "Without clips the bounds are unchanged."⟩,
    ⟨``intersect_inside, .impl, s, f, "L185-L201", ["masking.OverflowAndClipProperties"], "Intersections lie within both rectangles."⟩,
    ⟨``intersect_no_clip, .impl, s, f, "L185-L201", [], "No clip means no intersection."⟩,
    ⟨``positive_empty, .impl, s, f, "L203-L206", [], "Degenerate rectangles have no area."⟩,
    ⟨``save_layer_unbounded_empty, .impl, s, f, "L208-L218", [], "Empty layer bounds save an unbounded layer."⟩,
    ⟨``filter_saves_local, .impl, s, f, "L220-L251", ["property.filter"], "Local filter layers push one save."⟩,
    ⟨``restore_balances, .impl, s, f, "L262-L308", [], "Restores balance the saves of a node."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererLayers
