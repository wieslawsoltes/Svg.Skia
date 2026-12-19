import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Painting.Markers

/-!
  # SVG 1.1 §11.6.2–11.6.3 `marker` element sizing/orientation and the marker properties

  * `markerWidth`/`markerHeight`: negative is an error, zero disables rendering of the marker;
  * `orient="auto"`: the marker x-axis bisects the in/out tangents at an interior vertex, and
    follows the only available tangent at a path's first/last vertex;
  * `marker-start|mid|end`: `none` draws nothing, a valid reference draws that marker at the
    corresponding vertices, and an invalid reference (missing or not a `marker`) draws nothing.
-/

namespace SvgSkiaLean.Spec.Painting.MarkerProperties
open SvgSkiaLean.Spec.Painting.Markers
open SvgSkiaLean.Core.Models.Geometry

def markerSizeStatus (w h : Rat) : Option Bool :=
  if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem marker_size_status (w h : Rat) :
    (markerSizeStatus w h = none ↔ (w < 0 ∨ h < 0)) ∧ markerSizeStatus 0 3 = some false ∧
    markerSizeStatus 3 3 = some true := by
  refine ⟨?_, by decide, by decide⟩
  unfold markerSizeStatus; split <;> simp_all

/-- Marker x-axis direction for `orient="auto"` from the optional in/out tangents. -/
def vertexDirection : Option Point → Option Point → Option Point
  | some u, some v => some (autoDirection u v)
  | some u, none => some u
  | none, some v => some v
  | none, none => none

theorem orient_auto_directions (u v : Point) :
    vertexDirection (some u) (some v) = some (autoDirection u v) ∧
    vertexDirection (some u) none = some u ∧ vertexDirection none (some v) = some v := by
  simp [vertexDirection]

inductive MarkerRef | none | valid (id : String) | invalid
  deriving DecidableEq, Repr

/-- Markers drawn on a path with `n` vertices for the given start/mid/end references. -/
def markersDrawn (rs rm re : MarkerRef) (n : Nat) : List (MarkerKind × String) :=
  (allMarkers n).filterMap fun k =>
    match (match k with | .start => rs | .mid => rm | .stop => re) with
    | .valid id => some (k, id)
    | _ => none

theorem marker_reference_rules :
    markersDrawn .none (.valid "m") .none 4 = [(.mid, "m"), (.mid, "m")] ∧
    markersDrawn (.valid "s") .invalid (.valid "e") 3 = [(.start, "s"), (.stop, "e")] ∧
    markersDrawn .invalid .invalid .invalid 5 = [] ∧
    markersDrawn (.valid "a") (.valid "a") (.valid "a") 2 = [(.start, "a"), (.stop, "a")] := by
  decide

/-- The marker property governing vertices of kind `k`. -/
def refFor (rs rm re : MarkerRef) : MarkerKind → MarkerRef
  | .start => rs
  | .mid => rm
  | .stop => re

/-- Soundness: a marker is drawn at a vertex only through a valid reference of the property
  governing that vertex, and it is exactly the referenced `marker`; so `none` and invalid
  references draw nothing. -/
theorem markers_drawn_sound (rs rm re : MarkerRef) (n : Nat) (k : MarkerKind) (id : String)
    (h : (k, id) ∈ markersDrawn rs rm re n) : refFor rs rm re k = .valid id := by
  simp only [markersDrawn, List.mem_filterMap] at h
  obtain ⟨k', -, hk⟩ := h
  cases k' <;> simp only at hk <;> split at hk <;> simp only [Option.some.injEq, Prod.mk.injEq,
    reduceCtorEq] at hk <;> obtain ⟨rfl, rfl⟩ := hk <;> simp_all [refFor]

theorem markers_none_or_invalid_draw_nothing (rs rm re : MarkerRef) (n : Nat) (k : MarkerKind)
    (h : refFor rs rm re k = .none ∨ refFor rs rm re k = .invalid) (id : String) :
    (k, id) ∉ markersDrawn rs rm re n := by
  intro hm
  have := markers_drawn_sound rs rm re n k id hm
  rcases h with h | h <;> rw [h] at this <;> cases this

/-- Completeness: a valid reference draws its marker at every vertex it governs. -/
theorem markers_valid_drawn (rs rm re : MarkerRef) (n : Nat) (k : MarkerKind) (id : String)
    (hk : k ∈ allMarkers n) (h : refFor rs rm re k = .valid id) :
    (k, id) ∈ markersDrawn rs rm re n := by
  simp only [markersDrawn, List.mem_filterMap]
  refine ⟨k, hk, ?_⟩
  cases k <;> simp_all [refFor]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let e := "spec:painting.html#MarkerElement"
  let p := "spec:painting.html#MarkerProperties"
  [ ⟨``marker_size_status, .spec, s, e, "-", ["painting.MarkerElement#1", "attribute.markerWidth"],
      "markerWidth/markerHeight: negative is an error, zero disables the marker."⟩,
    ⟨``orient_auto_directions, .spec, s, e, "-",
      ["painting.MarkerElement#2", "painting.MarkerElement#3", "painting.MarkerElement#4"],
      "orient=auto bisects in/out tangents, else follows the single available tangent."⟩,
    ⟨``marker_reference_rules, .spec, s, p, "-",
      ["painting.MarkerProperties#1", "painting.MarkerProperties#2", "painting.MarkerProperties#3",
       "painting.MarkerProperties#4", "painting.MarkersIntroduction#1", "linking.processingIRI#15"],
      "none and invalid marker references draw nothing; valid ones draw at their vertices."⟩,
    ⟨``markers_drawn_sound, .spec, s, p, "-",
      ["painting.MarkerProperties#3", "painting.MarkerProperties#2", "painting.MarkerProperties#4"],
      "For every path: drawn markers are exactly the validly referenced marker elements."⟩,
    ⟨``markers_none_or_invalid_draw_nothing, .spec, s, p, "-",
      ["painting.MarkerProperties#2", "painting.MarkerProperties#4", "linking.processingIRI#15"],
      "none or an invalid marker reference draws no marker at the governed vertices."⟩,
    ⟨``markers_valid_drawn, .spec, s, p, "-", ["painting.MarkerProperties#3"],
      "A valid marker reference draws that marker at every vertex it governs."⟩ ]

end SvgSkiaLean.Spec.Painting.MarkerProperties
