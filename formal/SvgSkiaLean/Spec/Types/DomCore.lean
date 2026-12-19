import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §4.5 `SVGElement`, `SVGLocatable`, `SVGTransformable` and constant interfaces

  * `ownerSVGElement` / `viewportElement` / `farthestViewportElement` as searches over the
    ancestor chain (nearest first).
  * `getCTM` as the composition of the transforms from the viewport down to the element,
    and `getTransformToElement(e) = inverse(e.getScreenCTM()) · this.getScreenCTM()`.
  * The `SVGUnitTypes`, `SVGZoomAndPan`, `SVGRenderingIntent`, `SVGCSSRule` constant tables.
-/

namespace SvgSkiaLean.Spec.Types.DomCore
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- Element kinds relevant to viewport establishment (struct.html / coords.html §7.9). -/
inductive ElemKind | svg | symbolInstance | image | foreignObject | other
  deriving Repr, DecidableEq

/-- Elements that establish a new viewport. -/
def establishesViewport : ElemKind → Bool
  | .svg | .symbolInstance | .image | .foreignObject => true
  | .other => false

/-- `ownerSVGElement`: index of the nearest ancestor `svg` (null for the outermost `svg`). -/
def ownerSVGElement (ancestors : List ElemKind) : Option Nat := ancestors.findIdx? (· == .svg)

/-- `viewportElement` / `nearestViewportElement`. -/
def viewportElement (ancestors : List ElemKind) : Option Nat :=
  ancestors.findIdx? establishesViewport

theorem find_idx_le {p q : ElemKind → Bool} (hpq : ∀ x, q x = true → p x = true) :
    ∀ (l : List ElemKind) (j : Nat), l.findIdx? q = some j → ∃ i, l.findIdx? p = some i ∧ i ≤ j := by
  intro l
  induction l with
  | nil => intro j h; simp at h
  | cons x xs ih =>
    intro j h
    simp only [List.findIdx?_cons] at h ⊢
    by_cases hq : q x = true
    · simp only [hq, hpq x hq, ite_true, Option.some.injEq] at h ⊢
      exact ⟨0, rfl, by omega⟩
    · simp only [hq, Bool.false_eq_true, ite_false, Option.map_eq_some_iff] at h
      obtain ⟨j', hj', rfl⟩ := h
      obtain ⟨i, hi, hle⟩ := ih j' hj'
      by_cases hp : p x = true
      · simp only [hp, ite_true]; exact ⟨0, rfl, by omega⟩
      · simp only [hp, Bool.false_eq_true, ite_false, hi, Option.map_some]
        exact ⟨i + 1, rfl, by omega⟩

/-- The viewport element is never farther than the owner `svg` (an `svg` establishes a
    viewport), and both are null for the outermost `svg`. -/
theorem viewport_element_le_owner (anc : List ElemKind) (j : Nat)
    (h : ownerSVGElement anc = some j) : ∃ i, viewportElement anc = some i ∧ i ≤ j :=
  find_idx_le (fun x hx => by cases x <;> simp_all [establishesViewport]) anc j h

theorem outermost_svg_nulls : ownerSVGElement [] = none ∧ viewportElement [] = none := by
  decide

/-- `getCTM` from the element's own transform and its ancestors' (nearest first), up to the
    nearest viewport: outermost transform applied last. -/
def ctmOf : List Mat → Mat
  | [] => Mat.id
  | t :: ts => (ctmOf ts).concat t

/-- A child's CTM is its parent's CTM after the child's own transform. -/
theorem ctm_child (t : Mat) (anc : List Mat) (p : Point) :
    (ctmOf (t :: anc)).map p = (ctmOf anc).map (t.map p) := by
  simp only [ctmOf]; exact map_concat _ _ _

/-- CTM of a chain is the CTM of the outer part after the inner part. -/
theorem ctm_append (inner outer : List Mat) :
    ctmOf (inner ++ outer) = (ctmOf outer).concat (ctmOf inner) := by
  induction inner with
  | nil => simp [ctmOf, concat_id_right]
  | cons t ts ih => simp only [List.cons_append, ctmOf, ih, concat_assoc]

/-- `getTransformToElement(e)`: maps this element's user space into `e`'s user space. -/
def transformToElement (screenThis screenE : Mat) : Option Mat :=
  (screenE.inv?).map (fun i => i.concat screenThis)

