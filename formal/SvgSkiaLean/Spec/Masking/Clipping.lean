import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # SVG 1.1 §14.3 Clipping paths, `overflow` and `clip`

  * a `clipPath`'s region is the *union* of its children's geometry (each with its own
    `clip-rule`); paint, stroke and opacity of the children are ignored;
  * `clip-path` on the `clipPath` element itself intersects the region; clipping of nested
    elements intersects along the ancestor chain;
  * clipping is binary: inside → painted unchanged, outside → nothing;
  * `overflow: hidden | scroll` clips to the viewport (`visible | auto` does not); the UA style
    sheet sets `hidden` on viewport-establishing elements, `pattern` and `marker`;
  * `clip: rect(top, right, bottom, left)`; `auto` components fall back to the viewport.
-/

namespace SvgSkiaLean.Spec.Masking.Clipping
open SvgSkiaLean.Core.Models.Geometry

/-- A clip child: its geometry test plus paint data that clipping must ignore. -/
structure ClipChild where
  inside : Point → Bool
  fillOpacity : Rat
  stroked : Bool

/-- Region of a `clipPath`: union of the children, intersected with the `clipPath`'s own
    `clip-path` (if any). -/
def clipRegion (children : List ClipChild) (own : Option (Point → Bool)) (p : Point) : Bool :=
  children.any (fun c => c.inside p) && (own.map (· p)).getD true

theorem clip_region_union (c : ClipChild) (cs : List ClipChild) (p : Point) :
    clipRegion (c :: cs) none p = (c.inside p || clipRegion cs none p) := by
  simp [clipRegion]

/-- Paint attributes of the children never change the region. -/
theorem clip_ignores_paint (cs : List ClipChild) (own : Option (Point → Bool)) (p : Point)
    (o : Rat) (st : Bool) :
    clipRegion (cs.map fun c => { c with fillOpacity := o, stroked := st }) own p =
      clipRegion cs own p := by
  simp [clipRegion, List.any_map, Function.comp_def]

/-- `clip-path` on the `clipPath` element intersects; an empty `clipPath` clips everything. -/
theorem clip_region_intersect (cs : List ClipChild) (r : Point → Bool) (p : Point) :
    clipRegion cs (some r) p = (clipRegion cs none p && r p) ∧ clipRegion [] none p = false := by
  simp [clipRegion]

/-- Clipping is binary: the paint survives unchanged inside, vanishes outside. -/
def applyClip {α : Type} (transparent : α) (region : Point → Bool) (p : Point) (paint : α) : α :=
  if region p then paint else transparent

/-- Nested clipping (ancestor chain) is the intersection of all regions. -/
def chainRegion (rs : List (Point → Bool)) (p : Point) : Bool := rs.all (· p)

theorem clip_chain {α : Type} (t paint : α) (r : Point → Bool) (rs : List (Point → Bool)) (p : Point) :
    applyClip t (chainRegion (r :: rs)) p paint = applyClip t r p (applyClip t (chainRegion rs) p paint) := by
  simp only [applyClip, chainRegion, List.all_cons]
  by_cases h1 : r p = true <;> by_cases h2 : (rs.all fun x => x p) = true <;> simp [h1, h2]

inductive Overflow | visible | hidden | scroll | auto
  deriving Repr, DecidableEq

def overflowClips : Overflow → Bool
  | .hidden | .scroll => true
  | .visible | .auto => false

/-- UA style sheet: `overflow: hidden` on these elements (initial value is `visible`). -/
def uaOverflowHidden : List String :=
  ["svg", "symbol", "image", "pattern", "marker", "foreignObject"]

def defaultOverflow (element : String) (isRoot : Bool) : Overflow :=
  if !isRoot && uaOverflowHidden.contains element then .hidden else .visible

/-- Default behaviour: every non-root viewport, `pattern` and `marker` clips; a standalone
    root `svg` always clips to the initial viewport (its `overflow` is ignored). -/
def clipsToViewport (isRoot standalone : Bool) (o : Overflow) : Bool :=
  if isRoot && standalone then true else overflowClips o

theorem overflow_defaults :
    overflowClips (defaultOverflow "svg" false) = true ∧
    overflowClips (defaultOverflow "marker" false) = true ∧
    overflowClips (defaultOverflow "g" false) = false ∧
    defaultOverflow "svg" true = .visible ∧
    clipsToViewport true true .visible = true := by decide

/-- `clip: rect(top, right, bottom, left)`; `none` components are `auto` (viewport edge). -/
def clipRect (vp : Rect) (top right bottom left : Option Rat) : Rect :=
  ⟨left.getD vp.l, top.getD vp.t, right.getD vp.r, bottom.getD vp.b⟩

/-- `clip: auto` is the viewport; clipping to the `viewBox` needs
    `rect(min-y, min-x+width, min-y+height, min-x)` (the parameters do not match). -/
theorem clip_rect_rules (vp : Rect) (mx my w h : Rat) :
    clipRect vp none none none none = vp ∧
    clipRect vp (some my) (some (mx + w)) (some (my + h)) (some mx) = Rect.create mx my w h := by
  simp [clipRect, Rect.create]

/-! ### Initial clipping path and the UA `overflow` rule, quantified -/

def insideRect (vp : Rect) (p : Point) : Bool :=
  decide (vp.l ≤ p.x ∧ p.x ≤ vp.r ∧ vp.t ≤ p.y ∧ p.y ≤ vp.b)

/-- Initial clipping path of an SVG document fragment: established (the viewport) when the
  `svg` is the document root or is embedded in CSS/XSL-laid-out content. -/
def initialClip (isRoot cssOrXslEmbedded : Bool) (vp : Rect) : Option Rect :=
  if isRoot || cssOrXslEmbedded then some vp else none

/-- Whether a point of the fragment's content can be painted. -/
def paintable (clip : Option Rect) (p : Point) : Bool :=
  match clip with
  | some r => insideRect r p
  | none => true

theorem initial_clipping_path_established (isRoot embedded : Bool) (vp : Rect) (p : Point)
    (h : isRoot = true ∨ embedded = true) :
    initialClip isRoot embedded vp = some vp ∧
    paintable (initialClip isRoot embedded vp) p = insideRect vp p := by
  have : (isRoot || embedded) = true := by rcases h with h | h <;> simp [h]
  simp [initialClip, paintable, this]

/-- The UA-sheet `overflow` behaviour does not depend on CSS support: an agent without CSS
  uses the UA default directly, a CSS agent cascades it under (absent) author rules. -/
def computedOverflow (cssSupported : Bool) (author : Option Overflow) (element : String)
    (isRoot : Bool) : Overflow :=
  if cssSupported then author.getD (defaultOverflow element isRoot) else defaultOverflow element isRoot

theorem ua_overflow_without_css (element : String) (isRoot : Bool) :
    computedOverflow false none element isRoot = computedOverflow true none element isRoot ∧
    (isRoot = false → (overflowClips (computedOverflow false none element isRoot) = true ↔
      element ∈ uaOverflowHidden)) := by
  refine ⟨by simp [computedOverflow], fun hr => ?_⟩
  subst hr
  simp only [computedOverflow, Bool.false_eq_true, ite_false, defaultOverflow, Bool.not_false,
    Bool.true_and]
  by_cases hm : uaOverflowHidden.contains element = true
  · simp only [hm, ite_true, overflowClips, true_iff]; simpa using hm
  · simp only [hm, Bool.false_eq_true, ite_false, overflowClips, false_iff]
    simpa using hm

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Masking"
  let c := "spec:masking.html#EstablishingANewClippingPath"
  let o := "spec:masking.html#OverflowAndClipProperties"
  [ ⟨``clip_region_union, .spec, s, c, "-",
      ["masking.EstablishingANewClippingPath", "masking.ClippingPaths", "element.clipPath",
       "property.clip-path", "masking.clipPath-geometry", "masking.InterfaceSVGClipPathElement"],
      "A clipPath region is the union of its children's geometry."⟩,
    ⟨``clip_ignores_paint, .spec, s, c, "-",
      ["masking.clipPath-geometry", "masking.EstablishingANewClippingPath", "property.clip-rule"],
      "Fill, stroke and opacity of clipPath children do not affect the clip region."⟩,
    ⟨``clip_region_intersect, .spec, s, c, "-",
      ["masking.EstablishingANewClippingPath", "property.clip-path", "attribute.clipPathUnits"],
      "clip-path on a clipPath intersects; an empty clipPath clips everything."⟩,
    ⟨``clip_chain, .spec, s, "spec:masking.html#ClippingPathsIntro", "-",
      ["masking.ClippingPathsIntro", "masking.ClippingPaths"],
      "Clipping is binary and nested clips intersect."⟩,
    ⟨``initial_clipping_path_established, .spec, s, "spec:masking.html#InitialClippingPath", "-",
      ["masking.InitialClippingPath#1", "masking.InitialClippingPath"],
      "A root or CSS/XSL-embedded svg gets an initial clipping path equal to its viewport."⟩,
    ⟨``ua_overflow_without_css, .spec, s, o, "-", ["styling.UAStyleSheet#2", "property.overflow"],
      "The UA-sheet overflow behaviour holds without CSS support: exactly the listed elements clip."⟩,
    ⟨``overflow_defaults, .spec, s, o, "-",
      ["masking.InitialClippingPath#1", "styling.UAStyleSheet#1", "styling.UAStyleSheet#2", "masking.OverflowAndClipProperties", "masking.InitialClippingPath", "property.overflow"],
      "UA style sheet makes viewports, pattern and marker clip; standalone roots always clip."⟩,
    ⟨``clip_rect_rules, .spec, s, "spec:masking.html#AutoClipAtViewportNotViewBox", "-",
      ["masking.AutoClipAtViewportNotViewBox", "masking.OverflowAndClipProperties", "property.clip"],
      "clip:auto is the viewport; clipping to the viewBox requires reordered rect() values."⟩ ]

end SvgSkiaLean.Spec.Masking.Clipping
