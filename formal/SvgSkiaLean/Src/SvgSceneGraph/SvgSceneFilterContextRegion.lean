import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — region predicates and clip accessors

  Shared model of the `float`/`SKRect` predicates the filter context gates on:
  `IsFinite`, `IsUsableRegion` (finite edges, strictly positive extent), `IsAxisAlignedScaleTranslate`,
  `TryConvertUnit` (a primitive subregion attribute is used only when it parses to a finite unit),
  plus the clip accessors `GlobalClip`, `CanReuseFilterPaintAcrossTargets`, `GetFilterClip` and the
  default-region set-up `TryInitializeTransparentBlackFilterRegion`.

  SVG 1.1 §15.7: a filter region with a zero or negative width/height disables the effect.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextRegion

/-- A single-precision value: finite (modelled exactly as a rational), NaN, or ±∞. -/
inductive Fl
  | fin (r : Rat)
  | nan
  | inf (pos : Bool)
  deriving DecidableEq, Repr

/-- `IsFinite`: `!float.IsNaN(value) && !float.IsInfinity(value)`. -/
def Fl.isFinite : Fl → Bool
  | .fin _ => true
  | _ => false

/-- `SKRect` as left/top/right/bottom. -/
structure Rect where
  l : Fl
  t : Fl
  r : Fl
  b : Fl
  deriving DecidableEq, Repr

/-- `IsUsableRegion`: four finite edges, `Width > 0` and `Height > 0`. -/
def usable (x : Rect) : Bool :=
  x.l.isFinite && x.t.isFinite && x.r.isFinite && x.b.isFinite &&
    match x.l, x.t, x.r, x.b with
    | .fin l, .fin t, .fin r, .fin b => decide (0 < r - l) && decide (0 < b - t)
    | _, _, _, _ => false

/-- A usable region has four finite edges and a strictly positive extent on both axes. -/
theorem usable_iff (x : Rect) :
    usable x = true ↔ ∃ l t r b, x = ⟨.fin l, .fin t, .fin r, .fin b⟩ ∧ l < r ∧ t < b := by
  obtain ⟨l, t, r, b⟩ := x
  cases l <;> cases t <;> cases r <;> cases b <;>
    simp [usable, Fl.isFinite] <;> constructor <;> intro h <;> grind

/-- Any NaN/∞ edge makes the region unusable, whatever the other edges are. -/
theorem nonfinite_edge_unusable (x : Rect) (h : x.l.isFinite = false ∨ x.t.isFinite = false ∨
    x.r.isFinite = false ∨ x.b.isFinite = false) : usable x = false := by
  simp only [usable]
  rcases h with h | h | h | h <;> simp [h]

/-- `IsFinite` holds exactly for the finite values (NaN and both infinities are rejected). -/
theorem is_finite_iff (v : Fl) : v.isFinite = true ↔ ∃ r, v = .fin r := by
  cases v <;> simp [Fl.isFinite]

/-- `SKMatrix` skew components (the only ones `IsAxisAlignedScaleTranslate` reads). -/
structure Skew where
  skewX : Rat
  skewY : Rat

/-- `IsAxisAlignedScaleTranslate`: both skew terms are zero. -/
def axisAligned (m : Skew) : Bool := m.skewX == 0 && m.skewY == 0

theorem axis_aligned_iff (m : Skew) : axisAligned m = true ↔ m.skewX = 0 ∧ m.skewY = 0 := by
  simp [axisAligned]

/-- `TryConvertUnit`: a parsed unit is used only when its value is finite; parse failures and
    non-finite values both fall back (`none`). -/
def tryConvertUnit {U : Type} (parse : String → Option (U × Fl)) (s : String) : Option (U × Fl) :=
  match parse s with
  | some (u, v) => if v.isFinite then some (u, v) else none
  | none => none

/-- Whatever `TryConvertUnit` accepts carries a finite value, and it is the parser's own result. -/
theorem convert_unit_finite {U : Type} (parse : String → Option (U × Fl)) (s : String) (u : U) (v : Fl)
    (h : tryConvertUnit parse s = some (u, v)) : v.isFinite = true ∧ parse s = some (u, v) := by
  unfold tryConvertUnit at h
  split at h
  · rename_i u' v' hp
    split at h
    · simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl⟩ := h
      exact ⟨by assumption, hp⟩
    · simp at h
  · simp at h

/-- `GlobalClip`: the filter region mapped by the target transform, only on the global-layer path. -/
def globalClip {R : Type} (usesGlobalLayer : Bool) (mapRect : R → R) (region : R) : Option R :=
  if usesGlobalLayer then some (mapRect region) else none

theorem global_clip_only_with_global_layer {R : Type} (g : Bool) (m : R → R) (region c : R) :
    globalClip g m region = some c ↔ g = true ∧ c = m region := by
  cases g <;> simp [globalClip, eq_comm]

/-- `CanReuseFilterPaintAcrossTargets`. -/
def canReuse (usesTargetSourcePicture usesGlobalFeImageCoordinates : Bool) : Bool :=
  !usesTargetSourcePicture && !usesGlobalFeImageCoordinates

/-- A paint is shared across targets only when it neither captured the target's own source picture
    nor placed `feImage` content in global coordinates. -/
theorem reuse_iff (a b : Bool) : canReuse a b = true ↔ a = false ∧ b = false := by
  cases a <;> cases b <;> decide

/-- `GetFilterClip`: no clip when `feImage` uses global coordinates under a skewing transform. -/
def filterClip (usesGlobalFeImage : Bool) (m : Skew) (region : Rect) : Option Rect :=
  if usesGlobalFeImage && !axisAligned m then none else some region

theorem filter_clip_is_region (g : Bool) (m : Skew) (region c : Rect) (h : filterClip g m region = some c) :
    c = region := by
  unfold filterClip at h
  split at h <;> simp_all

theorem filter_clip_dropped_iff (g : Bool) (m : Skew) (region : Rect) :
    filterClip g m region = none ↔ g = true ∧ (m.skewX ≠ 0 ∨ m.skewY ≠ 0) := by
  cases g <;> simp [filterClip, axisAligned] <;> grind

/-- Filter region lengths: percentage or user number (stand-ins for `SvgUnit`). -/
inductive Len
  | pct (v : Rat)
  | num (v : Rat)
  deriving DecidableEq, Repr

inductive Units
  | userSpaceOnUse
  | objectBoundingBox
  deriving DecidableEq, Repr

/-- The attributes `TryInitializeTransparentBlackFilterRegion` reads off the (optional) filter. -/
structure FilterAttrs where
  x : Len
  y : Len
  width : Len
  height : Len
  filterUnits : Units
  primitiveUnits : Units

/-- The defaults applied when there is no `filter` element: `-10% -10% 120% 120%`, OBB filter units,
    user-space primitive units. -/
def defaultAttrs : FilterAttrs :=
  ⟨.pct (-10), .pct (-10), .pct 120, .pct 120, .objectBoundingBox, .userSpaceOnUse⟩

/-- `TryInitializeTransparentBlackFilterRegion`: `some region` (transparent-black mode on) or
    `none` (context invalid). `rectOf` stands for `TransformsService.CalculateRect`. -/
def initTransparentBlack (filter : Option FilterAttrs) (rectOf : FilterAttrs → Option Rect) :
    Option (Rect × Units × Units) :=
  let a := filter.getD defaultAttrs
  match rectOf a with
  | some r => some (r, a.filterUnits, a.primitiveUnits)
  | none => none

/-- With no filter element the region is computed from the SVG 1.1 defaults. -/
theorem transparent_black_defaults (rectOf : FilterAttrs → Option Rect) (r : Rect) (h : rectOf defaultAttrs = some r) :
    initTransparentBlack none rectOf = some (r, .objectBoundingBox, .userSpaceOnUse) := by
  unfold initTransparentBlack
  simp only [Option.getD_none]
  rw [h]
  rfl

/-- A region that cannot be computed leaves the context invalid; a computed one is used verbatim. -/
theorem transparent_black_region_from_calc (f : Option FilterAttrs) (rectOf : FilterAttrs → Option Rect) :
    (initTransparentBlack f rectOf).map (·.1) = rectOf (f.getD defaultAttrs) := by
  unfold initTransparentBlack
  simp only
  cases rectOf (f.getD defaultAttrs) <;> rfl

theorem usable_vectors :
    usable ⟨.fin 0, .fin 0, .fin 10, .fin 5⟩ = true ∧ usable ⟨.fin 0, .fin 0, .fin 0, .fin 5⟩ = false ∧
    usable ⟨.nan, .fin 0, .fin 10, .fin 5⟩ = false ∧ usable ⟨.fin 0, .fin 0, .inf true, .fin 5⟩ = false := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``usable_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L332-L338", ["filters.FilterEffectsRegion"],
      "IsUsableRegion accepts exactly the regions with finite edges and positive width and height."⟩,
    ⟨``nonfinite_edge_unusable, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L332-L338", ["filters.FilterEffectsRegion"],
      "A NaN or infinite edge makes a filter or primitive region unusable."⟩,
    ⟨``is_finite_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L326-L327", [],
      "IsFinite rejects NaN and both infinities and accepts every finite value."⟩,
    ⟨``axis_aligned_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L329-L330", [],
      "IsAxisAlignedScaleTranslate holds exactly when both skew terms are zero."⟩,
    ⟨``convert_unit_finite, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L340-L358", ["filters.FilterPrimitiveSubRegion"],
      "TryConvertUnit only accepts the parser's own unit and only when its value is finite."⟩,
    ⟨``global_clip_only_with_global_layer, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L113-L115", ["filters.FilterEffectsRegion"],
      "GlobalClip is the transformed filter region on the global-layer path and null otherwise."⟩,
    ⟨``reuse_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L117-L117", [],
      "A filter paint is reused across targets only without target source pictures or global feImage coordinates."⟩,
    ⟨``filter_clip_is_region, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L398-L403", ["filters.FilterEffectsRegion"],
      "GetFilterClip clips to the filter region whenever it clips at all."⟩,
    ⟨``filter_clip_dropped_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L398-L403", ["filters.FilterEffectsRegion"],
      "The clip is dropped exactly for global feImage coordinates under a skewing target transform."⟩,
    ⟨``transparent_black_defaults, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L405-L437",
      ["filters.FilterEffectsRegion", "attribute.filterUnits", "attribute.primitiveUnits"],
      "Without a filter element the transparent-black region uses -10%/-10%/120%/120% and OBB units."⟩,
    ⟨``transparent_black_region_from_calc, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L405-L437", ["filters.FilterEffectsRegion"],
      "TryInitializeTransparentBlackFilterRegion fails exactly when the region cannot be computed."⟩,
    ⟨``usable_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L332-L338", ["filters.FilterEffectsRegion"],
      "Zero-width and NaN/infinite regions are unusable; a positive finite region is usable."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextRegion
