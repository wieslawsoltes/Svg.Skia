import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — primitive parameter mapping

  `CalculateHorizontal`/`CalculateVertical` (+`Number` variants), `GetPoint3`, `GetBlendMode`,
  `CreateComposite`, `GetColorChannel`, `CreateDisplacementMap`, `CreateBlur`, `CreateOffset`,
  `CreateMorphology`, `CreateFlood`. SVG 1.1 §15.7.3 (`primitiveUnits="objectBoundingBox"` makes
  numbers fractions of the bounding box), §15.12/§15.17 (`feGaussianBlur`/`feMorphology`: negative is
  an error, zero disables the effect), §15.11 (`feComposite` arithmetic), §15.15 (channel selectors).
  Non-finite floats are `none`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPrimitiveParams

/-- `CalculateHorizontal`: `device` is `ToDeviceValue` (against the bbox in OBB mode). -/
def calcAxis (obb pct : Bool) (device extent : Rat) : Rat :=
  if obb then (if pct then device else device * extent) else device

/-- `CalculateHorizontalNumber`/`CalculateVerticalNumber`: a percentage falls back. -/
def calcNumber (obb pct : Bool) (device extent fallback : Rat) : Rat :=
  if pct then fallback else calcAxis obb pct device extent

theorem obb_number_is_fraction (device w : Rat) : calcAxis true false device w = device * w ∧
    calcAxis false false device w = device := ⟨rfl, rfl⟩

/-- `CalculateVertical`: the same rule against the bounding-box height. -/
theorem obb_vertical_fraction (device h : Rat) :
    calcAxis true false device h = device * h ∧ calcAxis true true device h = device ∧
    calcAxis false true device h = device := ⟨rfl, rfl, rfl⟩

theorem number_percentage_falls_back (obb : Bool) (d e f : Rat) : calcNumber obb true d e f = f := rfl

theorem vertical_same_rule (obb : Bool) (d h f : Rat) : calcNumber obb false d h f = calcAxis obb false d h := rfl

/-- `GetPoint3` on a bbox `(left, top, width, height)` with `otherPct` = `CalculateOtherPercentageValue`. -/
def point3 (obb : Bool) (l t w h otherPct x y z : Rat) : Rat × Rat × Rat :=
  if obb then (l + x * w, t + y * h, z * otherPct) else (x, y, z)

theorem point3_corners (l t w h o z : Rat) :
    point3 true l t w h o 0 0 z = (l, t, z * o) ∧ point3 true l t w h o 1 1 z = (l + w, t + h, z * o) ∧
    point3 false l t w h o 3 4 z = (3, 4, z) := by
  simp [point3, Rat.add_zero]

/-! ## Enumerations -/

inductive BlendMode
  | normal | multiply | screen | overlay | darken | lighten | colorDodge | colorBurn | hardLight
  | softLight | difference | exclusion | hue | saturation | color | luminosity
  deriving DecidableEq, Repr

inductive SKBlend
  | srcOver | multiply | screen | overlay | darken | lighten | colorDodge | colorBurn | hardLight
  | softLight | difference | exclusion | hue | saturation | color | luminosity
  | srcIn | srcOut | srcATop | xor
  deriving DecidableEq, Repr

/-- `GetBlendMode`. -/
def blendMode : BlendMode → SKBlend
  | .normal => .srcOver | .multiply => .multiply | .screen => .screen | .overlay => .overlay
  | .darken => .darken | .lighten => .lighten | .colorDodge => .colorDodge | .colorBurn => .colorBurn
  | .hardLight => .hardLight | .softLight => .softLight | .difference => .difference
  | .exclusion => .exclusion | .hue => .hue | .saturation => .saturation | .color => .color
  | .luminosity => .luminosity

def blendBack : SKBlend → Option BlendMode
  | .srcOver => some .normal | .multiply => some .multiply | .screen => some .screen
  | .overlay => some .overlay | .darken => some .darken | .lighten => some .lighten
  | .colorDodge => some .colorDodge | .colorBurn => some .colorBurn | .hardLight => some .hardLight
  | .softLight => some .softLight | .difference => some .difference | .exclusion => some .exclusion
  | .hue => some .hue | .saturation => some .saturation | .color => some .color
  | .luminosity => some .luminosity | _ => none

/-- Every `feBlend` mode maps to its own Skia blend mode (the mapping is injective). -/
theorem blend_mode_injective (m : BlendMode) : blendBack (blendMode m) = some m := by
  cases m <;> rfl

inductive Operator
  | over | inOp | out | atop | xor | arithmetic
  deriving DecidableEq, Repr

/-- `CreateComposite`: a blend mode, or the arithmetic coefficients. -/
def composite (op : Operator) (k1 k2 k3 k4 : Rat) : SKBlend ⊕ (Rat × Rat × Rat × Rat) :=
  match op with
  | .arithmetic => .inr (k1, k2, k3, k4)
  | .over => .inl .srcOver | .inOp => .inl .srcIn | .out => .inl .srcOut
  | .atop => .inl .srcATop | .xor => .inl .xor

/-- Skia's arithmetic `k1·src·dst + k2·src + k3·dst + k4` with `src` = foreground (`in`) and
    `dst` = background (`in2`) is SVG's `k1·i1·i2 + k2·i1 + k3·i2 + k4`. -/
def skArith (k : Rat × Rat × Rat × Rat) (src dst : Rat) : Rat := k.1 * src * dst + k.2.1 * src + k.2.2.1 * dst + k.2.2.2

theorem arithmetic_matches_spec (k1 k2 k3 k4 i1 i2 : Rat) :
    composite .arithmetic k1 k2 k3 k4 = .inr (k1, k2, k3, k4) ∧
    skArith (k1, k2, k3, k4) i1 i2 = k1 * i1 * i2 + k2 * i1 + k3 * i2 + k4 := ⟨rfl, rfl⟩

theorem porter_duff_operators (k1 k2 k3 k4 : Rat) :
    composite .over k1 k2 k3 k4 = .inl .srcOver ∧ composite .inOp k1 k2 k3 k4 = .inl .srcIn ∧
    composite .out k1 k2 k3 k4 = .inl .srcOut ∧ composite .atop k1 k2 k3 k4 = .inl .srcATop ∧
    composite .xor k1 k2 k3 k4 = .inl .xor := by
  simp [composite]

inductive Channel
  | r | g | b | a
  deriving DecidableEq, Repr

/-- `GetColorChannel` (input enum may carry an unknown value: `none` ↦ `A`). -/
def colorChannel : Option Channel → Channel
  | some c => c
  | none => .a

theorem channel_identity (c : Channel) : colorChannel (some c) = c ∧ colorChannel none = .a := ⟨rfl, rfl⟩

/-- `CreateDisplacementMap`: OBB scales `scale` by the bbox's "other" percentage; non-finite → error. -/
def displacementScale (obb : Bool) (scale otherPct : Option Rat) : Option Rat :=
  if obb then (do let s ← scale; let o ← otherPct; pure (s * o)) else scale

theorem displacement_scale_rules (s o : Rat) :
    displacementScale true (some s) (some o) = some (s * o) ∧ displacementScale false (some s) none = some s ∧
    displacementScale true none (some o) = none := by
  simp [displacementScale]

/-! ## Blur, offset, morphology, flood -/

inductive Out (F : Type)
  | error
  | passThrough
  | blur (sx sy : Rat)
  | offset (dx dy : Rat)
  | morph (dilate : Bool) (rx ry : Int)

/-- `CreateBlur` on the (OBB-scaled) deviations; `hasInput` = `input is { }`. -/
def blur {F : Type} (sx sy : Option Rat) (hasInput : Bool) : Out F :=
  match sx, sy with
  | some x, some y =>
    if x < 0 ∨ y < 0 then .error
    else if x ≤ 0 ∧ y ≤ 0 ∧ hasInput then .passThrough
    else .blur x y
  | _, _ => .error

theorem blur_negative_error {F : Type} (x y : Rat) (b : Bool) (h : x < 0 ∨ y < 0) :
    (blur (some x) (some y) b : Out F) = .error := by
  simp [blur, h]

theorem blur_zero_passes_input {F : Type} : (blur (some 0) (some 0) true : Out F) = .passThrough := by
  simp [blur]

theorem blur_positive_sigmas {F : Type} (x y : Rat) (b : Bool) (hx : 0 ≤ x) (hy : 0 ≤ y) (h : 0 < x ∨ 0 < y) :
    (blur (some x) (some y) b : Out F) = .blur x y := by
  have h1 : ¬(x < 0 ∨ y < 0) := by grind
  have h2 : ¬(x ≤ 0 ∧ y ≤ 0 ∧ b = true) := by grind
  simp only [blur, h1, h2, ite_false]

/-- `CreateOffset`. -/
def offset {F : Type} (dx dy : Option Rat) : Out F :=
  match dx, dy with
  | some x, some y => .offset x y
  | _, _ => .error

theorem offset_carries (dx dy : Rat) (F : Type) : (offset (some dx) (some dy) : Out F) = .offset dx dy ∧
    (offset none (some dy) : Out F) = .error := ⟨rfl, rfl⟩

/-- `CreateMorphology`: kernel radii are `max(1, ceil r)` on positive axes, 0 otherwise. -/
def kernelRadius (r : Rat) : Int := if r ≤ 0 then 0 else max 1 r.ceil

def morphology {F : Type} (rx ry : Option Rat) (op : Option Bool) : Out F :=
  match rx, ry with
  | some x, some y =>
    if x < 0 ∨ y < 0 then .error
    else if x ≤ 0 ∧ y ≤ 0 then .passThrough
    else match op with
      | some d => .morph d (kernelRadius x) (kernelRadius y)
      | none => .error
  | _, _ => .error

theorem kernel_radius_covers (r : Rat) (h : 0 < r) : r ≤ kernelRadius r ∧ 1 ≤ kernelRadius r := by
  have : ¬ r ≤ 0 := by grind
  simp only [kernelRadius, this, ite_false]
  have := @Rat.le_ceil r
  constructor
  · have hm : r.ceil ≤ max 1 r.ceil := Int.le_max_right _ _
    have : ((r.ceil : Int) : Rat) ≤ ((max 1 r.ceil : Int) : Rat) := by exact_mod_cast hm
    grind
  · exact Int.le_max_left _ _

theorem morphology_rules {F : Type} (x y : Rat) (op : Option Bool) :
    (x < 0 ∨ y < 0 → (morphology (some x) (some y) op : Out F) = .error) ∧
    (morphology (some 0) (some 0) op : Out F) = .passThrough := by
  constructor
  · intro h; simp [morphology, h]
  · simp [morphology]

/-- `CreateFlood`: colour with combined alpha, painted over `cropRect ?? filterRegion`. -/
def flood {R : Type} (rgb : Nat × Nat × Nat) (alpha : Nat) (combine : Nat → Nat) (crop : Option R) (region : R) :
    (Nat × Nat × Nat × Nat) × R :=
  ((rgb.1, rgb.2.1, rgb.2.2, combine alpha), crop.getD region)

theorem flood_fields {R : Type} (rgb : Nat × Nat × Nat) (a : Nat) (c : Nat → Nat) (crop : Option R) (region : R) :
    (flood rgb a c crop region).1 = (rgb.1, rgb.2.1, rgb.2.2, c a) ∧
    (crop = none → (flood rgb a c crop region).2 = region) := by
  refine ⟨rfl, fun h => by simp [flood, h]⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``obb_number_is_fraction, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L475-L489", ["attribute.primitiveUnits"],
      "In objectBoundingBox units a number is a fraction of the bounding-box width."⟩,
    ⟨``number_percentage_falls_back, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L507-L508", ["attribute.dx"],
      "A percentage where a number is expected falls back to the default."⟩,
    ⟨``vertical_same_rule, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L510-L511", ["attribute.dy"],
      "CalculateVerticalNumber applies the same rule on the vertical axis."⟩,
    ⟨``obb_vertical_fraction, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L491-L505", ["attribute.primitiveUnits"],
      "CalculateVertical scales plain numbers by the bounding-box height in OBB units."⟩,
    ⟨``point3_corners, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L389-L398", ["filters.fePointLightElement", "attribute.primitiveUnits"],
      "Light positions in OBB units map 0 and 1 to the bounding-box edges."⟩,
    ⟨``blend_mode_injective, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L513-L535", ["filters.feBlendElement", "attribute.mode"],
      "Every feBlend mode maps to its own Skia blend mode."⟩,
    ⟨``arithmetic_matches_spec, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L265-L289", ["filters.feCompositeElement", "attribute.k1"],
      "The arithmetic operator computes k1*i1*i2 + k2*i1 + k3*i2 + k4 with i1 = in and i2 = in2."⟩,
    ⟨``porter_duff_operators, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L265-L289", ["filters.feCompositeElement", "attribute.operator"],
      "over/in/out/atop/xor map to the matching Porter-Duff modes."⟩,
    ⟨``channel_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L453-L463", ["attribute.xChannelSelector"],
      "Channel selectors map R/G/B/A to themselves (unknown values to A)."⟩,
    ⟨``displacement_scale_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L465-L482", ["filters.feDisplacementMapElement", "attribute.scale"],
      "The displacement scale is multiplied by the bbox percentage base in OBB units."⟩,
    ⟨``blur_negative_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L49-L71", ["filters.feGaussianBlurElement", "attribute.stdDeviation"],
      "A negative stdDeviation is an error."⟩,
    ⟨``blur_zero_passes_input, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L49-L71", ["filters.feGaussianBlurElement"],
      "A zero stdDeviation passes the input through."⟩,
    ⟨``blur_positive_sigmas, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L49-L71", ["filters.feGaussianBlurElement"],
      "A positive stdDeviation blurs with exactly those sigmas."⟩,
    ⟨``offset_carries, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L360-L372", ["filters.feOffsetElement"],
      "feOffset carries dx and dy; a non-finite offset is an error."⟩,
    ⟨``kernel_radius_covers, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L294-L324", ["filters.feMorphologyElement", "attribute.radius"],
      "Morphology kernel radii round fractional radii up to at least one pixel."⟩,
    ⟨``morphology_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L294-L324", ["filters.feMorphologyElement"],
      "A negative radius is an error and a zero radius passes the input through."⟩,
    ⟨``flood_fields, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L16-L47", ["filters.feFloodElement", "property.flood-opacity"],
      "feFlood paints the flood colour with combined alpha over the crop rect or filter region."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPrimitiveParams
