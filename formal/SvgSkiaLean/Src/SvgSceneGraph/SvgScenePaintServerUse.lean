import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs — gradient/pattern paint servers in use

  SVG 1.1 §13:
  * gradients and patterns are referenced from `fill`/`stroke` and fill or stroke the element:
    `TryApplyPaintServer` builds the shader of the referenced `SvgLinearGradientServer`,
    `SvgRadialGradientServer` or `SvgPatternServer` and sets it on the fill or stroke paint;
  * the gradient vector is part of the element's geometry: with `objectBoundingBox` units the
    shader's local matrix is the bounding-box transform `[w 0 x; 0 h y]` (then
    `gradientTransform`), with `userSpaceOnUse` the element's user space is used as is;
  * stop offsets must not decrease: `AdjustStopColorPos` raises every offset to the running
    maximum;
  * a negative radial `r` or pattern `width`/`height` is an error: `CreateTwoPointConicalGradient`
    returns no shader for `radius < 0f`, `SvgPatternPaintStateResolver.TryCreate` fails for a
    non-positive tile, so that paint is not applied (element-local error handling).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintServerUse

/-! ## Stop offsets -/

/-- `AdjustStopColorPos` on the remaining offsets with the running maximum `m`. -/
def adjust (m : Rat) : List Rat → List Rat
  | [] => []
  | p :: ps => if p > m then p :: adjust p ps else m :: adjust m ps

/-- Every adjusted offset is at least the running maximum so far (no offset decreases). -/
theorem adjust_ge (m : Rat) : ∀ ps : List Rat, ∀ q ∈ adjust m ps, m ≤ q := by
  intro ps
  induction ps generalizing m with
  | nil => simp [adjust]
  | cons p ps ih =>
    intro q hq
    unfold adjust at hq
    split at hq
    · simp only [List.mem_cons] at hq
      rcases hq with rfl | hq
      · grind
      · have := ih p q hq; grind
    · simp only [List.mem_cons] at hq
      rcases hq with rfl | hq
      · grind
      · exact ih m q hq

/-- The adjusted offsets are non-decreasing. -/
theorem adjust_sorted (m : Rat) : ∀ ps : List Rat, (adjust m ps).Pairwise (· ≤ ·) := by
  intro ps
  induction ps generalizing m with
  | nil => simp [adjust]
  | cons p ps ih =>
    unfold adjust
    split
    · exact List.pairwise_cons.mpr ⟨adjust_ge p ps, ih p⟩
    · exact List.pairwise_cons.mpr ⟨adjust_ge m ps, ih m⟩

/-- An offset smaller than an earlier one is raised to it. -/
theorem smaller_offset_raised (a b : Rat) (h : b < a) (m : Rat) (hm : m < a) :
    adjust m [a, b] = [a, a] := by
  have h1 : a > m := hm
  have h2 : ¬ b > a := by grind
  simp [adjust, h1, h2]

/-! ## Gradient geometry -/

inductive Units | objectBoundingBox | userSpaceOnUse
  deriving DecidableEq, Repr

/-- The shader's local matrix as `(sx, sy, tx, ty)` (no `gradientTransform`). -/
def localMatrix (u : Units) (x y w h : Rat) : Rat × Rat × Rat × Rat :=
  match u with
  | .objectBoundingBox => (w, h, x, y)
  | .userSpaceOnUse => (1, 1, 0, 0)

def mapPoint (m : Rat × Rat × Rat × Rat) (px py : Rat) : Rat × Rat :=
  (m.1 * px + m.2.2.1, m.2.1 * py + m.2.2.2)

/-- `objectBoundingBox`: the gradient vector `(0,0)→(1,0)` becomes the element's own bbox edge
    — the element takes a copy of the gradient vector as part of its geometry. -/
theorem bbox_vector_in_element_geometry (x y w h : Rat) :
    mapPoint (localMatrix .objectBoundingBox x y w h) 0 0 = (x, y) ∧
    mapPoint (localMatrix .objectBoundingBox x y w h) 1 1 = (x + w, y + h) := by
  simp [mapPoint, localMatrix]; constructor <;> grind

/-- `userSpaceOnUse`: gradient coordinates are the element's user coordinates. -/
theorem user_space_identity (x y w h px py : Rat) :
    mapPoint (localMatrix .userSpaceOnUse x y w h) px py = (px, py) := by
  simp [mapPoint, localMatrix]; constructor <;> grind

/-! ## Referencing paint servers, and negative sizes -/

inductive Server | linear | radial | pattern
  deriving DecidableEq, Repr

/-- The paint gets the shader of the referenced server, when it can be built. -/
def applied (shader : Option Nat) : Option Nat := shader

/-- `CreateTwoPointConicalGradient`: no shader for a negative radius. -/
def radialShader (r : Rat) (s : Nat) : Option Nat := if r < 0 then none else some s

/-- `SvgPatternPaintStateResolver.TryCreate`: no tile for a non-positive width/height. -/
def patternShader (w h : Rat) (s : Nat) : Option Nat := if w ≤ 0 ∨ h ≤ 0 then none else some s

theorem negative_radius_not_painted (r : Rat) (s : Nat) (h : r < 0) :
    applied (radialShader r s) = none := by simp [applied, radialShader, h]

theorem negative_pattern_size_not_painted (w h : Rat) (s : Nat) (hw : w < 0 ∨ h < 0) :
    applied (patternShader w h s) = none := by
  have : w ≤ 0 ∨ h ≤ 0 := by grind
  simp [applied, patternShader, this]

/-- A valid referenced gradient or pattern fills/strokes the element with its shader. -/
theorem referenced_server_painted (r w h : Rat) (s : Nat) (hr : 0 ≤ r) (hw : 0 < w) (hh : 0 < h) :
    applied (radialShader r s) = some s ∧ applied (patternShader w h s) = some s := by
  have h1 : ¬ r < 0 := by grind
  have h2 : ¬ (w ≤ 0 ∨ h ≤ 0) := by grind
  simp [applied, radialShader, patternShader, h1, h2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  [ ⟨``adjust_sorted, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L456-L471",
      ["pservers.GradientStops#2", "attribute.offset"],
      "AdjustStopColorPos makes the stop offsets non-decreasing."⟩,
    ⟨``adjust_ge, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L456-L471", ["pservers.GradientStops#2"],
      "Each stop offset is at least every earlier offset."⟩,
    ⟨``smaller_offset_raised, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L456-L471", ["pservers.GradientStops#2"],
      "A stop offset smaller than an earlier one is raised to it."⟩,
    ⟨``bbox_vector_in_element_geometry, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs", "L265-L282",
      ["pservers.GradientsIntroduction#2", "attribute.gradientUnits"],
      "objectBoundingBox maps the gradient vector into the element's bounding box."⟩,
    ⟨``user_space_identity, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs", "L290-L298", ["pservers.GradientsIntroduction#2"],
      "userSpaceOnUse gradient coordinates are the element's user coordinates."⟩,
    ⟨``negative_radius_not_painted, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs", "L221-L226",
      ["pservers.RadialGradients#1", "attribute.r"],
      "A negative radial gradient radius yields no paint."⟩,
    ⟨``negative_pattern_size_not_painted, .impl, "Svg.Model/SvgPatternPaintStateResolver",
      "src/Svg.Model/Services/SvgPatternPaintStateResolver.cs", "L155-L159",
      ["pservers.Patterns#2"], "A negative pattern width/height yields no paint."⟩,
    ⟨``referenced_server_painted, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L430-L545",
      ["pservers.GradientsIntroduction#1", "pservers.Patterns#1", "property.fill"],
      "A referenced gradient or pattern fills/strokes the element with its shader."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintServerUse
