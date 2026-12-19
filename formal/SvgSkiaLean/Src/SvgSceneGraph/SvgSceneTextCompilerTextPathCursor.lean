import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part32.cs — text-path cursor and geometry helpers

  `NormalizeClosedPathDistance` (C# `%` truncates, a negative remainder is shifted by the path
  length; modelled on `Int` distances), `AdvanceTextPathPosition`, `GetTextPathCursorDistance`,
  `RotateTextPathTangent` (skipped within 0.001°, otherwise a rotation with `cos`/`sin` inputs),
  `TryGetTextPathPoint` (offset along the tangent normal), `TryProjectPointOntoTextPath`
  (first-sample fallback), `GetTextPathCodepointBoundaryIndex`, `CreateCodepointRangeText` and
  `ResolveTextPathChunkOffsets`. Path sampling and projection are opaque.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathCursor

/-- `NormalizeClosedPathDistance`. -/
def normalizeClosed (d L : Int) : Int :=
  if L ≤ 0 then d else if d.tmod L < 0 then d.tmod L + L else d.tmod L

/-- On a closed path every distance wraps into `[0, L)`. -/
theorem normalize_closed_range (d L : Int) (h : 0 < L) : 0 ≤ normalizeClosed d L ∧ normalizeClosed d L < L := by
  unfold normalizeClosed
  have h1 := Int.tmod_lt_of_pos d h
  have h2 := Int.lt_tmod_of_pos d h
  simp only [show ¬ L ≤ 0 by omega, ite_false]
  split <;> omega

/-- Distances already on the path are unchanged. -/
theorem normalize_closed_id (d L : Int) (h0 : 0 ≤ d) (h : d < L) : normalizeClosed d L = d := by
  have hL : ¬ L ≤ 0 := by omega
  simp [normalizeClosed, hL, Int.tmod_eq_of_lt h0 h]; omega

theorem normalize_closed_vectors : normalizeClosed (-30) 100 = 70 ∧ normalizeClosed 250 100 = 50 ∧
    normalizeClosed 7 0 = 7 := by decide

/-- `AdvanceTextPathPosition`: wrap on closed loops, then move only if a position exists. -/
def advancePosition (closed : Bool) (samples : Nat) (L d : Int) (pos : Int → Option (Int × Int))
    (cur : Int × Int) : Int × Int :=
  let d' := if samples > 1 ∧ closed then normalizeClosed d L else d
  (pos d').getD cur

theorem advance_position_missing (c : Bool) (n : Nat) (L d : Int) (cur : Int × Int) :
    advancePosition c n L d (fun _ => none) cur = cur := by simp [advancePosition]

/-- `GetTextPathCursorDistance`. -/
def cursorDistance (vertical : Bool) (pathLength textEnd : Rat) : Rat := if vertical then textEnd else pathLength

theorem cursor_distance_horizontal (L e : Rat) : cursorDistance false L e = L := rfl

/-- `RotateTextPathTangent`. -/
def absR (r : Rat) : Rat := if r < 0 then -r else r

def rotateTangent (t : Rat × Rat) (deg c s : Rat) : Rat × Rat :=
  if absR deg ≤ 1/1000 then t else (t.1 * c - t.2 * s, t.1 * s + t.2 * c)

/-- The rotation keeps the tangent length when `cos² + sin² = 1`. -/
theorem rotate_tangent_length (t : Rat × Rat) (deg c s : Rat) (h : c * c + s * s = 1) :
    (rotateTangent t deg c s).1 ^ 2 + (rotateTangent t deg c s).2 ^ 2 = t.1 ^ 2 + t.2 ^ 2 := by
  unfold rotateTangent; split
  · rfl
  · simp only
    have : (t.1 * c - t.2 * s) ^ 2 + (t.1 * s + t.2 * c) ^ 2 = (t.1 ^ 2 + t.2 ^ 2) * (c * c + s * s) := by grind
    rw [this, h]; grind

theorem rotate_tangent_tiny (t : Rat × Rat) (c s : Rat) : rotateTangent t (1/1000) c s = t := by
  have : absR (1/1000) ≤ 1/1000 := by decide +kernel
  simp [rotateTangent, this]

/-- `TryGetTextPathPoint`: the point moves along the (unnormalised) normal `(-ty, tx)`, which is
    perpendicular to the tangent. -/
def normal (t : Rat × Rat) : Rat × Rat := (-t.2, t.1)

theorem normal_perpendicular (t : Rat × Rat) : (normal t).1 * t.1 + (normal t).2 * t.2 = 0 := by
  simp [normal]; grind

def offsetPoint (raw n : Rat × Rat) (v : Rat) : Rat × Rat := (raw.1 + n.1 * v, raw.2 + n.2 * v)

theorem offset_point_zero (raw n : Rat × Rat) : offsetPoint raw n 0 = raw := by
  simp [offsetPoint]; ext <;> simp <;> grind

/-- `TryProjectPointOntoTextPath` fallback: first sample's distance. -/
def projectFallback (projected : Option (Rat × Rat)) (first : Option (Rat × Rat)) : Option (Rat × Rat) :=
  projected.or first

theorem project_fallback_empty : projectFallback none none = none ∧ projectFallback none (some (0, 3)) = some (0, 3) :=
  ⟨rfl, rfl⟩

/-- `GetTextPathCodepointBoundaryIndex`: first index holding the char offset, else −1. -/
def boundaryIndex (offsets : List Nat) (c : Nat) : Int :=
  match offsets.findIdx? (· = c) with | some i => i | none => -1

theorem boundary_index_sound (offsets : List Nat) (c : Nat) (i : Nat) (h : boundaryIndex offsets c = i) :
    ∃ hi : i < offsets.length, offsets[i] = c := by
  unfold boundaryIndex at h
  split at h
  · rename_i j hj
    have hji : j = i := by omega
    subst hji
    obtain ⟨hlt, hp, -⟩ := List.findIdx?_eq_some_iff_getElem.mp hj
    exact ⟨hlt, by simpa using hp⟩
  · omega

/-- `CreateCodepointRangeText`. -/
def rangeText (cps : List String) (start count : Int) : String :=
  if count ≤ 0 ∨ start < 0 then "" else String.join ((cps.drop start.toNat).take count.toNat)

theorem range_text_vector : rangeText ["a", "bc", "d"] 1 2 = "bcd" ∧ rangeText ["a"] 0 0 = "" ∧
    rangeText ["a"] (-1) 1 = "" := by decide +kernel

/-- `ResolveTextPathChunkOffsets`: `(horizontal, vertical)`. -/
def chunkOffsets (useCurrent : Bool) (currentX : Rat) (horizontalParentDy : Option Rat) : Rat × Rat :=
  (if useCurrent then currentX else 0, horizontalParentDy.getD 0)

theorem chunk_offsets_defaults (x : Rat) : chunkOffsets false x none = (0, 0) ∧ (chunkOffsets true x none).1 = x := by
  simp [chunkOffsets]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part32.cs"
  let tp := ["text.TextpathLayoutRules"]
  [ ⟨``rotate_tangent_length, .impl, s, f, "L21-L34", ["attribute.rotate"], "RotateTextPathTangent preserves the tangent length."⟩,
    ⟨``range_text_vector, .impl, s, f, "L36-L61", [], "CreateCodepointRangeText concatenates the code point slice."⟩,
    ⟨``boundary_index_sound, .impl, s, f, "L137-L148", [], "GetTextPathCodepointBoundaryIndex returns an index holding the offset."⟩,
    ⟨``cursor_distance_horizontal, .impl, s, f, "L150-L151", tp, "Horizontal text paths move the cursor by the path length."⟩,
    ⟨``advance_position_missing, .impl, s, f, "L153-L174", tp, "AdvanceTextPathPosition keeps the cursor without a path position."⟩,
    ⟨``project_fallback_empty, .impl, s, f, "L186-L201", tp, "Projection falls back to the first path sample."⟩,
    ⟨``normal_perpendicular, .impl, s, f, "L203-L220", tp, "Text-path vertical offsets move along the normal."⟩,
    ⟨``normalize_closed_range, .impl, s, f, "L231-L242", tp, "Closed-path distances wrap into [0, length)."⟩,
    ⟨``normalize_closed_id, .impl, s, f, "L231-L242", tp, "Distances on the path are unchanged by wrapping."⟩,
    ⟨``chunk_offsets_defaults, .impl, s, f, "L244-L270", tp ++ ["attribute.dy"], "Text-path chunk offsets default to 0."⟩,
    ⟨``rotate_tangent_tiny, .impl, s, f, "L21-L34", ["attribute.rotate"], "Rotations within 0.001 degrees are skipped."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathCursor
