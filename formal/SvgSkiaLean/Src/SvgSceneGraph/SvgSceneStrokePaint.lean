import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs — `GetFillPaint`, `GetStrokePaint`,
  `CreateDash`, `IsValidStroke`

  SVG 1.1 §11.4:
  * stroking with a paint server must equal filling the stroke outline with that server:
    `GetStrokePaint` builds its shader with the very same `TryApplyPaintServer(element, server,
    opacity, skBounds, …)` call as `GetFillPaint` (same geometry bounds, same user space); only
    `Style = Stroke` differs, so Skia fills the stroke outline with the identical shader;
  * dash distances use the user agent's distance-along-a-path algorithm: `CreateDash` converts
    every dash length and the offset with the element's one `PathLengthNormalization`
    (`ToActualDistance`, the `pathLength` scale) and hands them to `SKPathEffect.CreateDash`,
    which measures along the outline from its start;
  * a negative `stroke-width` is an error: `IsValidStroke` requires a device width `> 0`, and
    `SvgSceneDocument` only creates a stroke payload when it holds, so no stroke is painted.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneStrokePaint

/-! ## Stroke paint = fill paint of the stroke outline -/

inductive Style | fill | stroke
  deriving DecidableEq, Repr

structure Paint (Sh : Type) where
  style : Style
  shader : Option Sh

/-- `TryApplyPaintServer(element, server, opacity, skBounds, …)` as an abstract function. -/
def fillPaint {Srv Sh : Type} (apply : Srv → Rat → Rat × Rat × Rat × Rat → Option Sh)
    (server : Srv) (opacity : Rat) (bounds : Rat × Rat × Rat × Rat) : Paint Sh :=
  { style := .fill, shader := apply server opacity bounds }

def strokePaint {Srv Sh : Type} (apply : Srv → Rat → Rat × Rat × Rat × Rat → Option Sh)
    (server : Srv) (opacity : Rat) (bounds : Rat × Rat × Rat × Rat) : Paint Sh :=
  { style := .stroke, shader := apply server opacity bounds }

/-- The stroke is painted with exactly the shader a fill of the same element geometry with the
    same paint server would use; only the painted outline (style) differs. -/
theorem stroke_shader_is_fill_shader {Srv Sh : Type}
    (apply : Srv → Rat → Rat × Rat × Rat × Rat → Option Sh) (srv : Srv) (o : Rat)
    (b : Rat × Rat × Rat × Rat) :
    (strokePaint apply srv o b).shader = (fillPaint apply srv o b).shader ∧
    { strokePaint apply srv o b with style := .fill } = fillPaint apply srv o b := ⟨rfl, rfl⟩

/-! ## Dashing -/

/-- `PathLengthNormalization.ToActualDistance`. -/
def toActual (actual specified : Rat) (d : Rat) : Rat :=
  if specified > 0 ∧ actual > 0 then d * (actual / specified) else d

/-- `CreateDash`: `none` for an empty list, a negative entry, or a zero sum; odd lists repeat. -/
def createDash (actual specified : Rat) (dashes : List Rat) (offset : Rat) :
    Option (List Rat × Rat) :=
  if dashes.isEmpty then none else
  let xs := dashes.map (toActual actual specified)
  if xs.any (· < 0) then none else
  if xs.foldr (· + ·) 0 ≤ 0 then none else
  some (if dashes.length % 2 ≠ 0 then xs ++ xs else xs, toActual actual specified offset)

/-- Every dash interval and the dash offset go through the same `pathLength` scale, so all
    distances are measured with one distance-along-a-path function. -/
theorem dash_distances_one_scale (actual specified : Rat) (dashes : List Rat) (offset : Rat)
    (iv : List Rat) (ph : Rat) (h : createDash actual specified dashes offset = some (iv, ph)) :
    (∀ x ∈ iv, ∃ d ∈ dashes, x = toActual actual specified d) ∧
    ph = toActual actual specified offset := by
  unfold createDash at h
  split at h; · simp at h
  simp only at h
  split at h; · simp at h
  split at h; · simp at h
  simp only [Option.some.injEq, Prod.mk.injEq] at h
  obtain ⟨rfl, rfl⟩ := h
  refine ⟨?_, rfl⟩
  intro x hx
  split at hx <;> simp_all <;> grind

/-- Without `pathLength`, the dash pattern is used in user units unchanged. -/
theorem no_path_length_identity (actual : Rat) (d : Rat) : toActual actual 0 d = d := by
  simp [toActual]

/-- A negative dash value disables dashing (solid stroke). -/
theorem negative_dash_disables (actual specified : Rat) (dashes : List Rat) (offset : Rat)
    (d : Rat) (hd : d ∈ dashes) (hneg : toActual actual specified d < 0) :
    createDash actual specified dashes offset = none := by
  unfold createDash
  have hne : dashes.isEmpty = false := by cases dashes <;> simp_all
  have hany : (dashes.map (toActual actual specified)).any (· < 0) = true := by
    simp only [List.any_map, List.any_eq_true, Function.comp, decide_eq_true_eq]
    exact ⟨d, hd, hneg⟩
  simp [hne, hany]

/-! ## Negative stroke width -/

/-- `IsValidStroke`: a paint server other than `none` and a device stroke width `> 0`. -/
def isValidStroke (hasServer : Bool) (width : Rat) : Bool := hasServer && decide (width > 0)

/-- `SvgSceneDocument`: the stroke payload exists only for a valid stroke. -/
def strokePayload {P : Type} (hasServer : Bool) (width : Rat) (payload : P) : Option P :=
  if isValidStroke hasServer width then some payload else none

/-- A negative (or zero) stroke width paints no stroke. -/
theorem nonpositive_width_no_stroke {P : Type} (s : Bool) (w : Rat) (p : P) (h : w ≤ 0) :
    strokePayload s w p = none := by
  have : ¬ (w > 0) := by grind
  simp [strokePayload, isValidStroke, this]

/-! ## Opacity clamping -/

/-- `AdjustSvgOpacity`: `Math.Min(Math.Max(opacity, 0f), 1f)`, applied when the paint is built. -/
def adjustSvgOpacity (o : Rat) : Rat := if o < 0 then 0 else if o > 1 then 1 else o

/-- Out-of-range opacity values are not errors: they are clamped into `[0, 1]` when used, and
    in-range values are kept. -/
theorem opacity_clamped_when_used (o : Rat) :
    0 ≤ adjustSvgOpacity o ∧ adjustSvgOpacity o ≤ 1 ∧
    (0 ≤ o → o ≤ 1 → adjustSvgOpacity o = o) := by
  unfold adjustSvgOpacity
  refine ⟨?_, ?_, ?_⟩ <;> (try intro h1 h2) <;> split <;> (try split) <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  [ ⟨``stroke_shader_is_fill_shader, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L224-L330",
      ["painting.StrokeProperties#3", "property.stroke"],
      "The stroke uses the same paint-server shader as a fill of the element geometry."⟩,
    ⟨``dash_distances_one_scale, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L182-L221",
      ["painting.StrokeProperties#2", "property.stroke-dasharray", "property.stroke-dashoffset"],
      "Dash lengths and offset are converted with the one pathLength normalisation."⟩,
    ⟨``no_path_length_identity, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L182-L221", ["property.stroke-dasharray"],
      "Without pathLength dash values are user units."⟩,
    ⟨``negative_dash_disables, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L182-L221", ["property.stroke-dasharray"],
      "A negative dash value disables dashing."⟩,
    ⟨``nonpositive_width_no_stroke, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L194-L200",
      ["painting.StrokeProperties#6", "property.stroke-width"],
      "A negative stroke-width paints no stroke."⟩,
    ⟨``opacity_clamped_when_used, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L168-L171",
      ["implnote.RangeClamping#2", "property.opacity", "property.fill-opacity"],
      "Out-of-range opacity values are clamped into [0, 1] when the paint is built."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneStrokePaint
