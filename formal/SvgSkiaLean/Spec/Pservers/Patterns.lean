import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §13.3 Patterns

  Tiles start at `(x + m·width, y + n·height)` for all integers `m`, `n`. Every point of the
  plane belongs to exactly one tile: the tile index is `⌊(p - x) / width⌋`. Defaults:
  `x = y = width = height = 0`, `patternUnits = objectBoundingBox`,
  `patternContentUnits = userSpaceOnUse` (ignored when `viewBox` is present); zero width or
  height means no paint; `patternTransform` is inserted to the right of the units transform.
-/

namespace SvgSkiaLean.Spec.Pservers.Patterns
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- Tile index along one axis. -/
def tileIndex (origin size p : Rat) : Int := ((p - origin) / size).floor

/-- Start of the tile containing `p`. -/
def tileStart (origin size p : Rat) : Rat := origin + tileIndex origin size p * size

/-- `p` lies in its tile: `start ≤ p < start + size`. -/
theorem point_in_its_tile (origin size p : Rat) (hs : 0 < size) :
    tileStart origin size p ≤ p ∧ p < tileStart origin size p + size := by
  simp only [tileStart, tileIndex]
  have h1 := Rat.floor_le ((p - origin) / size)
  have h2 := Rat.lt_floor_add_one ((p - origin) / size)
  simp only [Rat.intCast_add, Rat.intCast_one] at h2
  have e : (p - origin) / size * size = p - origin := Rat.div_mul_cancel (Rat.ne_of_gt hs)
  have m1 := Rat.mul_le_mul_of_nonneg_right h1 (Rat.le_of_lt hs)
  have m2 := Rat.mul_lt_mul_of_pos_right h2 hs
  constructor <;> grind

/-- Translating by one tile moves to the next tile index (the tiling is periodic). -/
theorem tile_index_periodic (origin size p : Rat) (hs : 0 < size) :
    tileIndex origin size (p + size) = tileIndex origin size p + 1 := by
  simp only [tileIndex]
  have : (p + size - origin) / size = (p - origin) / size + 1 := by
    have : size / size = 1 := by grind
    grind
  rw [this, Rat.floor_add_one]

/-- Content coordinate inside the tile (what the pattern contents see). -/
def tileLocal (origin size p : Rat) : Rat := p - tileStart origin size p

theorem tile_local_periodic (origin size p : Rat) (hs : 0 < size) :
    tileLocal origin size (p + size) = tileLocal origin size p := by
  simp only [tileLocal, tileStart, tile_index_periodic origin size p hs, Rat.intCast_add,
    Rat.intCast_one]
  grind

structure PatternAttrs where
  x : Rat := 0
  y : Rat := 0
  width : Rat := 0
  height : Rat := 0
  unitsObb : Bool := true
  contentObb : Bool := false
  hasViewBox : Bool := false

/-- Whether pattern contents are laid out in bounding-box units (`patternContentUnits` has no
    effect when `viewBox` is specified). -/
def contentUsesObb (a : PatternAttrs) : Bool := a.contentObb && !a.hasViewBox

/-- Zero (default) width/height: no paint. -/
def paints (a : PatternAttrs) : Bool := decide (0 < a.width ∧ 0 < a.height)

theorem pattern_defaults :
    ({} : PatternAttrs).unitsObb = true ∧ contentUsesObb {} = false ∧ paints {} = false ∧
    contentUsesObb { contentObb := true, hasViewBox := true } = false ∧
    contentUsesObb { contentObb := true } = true := by
  simp [contentUsesObb, paints]

/-- Pattern space to user space: `unitsTransform · patternTransform`
    (`patternTransform` is post-multiplied, i.e. applied first). -/
def patternSpace (units patternTransform : Mat) : Mat := units.concat patternTransform

theorem pattern_transform_order (u t : Mat) (p : Point) :
    (patternSpace u t).map p = u.map (t.map p) ∧ patternSpace u Mat.id = u :=
  ⟨map_concat u t p, concat_id_right u⟩

/-- `pattern` `width`/`height`: negative is an error, zero disables the pattern. -/
def patternSizeStatus (w h : Rat) : Option Bool :=
  if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem pattern_size_status (w h : Rat) :
    (patternSizeStatus w h = none ↔ (w < 0 ∨ h < 0)) ∧ patternSizeStatus 0 1 = some false := by
  refine ⟨?_, by decide⟩
  unfold patternSizeStatus; split <;> simp_all

/-- `fill`/`stroke` paint: a solid colour or a reference to a `pattern` element. -/
inductive Paint (C : Type) | solid (c : C) | patternRef (id : String)

/-- Paint applied at `(x, y)`: a referenced pattern's contents in tile-local coordinates. -/
def paintAt {C : Type} (patterns : String → Option (Rat × Rat × Rat × Rat × (Rat → Rat → C)))
    (fallback : C) : Paint C → Rat → Rat → C
  | .solid c, _, _ => c
  | .patternRef id, x, y => match patterns id with
    | some (ox, oy, w, h, content) => content (tileLocal ox w x) (tileLocal oy h y)
    | none => fallback

/-- An element filled or stroked with a pattern shows the pattern's tile contents, repeated. -/
theorem filled_with_referenced_pattern {C : Type}
    (patterns : String → Option (Rat × Rat × Rat × Rat × (Rat → Rat → C))) (fallback : C) (id : String)
    (ox oy w h : Rat) (content : Rat → Rat → C) (hp : patterns id = some (ox, oy, w, h, content))
    (hw : 0 < w) (hh : 0 < h) (x y : Rat) :
    paintAt patterns fallback (.patternRef id) x y = content (tileLocal ox w x) (tileLocal oy h y) ∧
    paintAt patterns fallback (.patternRef id) (x + w) (y + h) = paintAt patterns fallback (.patternRef id) x y := by
  simp only [paintAt, hp, tile_local_periodic ox w x hw, tile_local_periodic oy h y hh]
  exact ⟨trivial, trivial⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  ⟨``pattern_size_status, .spec, "Spec/Pservers", "spec:pservers.html#Patterns", "-",
      ["pservers.Patterns#2", "element.pattern"],
      "pattern width/height: negative is an error, zero disables the pattern."⟩ ::
  ⟨``filled_with_referenced_pattern, .spec, "Spec/Pservers", "spec:pservers.html#Patterns", "-",
      ["pservers.Patterns#1", "property.fill", "property.stroke"],
      "fill/stroke referencing a pattern paint the pattern's tiled contents."⟩ ::
  let s := "Spec/Pservers"
  let a := "spec:pservers.html#Patterns"
  let ids := ["pservers.Patterns", "element.pattern", "pservers.InterfaceSVGPatternElement"]
  [ ⟨``point_in_its_tile, .spec, s, a, "-", ids,
      "Every point lies in exactly the tile floor((p-x)/width)."⟩,
    ⟨``tile_index_periodic, .spec, s, a, "-", ids, "Tiles repeat every width / height."⟩,
    ⟨``tile_local_periodic, .spec, s, a, "-", ids,
      "Pattern contents see the same local coordinates in every tile."⟩,
    ⟨``pattern_defaults, .spec, s, a, "-",
      ids ++ ["attribute.patternUnits", "attribute.patternContentUnits", "attribute.width",
        "attribute.height"],
      "Pattern defaults; zero size paints nothing; viewBox overrides patternContentUnits."⟩,
    ⟨``pattern_transform_order, .spec, s, a, "-",
      ids ++ ["attribute.patternTransform", "pservers.Introduction", "pservers.Chapter"],
      "patternTransform is post-multiplied onto the pattern units transform."⟩ ]

end SvgSkiaLean.Spec.Pservers.Patterns
