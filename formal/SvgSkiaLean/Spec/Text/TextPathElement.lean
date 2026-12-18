import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Text.TextPath

/-!
  # SVG 1.1 §10.13.2 `textPath`: `method`, `spacing`, reference validity, path transform

  * `method="align"`: each glyph is placed by a 2x3 transform made of a rotation onto the
    path tangent `(c, s)` (`c² + s² = 1`) and a translation to its midpoint — distances inside
    the glyph are preserved (no stretching or warping);
  * `spacing="exact"` (the default) places glyph midpoints exactly by the text-on-a-path layout
    rules (`TextPath.midpoints`); `auto` lets the user agent adjust spacing;
  * the reference must be an existing `path` element; otherwise the `textPath` is in error
    and none of its contents are rendered;
  * the referenced path's `transform` is applied to the path geometry: a path translated by
    its `transform` gives the same layout path as the pre-translated path data.
-/

namespace SvgSkiaLean.Spec.Text.TextPathElement
open SvgSkiaLean.Spec.Text.TextPath

/-- Glyph-local point `(x, y)` placed for `method="align"` with unit tangent `(c, s)`, path
    point `(px, py)` at the glyph midpoint and glyph advance `adv`. -/
def alignPlace (c s px py adv : Rat) (p : Rat × Rat) : Rat × Rat :=
  (px + c * (p.1 - adv / 2) - s * p.2, py + s * (p.1 - adv / 2) + c * p.2)

def distSq (p q : Rat × Rat) : Rat := (p.1 - q.1) * (p.1 - q.1) + (p.2 - q.2) * (p.2 - q.2)

theorem align_is_rigid (c s px py adv : Rat) (h : c * c + s * s = 1) (p q : Rat × Rat) :
    distSq (alignPlace c s px py adv p) (alignPlace c s px py adv q) = distSq p q := by
  simp only [distSq, alignPlace]
  have e : ∀ a b : Rat, (c * a - s * b) * (c * a - s * b) + (s * a + c * b) * (s * a + c * b)
      = (c * c + s * s) * (a * a + b * b) := by intro a b; grind
  have := e (p.1 - q.1) (p.2 - q.2)
  rw [h] at this; grind

inductive Spacing | exact | auto
  deriving DecidableEq, Repr

/-- Midpoint layout for `spacing="exact"`; `auto` may use any adjusted advances `adj`. -/
def spacingLayout (sp : Spacing) (adj : List Rat → List Rat) (start : Rat) (adv : List Rat) :
    List Rat :=
  match sp with
  | .exact => midpoints start adv
  | .auto => midpoints start (adj adv)

theorem exact_spacing_layout (adj : List Rat → List Rat) (s a b : Rat) :
    spacingLayout .exact adj s [a, b] = [s + a / 2, s + a + b / 2] ∧
    spacingLayout .auto id s [a, b] = spacingLayout .exact adj s [a, b] := by
  simp [spacingLayout, midpoints]

/-- What `xlink:href` resolves to. -/
inductive RefTarget | missing | path | otherElement
  deriving DecidableEq, Repr

/-- SVG 1.1: the `textPath` renders its contents only for an existing `path` reference. -/
def rendersContents : RefTarget → Bool
  | .path => true
  | _ => false

theorem invalid_reference_renders_nothing :
    rendersContents .missing = false ∧ rendersContents .otherElement = false ∧
    rendersContents .path = true := by decide

/-- Layout path of a referenced path with a `translate(tx, ty)` transform. -/
def layoutPath (tx ty : Rat) (pts : List (Rat × Rat)) : List (Rat × Rat) :=
  pts.map (fun p => (p.1 + tx, p.2 + ty))

theorem path_transform_applied (tx ty : Rat) (pts : List (Rat × Rat)) :
    layoutPath tx ty pts = layoutPath 0 0 (pts.map (fun p => (p.1 + tx, p.2 + ty))) := by
  simp [layoutPath, Rat.add_zero]

/-- The rendered contents of a `textPath` for a reference target. -/
def renderTextPath {G : Type} (t : RefTarget) (contents : List G) : List G :=
  if rendersContents t then contents else []

/-- For any contents: an invalid reference (missing, or not a `path`) puts the `textPath` in
  error and none of its contents is rendered; a valid `path` renders all of them. -/
theorem invalid_text_path_renders_nothing {G : Type} (t : RefTarget) (contents : List G) :
    (t ≠ .path → renderTextPath t contents = []) ∧ renderTextPath .path contents = contents := by
  refine ⟨fun h => ?_, rfl⟩
  cases t <;> simp_all [renderTextPath, rendersContents]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#TextPathElement"
  [ ⟨``align_is_rigid, .spec, s, a, "-",
      ["text.TextPathElement#1", "text.TextPathElement#2", "attribute.method"],
      "method=align places glyphs by rotation+translation: no stretching or warping."⟩,
    ⟨``exact_spacing_layout, .spec, s, a, "-",
      ["text.TextPathElement#3", "text.TextPathElement#4", "text.TextPathElement#5",
       "attribute.spacing"],
      "spacing=exact follows the midpoint layout rules exactly; auto may adjust advances."⟩,
    ⟨``invalid_reference_renders_nothing, .spec, s, a, "-",
      ["text.TextPathElement#6", "linking.processingIRI#20"],
      "An invalid textPath reference renders none of its contents."⟩,
    ⟨``invalid_text_path_renders_nothing, .spec, s, a, "-",
      ["text.TextPathElement#6", "linking.processingIRI#20"],
      "A textPath whose reference is missing or not a path renders none of its contents."⟩,
    ⟨``path_transform_applied, .spec, s, a, "-", ["text.TextPathElement#7"],
      "The referenced path's transform is applied to the layout path geometry."⟩ ]

end SvgSkiaLean.Spec.Text.TextPathElement
