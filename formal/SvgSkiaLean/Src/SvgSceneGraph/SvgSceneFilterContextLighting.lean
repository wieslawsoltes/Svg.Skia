import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — lighting, drop shadow, convolution parameters

  `CreateDiffuseLighting`, `CreateSpecularLighting` (SVG 1.1 §15.14/§15.22: constants are made
  non-negative, `specularExponent` is clamped to `[1, 128]`, a spot light's cone falls back to 90°),
  `GetFilterPrimitiveColor` (non-colour paint ↦ opaque black), `ConvertToFilterColorSpace`,
  `CreateDropShadow` (Filter Effects defaults `stdDeviation=2`, `dx=dy=2`), and the parameter
  pipeline of `CreateConvolveMatrix` with `IsValidConvolveOrder`/`IsValidConvolveTarget` (§15.13).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextLighting

/-! ## Lighting -/

def nonneg (k : Rat) : Rat := if k < 0 then 0 else k

def clampExponent (e : Rat) : Rat := if e < 1 then 1 else if e > 128 then 128 else e

/-- `limitingConeAngle`: NaN (`none`) or beyond ±90° becomes 90°. -/
def coneAngle (a : Option Rat) : Rat :=
  match a with
  | none => 90
  | some a => if a > 90 ∨ a < -90 then 90 else a

inductive Light
  | distant (azimuth elevation : Rat)
  | point (x y z : Rat)
  | spot (x y z px py pz exponent : Rat) (cone : Option Rat)

/-- The backend light: kind tag, constant, exponent (spot only) and cone. -/
structure Lit where
  constant : Rat
  spotExponent : Option Rat
  cone : Option Rat
  deriving DecidableEq, Repr

/-- `CreateDiffuseLighting` (`light = none`: no light source child). -/
def diffuse (light : Option Light) (kd : Rat) : Option Lit :=
  match light with
  | none => none
  | some (.distant _ _) => some ⟨nonneg kd, none, none⟩
  | some (.point _ _ _) => some ⟨nonneg kd, none, none⟩
  | some (.spot _ _ _ _ _ _ e c) => some ⟨nonneg kd, some (clampExponent e), some (coneAngle c)⟩

/-- `CreateSpecularLighting`: as diffuse, plus the clamped surface `specularExponent`. -/
def specular (light : Option Light) (ks exponent : Rat) : Option (Lit × Rat) :=
  (diffuse light ks).map (·, clampExponent exponent)

theorem lighting_params_in_range (light : Option Light) (k : Rat) (l : Lit) (h : diffuse light k = some l) :
    0 ≤ l.constant ∧ (∀ e, l.spotExponent = some e → 1 ≤ e ∧ e ≤ 128) ∧
    (∀ c, l.cone = some c → -90 ≤ c ∧ c ≤ 90) := by
  unfold diffuse at h
  have hk : 0 ≤ nonneg k := by unfold nonneg; split <;> grind
  split at h <;> simp only [Option.some.injEq, reduceCtorEq] at h <;> subst h
  · exact ⟨hk, by simp, by simp⟩
  · exact ⟨hk, by simp, by simp⟩
  · rename_i e c
    refine ⟨hk, fun x hx => ?_, fun x hx => ?_⟩
    · simp only [Option.some.injEq] at hx; subst hx; unfold clampExponent; split <;> (try split) <;> grind
    · simp only [Option.some.injEq] at hx; subst hx; unfold coneAngle; split <;> (try split) <;> grind

theorem no_light_source_error (k : Rat) (e : Rat) : diffuse none k = none ∧ specular none k e = none := ⟨rfl, rfl⟩

theorem specular_exponent_clamped (light : Option Light) (ks e : Rat) (l : Lit) (x : Rat)
    (h : specular light ks e = some (l, x)) : 1 ≤ x ∧ x ≤ 128 := by
  simp only [specular, Option.map_eq_some_iff, Prod.mk.injEq] at h
  obtain ⟨_, _, _, rfl⟩ := h
  unfold clampExponent; split <;> (try split) <;> grind

/-- `GetFilterPrimitiveColor`: a (resolved) colour server gives its colour, anything else black. -/
def primitiveColor (resolved : Option (Nat × Nat × Nat × Nat)) : Nat × Nat × Nat × Nat :=
  resolved.getD (0, 0, 0, 255)

theorem primitive_color_default (c : Nat × Nat × Nat × Nat) :
    primitiveColor (some c) = c ∧ primitiveColor none = (0, 0, 0, 255) := ⟨rfl, rfl⟩

/-- `ConvertToFilterColorSpace`: only linearRGB converts (per colour channel; alpha kept). -/
def toFilterSpace (linear : Bool) (conv : Nat → Nat) (c : Nat × Nat × Nat × Nat) : Nat × Nat × Nat × Nat :=
  if linear then (conv c.1, conv c.2.1, conv c.2.2.1, c.2.2.2) else c

theorem filter_space_alpha_kept (lin : Bool) (conv : Nat → Nat) (c : Nat × Nat × Nat × Nat) :
    (toFilterSpace lin conv c).2.2.2 = c.2.2.2 ∧ toFilterSpace false conv c = c := by
  cases lin <;> simp [toFilterSpace]

/-! ## `CreateDropShadow` -/

inductive G
  | input
  | alpha (g : G)
  | blur (sx sy : Rat) (g : G)
  | offset (dx dy : Rat) (g : G)
  | colorize (r g b a : Nat) (x : G)
  | merge (xs : List G)
  | src
  deriving Repr

/-- `stdDeviation` / `dx` / `dy` are `none` when absent (defaults 2) or `some` value. -/
def dropShadow (sd : Option (Rat × Rat)) (dx dy : Option Rat) (color : Nat × Nat × Nat) (alpha : Nat)
    (hasMergeInput : Bool) : Option G :=
  let (sx, sy) := sd.getD (2, 2)
  if sx < 0 ∨ sy < 0 then none
  else
    let shadow := G.colorize color.1 color.2.1 color.2.2 alpha
      (.offset (dx.getD 2) (dy.getD 2) (.blur sx sy (.alpha .input)))
    some (if hasMergeInput then .merge [shadow, .src] else shadow)

theorem drop_shadow_defaults (c : Nat × Nat × Nat) (a : Nat) :
    dropShadow none none none c a true =
      some (.merge [.colorize c.1 c.2.1 c.2.2 a (.offset 2 2 (.blur 2 2 (.alpha .input))), .src]) := by
  have : ¬((2 : Rat) < 0) := by decide
  simp [dropShadow, this]

theorem drop_shadow_negative_error (sx sy : Rat) (dx dy : Option Rat) (c : Nat × Nat × Nat) (a : Nat) (m : Bool)
    (h : sx < 0 ∨ sy < 0) : dropShadow (some (sx, sy)) dx dy c a m = none := by
  simp [dropShadow, h]

/-! ## `CreateConvolveMatrix` -/

/-- `IsValidConvolveOrder` (positive integer, representable as `int`). -/
def validOrder (o : Rat) : Bool := decide (0 < o) && decide (o ≤ 2147483647) && o.den == 1

theorem valid_order_iff (o : Rat) : validOrder o = true ↔ 0 < o ∧ o ≤ 2147483647 ∧ o.den = 1 := by
  simp [validOrder, and_assoc]

/-- `IsValidConvolveTarget`. -/
def validTarget (t : Int) (order : Nat) : Bool := decide (0 ≤ t) && decide (t < order)

theorem valid_target_iff (t : Int) (o : Nat) : validTarget t o = true ↔ 0 ≤ t ∧ t < o := by
  simp [validTarget]

/-- Divisor handling: an explicit zero is an error; otherwise the kernel sum, or 1 when it is 0. -/
def divisor (explicit : Option Rat) (kernel : List Rat) : Option Rat :=
  match explicit with
  | some 0 => none
  | some d => some d
  | none => let s := kernel.sum; some (if s = 0 then 1 else s)

/-- The kernel handed to Skia is the SVG kernel reversed (rotated 180°), as the convolution formula
    indexes `kernelMatrix[orderX-kx-1, orderY-ky-1]`. -/
def backendKernel (k : List Rat) : List Rat := k.reverse

theorem default_divisor_normalises (k : List Rat) (h : k.sum ≠ 0) :
    divisor none k = some k.sum ∧ (1 / k.sum) * k.sum = 1 := by
  refine ⟨by simp [divisor, h], ?_⟩
  rw [Rat.div_mul_cancel h]

theorem explicit_zero_divisor_error (k : List Rat) : divisor (some 0) k = none := rfl

theorem kernel_reversed (k : List Rat) (i : Nat) (hi : i < k.length) :
    (backendKernel k)[i]? = k[k.length - 1 - i]? := by
  simp only [backendKernel, List.getElem?_reverse hi]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``lighting_params_in_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L407-L458", ["filters.feDiffuseLightingElement", "filters.feSpotLightElement"],
      "Diffuse lighting uses a non-negative constant, a spot exponent in [1,128] and a cone in [-90,90]."⟩,
    ⟨``no_light_source_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L407-L458", ["filters.feDiffuseLightingElement"],
      "Lighting without a light source produces no filter."⟩,
    ⟨``specular_exponent_clamped, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L374-L433", ["filters.feSpecularLightingElement", "attribute.specularExponent"],
      "The specular exponent is clamped to [1, 128]."⟩,
    ⟨``primitive_color_default, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L510-L523", ["property.lighting-color", "property.flood-color"],
      "Primitive colours are the resolved colour or opaque black."⟩,
    ⟨``filter_space_alpha_kept, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L491-L508", ["property.color-interpolation-filters"],
      "ConvertToFilterColorSpace keeps alpha and only converts for linearRGB."⟩,
    ⟨``drop_shadow_defaults, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L525-L578", [],
      "feDropShadow defaults to stdDeviation 2 and offset (2, 2), merged under the source."⟩,
    ⟨``drop_shadow_negative_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L525-L578", ["attribute.stdDeviation"],
      "A negative drop-shadow deviation is an error."⟩,
    ⟨``valid_order_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L378-L379", ["filters.feConvolveMatrixElement", "attribute.order"],
      "IsValidConvolveOrder accepts exactly positive integers up to int.MaxValue."⟩,
    ⟨``valid_target_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L381-L382", ["attribute.targetX", "attribute.targetY"],
      "IsValidConvolveTarget accepts exactly 0 <= target < order."⟩,
    ⟨``default_divisor_normalises, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L298-L376", ["filters.feConvolveMatrixElement", "attribute.divisor"],
      "The default divisor is the kernel sum, so the gain normalises the kernel."⟩,
    ⟨``explicit_zero_divisor_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L298-L376", ["attribute.divisor"],
      "An explicit zero divisor is an error."⟩,
    ⟨``kernel_reversed, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L298-L376", ["filters.feConvolveMatrixElement", "attribute.kernelMatrix"],
      "The backend kernel is the SVG kernel rotated by 180 degrees."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextLighting
