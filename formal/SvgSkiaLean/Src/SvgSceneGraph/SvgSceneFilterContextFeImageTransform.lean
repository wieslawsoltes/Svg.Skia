import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — placing `feImage` content

  `CreateRectMapping` (source rect onto destination rect), `DecomposeScale` (column norms, never
  non-positive), `CreateFeImageGlobalRootTransform` / `CreateFeImageRootTransform` (scale plus a
  translation to the primitive subregion's origin, pre-concatenated with the inverse target
  transform), and the decisions of `CreateFeImagePictureFilter` (SVG 1.1 §15.16: the image is
  rendered in the user space of the filtered element, clipped to the primitive subregion).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImageTransform

/-- Scale/translate affine map `(sx, sy, tx, ty)`. -/
structure Aff where
  sx : Rat
  sy : Rat
  tx : Rat
  ty : Rat
  deriving DecidableEq, Repr

def Aff.apply (m : Aff) (p : Rat × Rat) : Rat × Rat := (m.sx * p.1 + m.tx, m.sy * p.2 + m.ty)

/-- `PreConcat`: `m.PreConcat(n)` applies `n` first. -/
def Aff.preConcat (m n : Aff) : Aff := ⟨m.sx * n.sx, m.sy * n.sy, m.sx * n.tx + m.tx, m.sy * n.ty + m.ty⟩

theorem pre_concat_apply (m n : Aff) (p : Rat × Rat) : (m.preConcat n).apply p = m.apply (n.apply p) := by
  simp only [Aff.preConcat, Aff.apply, Prod.mk.injEq]
  constructor <;> grind

/-- `CreateRectMapping` for rects `(left, top, width, height)`. -/
def rectMapping (sl st sw sh dl dt dw dh : Rat) : Aff :=
  let sx := if 0 < sw then dw / sw else 1
  let sy := if 0 < sh then dh / sh else 1
  ⟨sx, sy, dl - sl * sx, dt - st * sy⟩

/-- A non-empty source rect is mapped exactly onto the destination rect (both corners). -/
theorem rect_mapping_corners (sl st sw sh dl dt dw dh : Rat) (hw : 0 < sw) (hh : 0 < sh) :
    (rectMapping sl st sw sh dl dt dw dh).apply (sl, st) = (dl, dt) ∧
    (rectMapping sl st sw sh dl dt dw dh).apply (sl + sw, st + sh) = (dl + dw, dt + dh) := by
  have ew : dw / sw * sw = dw := Rat.div_mul_cancel (by grind)
  have eh : dh / sh * sh = dh := Rat.div_mul_cancel (by grind)
  simp only [rectMapping, hw, hh, ite_true, Aff.apply, Prod.mk.injEq]
  refine ⟨⟨by grind, by grind⟩, by grind, by grind⟩

/-- `DecomposeScale` given the column norms `√(a² + c²)` (here `nx`, `ny`, non-negative). -/
def decomposeScale (nx ny : Rat) : Rat × Rat := (if nx ≤ 0 then 1 else nx, if ny ≤ 0 then 1 else ny)

theorem decompose_scale_positive (nx ny : Rat) : 0 < (decomposeScale nx ny).1 ∧ 0 < (decomposeScale nx ny).2 := by
  simp only [decomposeScale]
  constructor <;> split <;> grind

/-- `CreateFeImageGlobalRootTransform`: scale, then translate to the primitive origin (when asked). -/
def globalRoot (scale : Rat × Rat) (primLeft primTop : Rat) (translate : Bool) : Aff :=
  ⟨scale.1, scale.2, if translate then primLeft else 0, if translate then primTop else 0⟩

/-- `CreateFeImageRootTransform`: the global root brought back to local space. -/
def root (inverse : Aff) (scale : Rat × Rat) (primLeft primTop : Rat) (translate : Bool) : Aff :=
  inverse.preConcat (globalRoot scale primLeft primTop translate)

/-- Content origin lands on the primitive subregion's top-left corner (or the global origin). -/
theorem global_root_origin (sc : Rat × Rat) (l t : Rat) :
    (globalRoot sc l t true).apply (0, 0) = (l, t) ∧ (globalRoot sc l t false).apply (0, 0) = (0, 0) := by
  simp [globalRoot, Aff.apply, Rat.zero_add]

/-- Under the identity target transform the local root is the global root. -/
theorem root_identity_target (sc : Rat × Rat) (l t : Rat) (b : Bool) :
    root ⟨1, 1, 0, 0⟩ sc l t b = globalRoot sc l t b := by
  simp only [root, Aff.preConcat, globalRoot]
  congr 1 <;> grind

/-! ## `CreateFeImagePictureFilter` decisions -/

structure PicIn where
  axisAligned : Bool
  regionsUsable : Bool
  invertible : Bool
  /-- `_primitives.Count == 1 && _primitives[0] is feImage`. -/
  soleFeImage : Bool

structure PicOut where
  useGlobalLayer : Bool
  inflate : Bool
  deriving DecidableEq, Repr

def picture (i : PicIn) : Option PicOut :=
  if !i.regionsUsable || !i.invertible then none
  else
    let g := !i.axisAligned && i.soleFeImage
    some ⟨g, !i.axisAligned && !g⟩

theorem picture_rules (i : PicIn) (o : PicOut) (h : picture i = some o) :
    i.regionsUsable = true ∧ i.invertible = true ∧ (o.useGlobalLayer = true → i.axisAligned = false) ∧
    (i.axisAligned = true → o.useGlobalLayer = false ∧ o.inflate = false) := by
  unfold picture at h
  split at h
  · simp at h
  · rename_i hc
    simp only [Bool.or_eq_true, Bool.not_eq_true', not_or, Bool.not_eq_false] at hc
    simp only [Option.some.injEq] at h
    subst h
    refine ⟨hc.1, hc.2, fun hg => ?_, fun ha => ?_⟩
    · cases hx : i.axisAligned <;> simp_all
    · simp [ha]

/-- The non-axis-aligned cull rect is inflated by 16 × its larger side on every edge. -/
def inflateCull (l t w h : Rat) : Rat × Rat × Rat × Rat :=
  let k := (if w ≤ h then h else w) * 16
  (l - k, t - k, w + 2 * k, h + 2 * k)

theorem inflate_contains (l t w h : Rat) (hw : 0 ≤ w) :
    let r := inflateCull l t w h
    r.1 ≤ l ∧ r.2.1 ≤ t ∧ l + w ≤ r.1 + r.2.2.1 ∧ t + h ≤ r.2.1 + r.2.2.2 := by
  simp only [inflateCull]
  split <;> refine ⟨by grind, by grind, by grind, by grind⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``rect_mapping_corners, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L501-L514", ["filters.feImageElement", "attribute.preserveAspectRatio"],
      "CreateRectMapping maps the source rect's corners onto the destination rect's corners."⟩,
    ⟨``decompose_scale_positive, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L516-L530", [], "DecomposeScale never yields a non-positive scale."⟩,
    ⟨``global_root_origin, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L464-L475", ["filters.feImageElement"],
      "The global root transform places content at the primitive subregion origin."⟩,
    ⟨``pre_concat_apply, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L449-L462", [], "PreConcat applies the inner transform first."⟩,
    ⟨``root_identity_target, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L449-L462", ["filters.feImageElement"],
      "Under an identity target transform the root transform is the global root transform."⟩,
    ⟨``picture_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L387-L447", ["filters.feImageElement"],
      "feImage pictures need usable regions and an invertible transform; global layers only for skewed targets."⟩,
    ⟨``inflate_contains, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L387-L447", [], "The inflated cull rect contains the original one."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImageTransform
