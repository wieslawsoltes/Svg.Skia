import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/GeometryHitTestService.cs — public hit-test queries

  The public entry points map the pointer into local space (`TryMapToLocal`), then test the
  flattened geometry. A singular transform never hits; a stroke with a non-positive width never
  hits; stroke tolerance is `max(width / 2, 0.5)`. Clip-path hit testing walks the referenced
  clip chain and the local `PathClip` list (SVG 1.1 §14.3.5, §16.6 hit-testing).

  Geometry predicates (local fill, local stroke, segment-in-rect) are parameters: the laws are
  about how the queries combine them, not about float rounding.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestQueries

abbrev Pt := Rat × Rat

/-- `SKMatrix` as seen by `TryMapToLocal`: identity, invertible (with its inverse), singular. -/
inductive Xf where
  | identity
  | invertible (inv : Pt → Pt)
  | singular

/-- `TryMapToLocal` (L102-L118). -/
def tryMapToLocal (p : Pt) : Xf → Option Pt
  | .identity => some p
  | .invertible inv => some (inv p)
  | .singular => none

theorem map_identity (p : Pt) : tryMapToLocal p .identity = some p := rfl

theorem map_singular (p : Pt) : tryMapToLocal p .singular = none := rfl

/-- `ContainsFill` (L31-L39). -/
def containsFill (fillLocal : Pt → Bool) (xf : Xf) (p : Pt) : Bool :=
  match tryMapToLocal p xf with
  | none => false
  | some q => fillLocal q

theorem fill_singular_misses (f : Pt → Bool) (p : Pt) : containsFill f .singular p = false := rfl

theorem fill_identity_local (f : Pt → Bool) (p : Pt) : containsFill f .identity p = f p := rfl

/-- `MinStrokeTolerance` and the stroke tolerance `max(w / 2, 0.5)`. -/
def tolerance (w : Rat) : Rat := max (w / 2) (1 / 2)

theorem tolerance_at_least_min (w : Rat) : 1 / 2 ≤ tolerance w := by
  unfold tolerance; rw [Rat.max_def]; split <;> grind

/-- `ContainsStroke(path, point, transform, width)` (L41-L49). -/
def containsStroke (strokeLocal : Pt → Rat → Bool) (xf : Xf) (p : Pt) (w : Rat) : Bool :=
  if w ≤ 0 then false
  else match tryMapToLocal p xf with
    | none => false
    | some q => strokeLocal q (tolerance w)

theorem stroke_nonpositive_width_misses (g : Pt → Rat → Bool) (xf : Xf) (p : Pt) (w : Rat)
    (h : w ≤ 0) : containsStroke g xf p w = false := by
  simp [containsStroke, h]

/-- `ContainsStroke(..., isStrokeNonScaling)` (L51-L67). -/
def containsStrokeNs (strokeLocal : Pt → Rat → Bool) (transformed : Pt → Rat → Bool)
    (xf : Xf) (p : Pt) (w : Rat) (nonScaling : Bool) : Bool :=
  if !nonScaling then containsStroke strokeLocal xf p w
  else if w ≤ 0 then false
  else match xf with
    | .identity => strokeLocal p (tolerance w)
    | _ => transformed p (tolerance w)

/-- With the identity transform the non-scaling flag makes no difference. -/
theorem non_scaling_identity_same (g t : Pt → Rat → Bool) (p : Pt) (w : Rat) (ns : Bool) :
    containsStrokeNs g t .identity p w ns = containsStroke g .identity p w := by
  cases ns <;> simp [containsStrokeNs, containsStroke, tryMapToLocal]

theorem non_scaling_nonpositive_misses (g t : Pt → Rat → Bool) (xf : Xf) (p : Pt) (w : Rat)
    (ns : Bool) (h : w ≤ 0) : containsStrokeNs g t xf p w ns = false := by
  cases ns <;> simp [containsStrokeNs, containsStroke, h]

/-- Rectangle `(left, top, right, bottom)`. -/
structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat

def Rect.isEmpty (rc : Rect) : Bool := decide (rc.r ≤ rc.l) || decide (rc.b ≤ rc.t)

def Rect.contains (rc : Rect) (p : Pt) : Bool :=
  decide (rc.l ≤ p.1) && decide (p.1 < rc.r) && decide (rc.t ≤ p.2) && decide (p.2 < rc.b)

def Rect.corners (rc : Rect) : List Pt := [(rc.l, rc.t), (rc.r, rc.t), (rc.l, rc.b), (rc.r, rc.b)]

/-- `IntersectsFill` (L69-L85): corners first, then edge/segment intersection. -/
def intersectsFill (fill : Pt → Bool) (pathHits : Rect → Bool) (rc : Rect) : Bool :=
  if rc.isEmpty then false
  else if rc.corners.any fill then true
  else pathHits rc

theorem intersects_fill_empty (f : Pt → Bool) (g : Rect → Bool) (rc : Rect) (h : rc.isEmpty = true) :
    intersectsFill f g rc = false := by simp [intersectsFill, h]

theorem intersects_fill_corner (f : Pt → Bool) (g : Rect → Bool) (rc : Rect) (h : rc.isEmpty = false)
    (c : Pt) (hc : c ∈ rc.corners) (hf : f c = true) : intersectsFill f g rc = true := by
  have : rc.corners.any f = true := List.any_eq_true.mpr ⟨c, hc, hf⟩
  simp [intersectsFill, h, this]

/-- `Inflate` + `IntersectsStroke` (L87-L95). -/
def inflate (rc : Rect) (a : Rat) : Rect := ⟨rc.l - a, rc.t - a, rc.r + a, rc.b + a⟩

def intersectsStroke (pathHits : Rect → Bool) (rc : Rect) (w : Rat) : Bool :=
  if w ≤ 0 || rc.isEmpty then false else pathHits (inflate rc (tolerance w))

theorem intersects_stroke_inflated_contains (rc : Rect) (w : Rat) (p : Pt) (h : rc.contains p = true) :
    (inflate rc (tolerance w)).contains p = true := by
  have := tolerance_at_least_min w
  simp [Rect.contains, inflate] at h ⊢; grind

theorem intersects_stroke_nonpositive (g : Rect → Bool) (rc : Rect) (w : Rat) (h : w ≤ 0) :
    intersectsStroke g rc w = false := by simp [intersectsStroke, h]

/-! ## Clip paths (L120-L194, L411-L458) -/

mutual
/-- `ClipPath?`: `none` or a transform, a referenced clip and an optional local clip list. -/
inductive Clip where
  | none
  | some (xf : Xf) (ref : Clip) (clips : Clips)
/-- `IList<PathClip>?`. -/
inductive Clips where
  | null
  | nil
  | cons (c : PClip) (rest : Clips)
/-- `PathClip?`; `fill = some f` when the path has commands, `f` being its local fill test. -/
inductive PClip where
  | none
  | some (xf : Xf) (nested : Clip) (fill : Option (Pt → Bool))
end

mutual
/-- `HasClipGeometry` (L411-L425). -/
def hasClipGeometry : Clip → Bool
  | .none => false
  | .some _ ref clips => hasLocal clips || hasClipGeometry ref
/-- `HasLocalClipGeometry` (L427-L443). -/
def hasLocal : Clips → Bool
  | .null => false
  | .nil => false
  | .cons c rest => hasPathClipGeometry c || hasLocal rest
/-- `HasPathClipGeometry` (L445-L458). -/
def hasPathClipGeometry : PClip → Bool
  | .none => false
  | .some _ nested fill => fill.isSome || hasClipGeometry nested
end

mutual
/-- `ContainsClipPath` (L120-L164); a null transform behaves as `identity`. -/
def containsClip : Clip → Pt → Bool
  | .none, _ => true
  | .some xf ref clips, p =>
    match tryMapToLocal p xf with
    | Option.none => false
    | Option.some q =>
      if hasClipGeometry ref && !containsClip ref q then false
      else if !hasLocal clips then hasClipGeometry ref
      else anyContains clips q
def anyContains : Clips → Pt → Bool
  | .null, _ => false
  | .nil, _ => false
  | .cons c rest, q => containsPathClip c q || anyContains rest q
/-- `ContainsPathClip` (L166-L194). -/
def containsPathClip : PClip → Pt → Bool
  | .none, _ => false
  | .some xf nested fill, p =>
    match tryMapToLocal p xf with
    | Option.none => false
    | Option.some q =>
      if hasClipGeometry nested && !containsClip nested q then false
      else match fill with
        | Option.none => hasClipGeometry nested
        | Option.some f => f q
end

theorem no_clip_contains_all (p : Pt) : containsClip .none p = true := by simp [containsClip]

theorem clip_singular_misses (ref : Clip) (cs : Clips) (p : Pt) :
    containsClip (.some .singular ref cs) p = false := by simp [containsClip, tryMapToLocal]

/-- A non-null clip path that hits must carry some clip geometry. -/
theorem clip_hit_has_geometry (xf : Xf) (ref : Clip) (cs : Clips) (p : Pt)
    (h : containsClip (.some xf ref cs) p = true) : hasClipGeometry (.some xf ref cs) = true := by
  simp only [containsClip] at h
  split at h
  · simp at h
  · simp only [hasClipGeometry]
    split at h
    · simp at h
    · split at h <;> simp_all

theorem path_clip_none_misses (p : Pt) : containsPathClip .none p = false := by simp [containsPathClip]

theorem path_clip_fill (f : Pt → Bool) (p : Pt) :
    containsPathClip (.some .identity .none (Option.some f)) p = f p := by
  simp [containsPathClip, tryMapToLocal, hasClipGeometry]

theorem has_clip_none : hasClipGeometry .none = false := by simp [hasClipGeometry]

theorem has_clip_via_ref (xf : Xf) (ref : Clip) (cs : Clips) (h : hasClipGeometry ref = true) :
    hasClipGeometry (.some xf ref cs) = true := by simp [hasClipGeometry, h]

theorem has_local_null_nil : hasLocal .null = false ∧ hasLocal .nil = false := by
  simp [hasLocal]

theorem has_local_cons (c : PClip) (rest : Clips) (h : hasPathClipGeometry c = true) :
    hasLocal (.cons c rest) = true := by simp [hasLocal, h]

theorem has_path_clip_with_commands (xf : Xf) (nested : Clip) (f : Pt → Bool) :
    hasPathClipGeometry (.some xf nested (Option.some f)) = true := by simp [hasPathClipGeometry]

theorem has_path_clip_none : hasPathClipGeometry .none = false := by simp [hasPathClipGeometry]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/GeometryHitTestService"
  let f := "src/Svg.Model/Services/GeometryHitTestService.cs"
  [ ⟨``fill_singular_misses, .impl, s, f, "L31-L39", ["interact.hit-testing"], "A singular transform never hits the fill."⟩,
    ⟨``fill_identity_local, .impl, s, f, "L31-L39", ["interact.hit-testing", "property.fill-rule"], "Identity transforms test the fill in place."⟩,
    ⟨``stroke_nonpositive_width_misses, .impl, s, f, "L41-L49", ["interact.hit-testing", "property.stroke-width"], "Non-positive stroke widths never hit."⟩,
    ⟨``tolerance_at_least_min, .impl, s, f, "L41-L49", ["interact.hit-testing"], "Stroke tolerance is at least 0.5."⟩,
    ⟨``non_scaling_identity_same, .impl, s, f, "L51-L67", ["interact.hit-testing", "property.stroke-width"], "Under identity, non-scaling stroke hit tests agree."⟩,
    ⟨``non_scaling_nonpositive_misses, .impl, s, f, "L51-L67", ["interact.hit-testing"], "Non-scaling strokes with no width never hit."⟩,
    ⟨``intersects_fill_empty, .impl, s, f, "L69-L85", ["interact.hit-testing"], "Empty rectangles intersect nothing."⟩,
    ⟨``intersects_fill_corner, .impl, s, f, "L69-L85", ["interact.hit-testing"], "A filled corner makes the rectangle intersect."⟩,
    ⟨``intersects_stroke_inflated_contains, .impl, s, f, "L87-L95", ["interact.hit-testing"], "Inflating by the tolerance keeps contained points."⟩,
    ⟨``intersects_stroke_nonpositive, .impl, s, f, "L87-L95", ["interact.hit-testing"], "Non-positive widths intersect nothing."⟩,
    ⟨``map_identity, .impl, s, f, "L102-L118", ["coords.TransformAttribute"], "Identity maps the point to itself."⟩,
    ⟨``map_singular, .impl, s, f, "L102-L118", ["coords.TransformAttribute"], "Non-invertible transforms fail."⟩,
    ⟨``no_clip_contains_all, .impl, s, f, "L120-L164", ["masking.ClippingPaths"], "A null clip path contains every point."⟩,
    ⟨``clip_singular_misses, .impl, s, f, "L120-L164", ["masking.ClippingPaths"], "A singular clip transform excludes the point."⟩,
    ⟨``clip_hit_has_geometry, .impl, s, f, "L120-L164", ["masking.ClippingPaths", "interact.hit-testing"], "A clip hit implies clip geometry."⟩,
    ⟨``path_clip_none_misses, .impl, s, f, "L166-L194", ["masking.ClippingPaths"], "A null PathClip contains nothing."⟩,
    ⟨``path_clip_fill, .impl, s, f, "L166-L194", ["masking.ClippingPaths", "property.clip-rule"], "A plain PathClip uses its fill test."⟩,
    ⟨``has_clip_none, .impl, s, f, "L411-L425", ["masking.ClippingPaths"], "A null clip has no geometry."⟩,
    ⟨``has_clip_via_ref, .impl, s, f, "L411-L425", ["masking.ClippingPaths"], "Geometry of the referenced clip counts."⟩,
    ⟨``has_local_null_nil, .impl, s, f, "L427-L443", ["masking.ClippingPaths"], "Null or empty clip lists have no geometry."⟩,
    ⟨``has_local_cons, .impl, s, f, "L427-L443", ["masking.ClippingPaths"], "Any PathClip with geometry counts."⟩,
    ⟨``has_path_clip_with_commands, .impl, s, f, "L445-L458", ["masking.ClippingPaths"], "Path commands are clip geometry."⟩,
    ⟨``has_path_clip_none, .impl, s, f, "L445-L458", ["masking.ClippingPaths"], "A null PathClip has no geometry."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestQueries
