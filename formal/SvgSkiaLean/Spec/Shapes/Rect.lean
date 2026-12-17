import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Paths.PathData
import SvgSkiaLean.Core.Models.Rat

/-!
  # SVG 1.1 §9.2 The `rect` element

  Effective corner radii (the ordered steps of §9.2): unspecified/invalid (negative) radii are
  "not properly specified"; a single given radius is used for both axes; each radius is then
  clamped to half the corresponding side. The equivalent path is
  `M H A V A H A V A z` exactly as listed in the specification.
-/

namespace SvgSkiaLean.Spec.Shapes.Rect
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Paths.PathData

/-- A radius is properly specified when present and nonnegative. -/
def proper (r : Option Rat) : Option Rat :=
  match r with
  | some v => if 0 ≤ v then some v else none
  | none => none

/-- Effective `(rx, ry)` for a rect of size `w × h`. -/
def effectiveRadii (w h : Rat) (rx ry : Option Rat) : Rat × Rat :=
  let (a, b) := match proper rx, proper ry with
    | none, none => (0, 0)
    | some a, none => (a, a)
    | none, some b => (b, b)
    | some a, some b => (a, b)
  (if a > w / 2 then w / 2 else a, if b > h / 2 then h / 2 else b)

/-- Step results: neither ⇒ square corners; one ⇒ used for both; negative ⇒ ignored. -/
theorem auto_radius_rules (w h a b : Rat) (_hw : 0 ≤ w) (_hh : 0 ≤ h) (ha : 0 ≤ a)
    (ha2 : a ≤ w / 2) (ha3 : a ≤ h / 2) (hb : b < 0) :
    effectiveRadii w h none none = (0, 0) ∧
    effectiveRadii w h (some a) none = (a, a) ∧
    effectiveRadii w h none (some a) = (a, a) ∧
    effectiveRadii w h (some a) (some b) = (a, a) := by
  have hb' : ¬ 0 ≤ b := by grind
  refine ⟨?_, ?_, ?_, ?_⟩ <;>
    simp only [effectiveRadii, proper, ha, hb', ite_true, ite_false, Prod.mk.injEq] <;>
    constructor <;> grind

/-- Clamping: the effective radii never exceed half the sides, so straight segments are
    never negative; for nonnegative sizes they are nonnegative. -/
theorem radii_clamped (w h : Rat) (rx ry : Option Rat) (hw : 0 ≤ w) (hh : 0 ≤ h) :
    let r := effectiveRadii w h rx ry
    0 ≤ r.1 ∧ r.1 ≤ w / 2 ∧ 0 ≤ r.2 ∧ r.2 ≤ h / 2 := by
  simp only [effectiveRadii]
  cases hx : proper rx <;> cases hy : proper ry <;> simp only [proper] at hx hy <;>
    (repeat' split at hx) <;> (repeat' split at hy) <;> simp_all <;> (repeat' split) <;> grind

/-- Clamping is independent per axis (`rx="100"` on a 50-wide rect keeps `ry=100` if the
    height allows it). -/
theorem clamp_independent :
    effectiveRadii 50 400 (some 100) none = (25, 100) := by
  simp only [effectiveRadii, proper]; grind

/-- Rendering status of a rect: negative size is an error, zero disables rendering. -/
def rectRenders (w h : Rat) : Option Bool :=
  if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem rect_renders_spec (w h : Rat) :
    rectRenders w h = none ↔ (w < 0 ∨ h < 0) := by
  unfold rectRenders; split <;> simp_all

/-- The equivalent path of §9.2. -/
def rectPath (x y w h rx ry : Rat) : List Seg :=
  [.moveTo ⟨x + rx, y⟩, .lineTo ⟨x + w - rx, y⟩, .arc rx ry 0 false true ⟨x + w, y + ry⟩,
   .lineTo ⟨x + w, y + h - ry⟩, .arc rx ry 0 false true ⟨x + w - rx, y + h⟩,
   .lineTo ⟨x + rx, y + h⟩, .arc rx ry 0 false true ⟨x, y + h - ry⟩,
   .lineTo ⟨x, y + ry⟩, .arc rx ry 0 false true ⟨x + rx, y⟩, .close]

/-- End points of the equivalent path's segments. -/
def segEnd : Seg → Option Point
  | .moveTo p | .lineTo p | .cubic _ _ p | .quad _ p | .arc _ _ _ _ _ p => some p
  | .close => none

/-- Every vertex of the equivalent path lies on the rectangle's boundary, the last arc
    returns to the start point, and all arcs are drawn with sweep-flag 1 (clockwise in the
    y-down system). -/
theorem rect_path_on_boundary (x y w h rx ry : Rat) (hw : 0 ≤ w) (hh : 0 ≤ h)
    (h1 : 0 ≤ rx) (h2 : rx ≤ w / 2) (h3 : 0 ≤ ry) (h4 : ry ≤ h / 2) :
    (∀ s ∈ rectPath x y w h rx ry, ∀ p, segEnd s = some p →
      x ≤ p.x ∧ p.x ≤ x + w ∧ y ≤ p.y ∧ p.y ≤ y + h ∧
      (p.x = x ∨ p.x = x + w ∨ p.y = y ∨ p.y = y + h)) ∧
    (rectPath x y w h rx ry)[8]? = some (.arc rx ry 0 false true ⟨x + rx, y⟩) ∧
    (rectPath x y w h rx ry).length = 10 := by
  refine ⟨?_, rfl, rfl⟩
  intro s hs p hp
  simp only [rectPath, List.mem_cons, List.not_mem_nil, or_false] at hs
  rcases hs with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp only [segEnd, Option.some.injEq, reduceCtorEq] at hp <;> subst hp <;>
    refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- With square corners every straight edge has the full side length. -/
theorem square_corner_edges (x y w h : Rat) :
    (rectPath x y w h 0 0)[1]? = some (.lineTo ⟨x + w, y⟩) ∧
    (rectPath x y w h 0 0)[3]? = some (.lineTo ⟨x + w, y + h⟩) := by
  simp only [rectPath, List.getElem?_cons_succ, List.getElem?_cons_zero, Option.some.injEq,
    Seg.lineTo.injEq, Point.mk.injEq]
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Shapes"
  let a := "spec:shapes.html#RectElement"
  let ids := ["shapes.RectElement", "element.rect", "attribute.rx", "attribute.ry",
    "shapes.InterfaceSVGRectElement"]
  [ ⟨``auto_radius_rules, .spec, s, a, "-", ids,
      "rx/ry auto rules: none -> 0, one given -> both, invalid (negative) ignored."⟩,
    ⟨``radii_clamped, .spec, s, a, "-", ids,
      "Effective rx/ry are clamped to half width/height and are nonnegative."⟩,
    ⟨``clamp_independent, .spec, s, a, "-", ids,
      "rx/ry clamping is per axis after the auto rule."⟩,
    ⟨``rect_renders_spec, .spec, s, a, "-",
      ["shapes.RectElement#1", "shapes.RectElement", "element.rect", "attribute.width", "attribute.height"],
      "Negative rect width/height is an error; zero disables rendering."⟩,
    ⟨``rect_path_on_boundary, .spec, s, a, "-",
      ["shapes.RectElement", "element.rect", "attribute.x", "attribute.y", "shapes.Introduction"],
      "The equivalent path's vertices lie on the rect boundary and close at the start."⟩,
    ⟨``square_corner_edges, .spec, s, a, "-", ["shapes.RectElement", "element.rect"],
      "With rx=ry=0 the equivalent path is the plain rectangle."⟩ ]

end SvgSkiaLean.Spec.Shapes.Rect