/-- Composing `e`'s screen CTM with `getTransformToElement(e)` recovers this element's screen
    CTM; it is undefined (`SVG_MATRIX_NOT_INVERTABLE`) iff `e`'s CTM is singular. -/
theorem transform_to_element_spec (a b t : Mat) (h : transformToElement a b = some t) :
    b.concat t = a := by
  unfold transformToElement at h
  cases hi : b.inv? with
  | none => simp [hi] at h
  | some i =>
    simp only [hi, Option.map_some, Option.some.injEq] at h
    subst h
    rw [← concat_assoc, inv_concat_right hi, concat_id_left]

theorem transform_to_element_none_iff (a b : Mat) :
    transformToElement a b = none ↔ b.det = 0 := by
  unfold transformToElement
  rw [← inv_none_iff]; cases b.inv? <;> simp

/-- Constant tables: `SVG_UNIT_TYPE_*`, `SVG_ZOOMANDPAN_*`, `RENDERING_INTENT_*`,
    `COLOR_PROFILE_RULE`. -/
def unitTypes : List (String × Nat) :=
  [("unknown", 0), ("userSpaceOnUse", 1), ("objectBoundingBox", 2)]
def zoomAndPanTypes : List (String × Nat) := [("unknown", 0), ("disable", 1), ("magnify", 2)]
def renderingIntents : List (String × Nat) :=
  [("unknown", 0), ("auto", 1), ("perceptual", 2), ("relative-colorimetric", 3),
   ("saturation", 4), ("absolute-colorimetric", 5)]
def colorProfileRule : Nat := 7

/-- Every constant table is numbered `0..n-1` in declaration order with distinct names. -/
theorem constant_tables_sequential :
    unitTypes.map (·.2) = List.range 3 ∧ zoomAndPanTypes.map (·.2) = List.range 3 ∧
    renderingIntents.map (·.2) = List.range 6 ∧ (renderingIntents.map (·.1)).Nodup ∧
    (unitTypes.map (·.1)).Nodup ∧ colorProfileRule = 7 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Types"
  [ ⟨``viewport_element_le_owner, .spec, s, "spec:types.html#InterfaceSVGElement", "-",
      ["types.InterfaceSVGElement", "types.InterfaceSVGLocatable", "attribute.id",
       "attribute.xml:base"],
      "viewportElement is never farther than ownerSVGElement."⟩,
    ⟨``outermost_svg_nulls, .spec, s, "spec:types.html#InterfaceSVGElement", "-",
      ["types.InterfaceSVGElement"],
      "ownerSVGElement and viewportElement are null for the outermost svg."⟩,
    ⟨``ctm_child, .spec, s, "spec:types.html#InterfaceSVGLocatable", "-",
      ["types.InterfaceSVGLocatable", "types.InterfaceSVGTransformable"],
      "A child's CTM applies its own transform first, then the parent CTM."⟩,
    ⟨``ctm_append, .spec, s, "spec:types.html#InterfaceSVGLocatable", "-",
      ["types.InterfaceSVGLocatable"], "CTM of a chain composes inner then outer part."⟩,
    ⟨``transform_to_element_spec, .spec, s, "spec:types.html#InterfaceSVGLocatable", "-",
      ["types.InterfaceSVGLocatable"],
      "screenCTM(e) · getTransformToElement(e) = screenCTM(this)."⟩,
    ⟨``transform_to_element_none_iff, .spec, s, "spec:types.html#InterfaceSVGLocatable", "-",
      ["types.InterfaceSVGLocatable"],
      "getTransformToElement fails exactly when the target CTM is singular."⟩,
    ⟨``constant_tables_sequential, .spec, s, "spec:types.html#InterfaceSVGUnitTypes", "-",
      ["types.InterfaceSVGUnitTypes", "types.InterfaceSVGZoomAndPan",
       "types.InterfaceSVGRenderingIntent", "types.InterfaceSVGCSSRule",
       "attribute.rendering-intent", "attribute.zoomAndPan"],
      "SVGUnitTypes/ZoomAndPan/RenderingIntent constants are sequential; COLOR_PROFILE_RULE = 7."⟩ ]

end SvgSkiaLean.Spec.Types.DomCore
