import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # SVG 1.1 §15.8 light sources, §15.14 `feDiffuseLighting`, §15.22 `feSpecularLighting`

  * `feDistantLight`: `L = (cos az·cos el, sin az·cos el, sin el)` (exact `(cos, sin)` pairs);
  * `fePointLight` / `feSpotLight`: `L = (Lx - x, Ly - y, Lz - Z(x,y))` normalised;
    spot colour `Lr = light·(-L·S)^specularExponent`, zero if `L·S ≥ 0` or outside the cone;
  * surface `Z = surfaceScale · I(x,y)`, normal from the Sobel kernels
    (`N = (Nx, Ny, 1)/|·|`);
  * diffuse `kd·(N·L)·Lr` with alpha 1; specular `ks·(N·H)^exp·Lr` with alpha `max(Sr,Sg,Sb)`.
-/

namespace SvgSkiaLean.Spec.Filters.Lighting
open SvgSkiaLean.Core.Models.Rat

structure V3 where
  x : Rat
  y : Rat
  z : Rat
  deriving Repr, DecidableEq

def V3.dot (a b : V3) : Rat := a.x * b.x + a.y * b.y + a.z * b.z

/-- `feDistantLight` direction from `(cos az, sin az)` and `(cos el, sin el)`. -/
def distantL (ca sa ce se : Rat) : V3 := ⟨ca * ce, sa * ce, se⟩

theorem distant_light_unit (ca sa ce se : Rat) (h1 : ca * ca + sa * sa = 1)
    (h2 : ce * ce + se * se = 1) : (distantL ca sa ce se).dot (distantL ca sa ce se) = 1 := by
  simp only [V3.dot, distantL]
  have : ca * ce * (ca * ce) + sa * ce * (sa * ce) = (ca * ca + sa * sa) * (ce * ce) := by grind
  rw [this, h1]; grind

/-- Unnormalised point/spot light vector at surface point `(x, y, z)`. -/
def pointL (light : V3) (x y z : Rat) : V3 := ⟨light.x - x, light.y - y, light.z - z⟩

theorem point_light_toward_source (light : V3) (x y z : Rat) :
    (pointL light x y z).x + x = light.x ∧ (pointL light x y z).z + z = light.z := by
  simp only [pointL]; constructor <;> grind

/-- Interior Sobel normal (unnormalised, `dx = dy = 1`). -/
def interiorNormal (I : Int → Int → Rat) (ss : Rat) (x y : Int) : V3 :=
  ⟨-ss * (1 / 4) * ((I (x+1) (y-1) + 2 * I (x+1) y + I (x+1) (y+1)) -
                    (I (x-1) (y-1) + 2 * I (x-1) y + I (x-1) (y+1))),
   -ss * (1 / 4) * ((I (x-1) (y+1) + 2 * I x (y+1) + I (x+1) (y+1)) -
                    (I (x-1) (y-1) + 2 * I x (y-1) + I (x+1) (y-1))), 1⟩

/-- Top-left corner Sobel normal. -/
def topLeftNormal (I : Int → Int → Rat) (ss : Rat) (x y : Int) : V3 :=
  ⟨-ss * (2 / 3) * ((-2 * I x y + 2 * I (x+1) y) + (-I x (y+1) + I (x+1) (y+1))),
   -ss * (2 / 3) * ((-2 * I x y - I (x+1) y) + (2 * I x (y+1) + I (x+1) (y+1))), 1⟩

/-- A flat alpha surface has normal `(0, 0, 1)` everywhere; a linear ramp `I = a·x + b·y` gives
    the same normal `(-2·ss·a, -2·ss·b, 1)` from the interior and the corner kernels (the
    kernels consistently estimate twice the per-pixel slope). -/
theorem sobel_normals (ss c a b : Rat) (x y : Int) :
    interiorNormal (fun _ _ => c) ss x y = ⟨0, 0, 1⟩ ∧
    topLeftNormal (fun _ _ => c) ss x y = ⟨0, 0, 1⟩ ∧
    interiorNormal (fun u v => a * u + b * v) ss x y = ⟨-2 * ss * a, -2 * ss * b, 1⟩ ∧
    topLeftNormal (fun u v => a * u + b * v) ss x y = ⟨-2 * ss * a, -2 * ss * b, 1⟩ := by
  simp only [interiorNormal, topLeftNormal, V3.mk.injEq, Rat.intCast_add, Rat.intCast_sub, Rat.intCast_one]
  refine ⟨⟨?_, ?_, trivial⟩, ⟨?_, ?_, trivial⟩, ⟨?_, ?_, trivial⟩, ⟨?_, ?_, trivial⟩⟩ <;> grind

/-- Diffuse colour channel and specular channel. -/
def diffuse (kd : Rat) (n l : V3) (lc : Rat) : Rat := kd * n.dot l * lc
def specular (ks : Rat) (exp : Nat) (n h : V3) (lc : Rat) : Rat := ks * (n.dot h) ^ exp * lc

/-- Flat surface under a distant light: `kd·sin(el)·Lr`; overhead light gives `kd·Lr`, a light
    on the horizon gives nothing; diffuse output alpha is 1. -/
theorem diffuse_flat_distant (kd lc ca sa ce se : Rat) :
    diffuse kd ⟨0, 0, 1⟩ (distantL ca sa ce se) lc = kd * se * lc ∧
    diffuse kd ⟨0, 0, 1⟩ (distantL ca sa 0 1) lc = kd * lc ∧
    diffuse kd ⟨0, 0, 1⟩ (distantL ca sa 1 0) lc = 0 := by
  simp only [diffuse, V3.dot, distantL]; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- Overhead light on a flat surface: `H = (0,0,1)`, so specular is `ks·Lr` for any exponent;
    specular alpha is the maximum channel. -/
theorem specular_overhead (ks lc : Rat) (exp : Nat) :
    specular ks exp ⟨0, 0, 1⟩ ⟨0, 0, 1⟩ lc = ks * lc := by
  simp only [specular, V3.dot]
  have : (0 * 0 + 0 * 0 + 1 * 1 : Rat) = 1 := by grind
  have h1 : ∀ n : Nat, (1 : Rat) ^ n = 1 := by
    intro n; induction n with
    | zero => rfl
    | succ n ih => rw [Rat.pow_succ, ih]; grind
  rw [this, h1]; grind

def specularAlpha (r g b : Rat) : Rat := rmax r (rmax g b)

theorem specular_alpha_max (r g b : Rat) :
    r ≤ specularAlpha r g b ∧ g ≤ specularAlpha r g b ∧ b ≤ specularAlpha r g b := by
  simp only [specularAlpha]
  exact ⟨le_rmax_left _ _, Rat.le_trans (le_rmax_left _ _) (le_rmax_right _ _),
    Rat.le_trans (le_rmax_right _ _) (le_rmax_right _ _)⟩

/-- Spot light colour: `light·(-L·S)^e`, zero when `L·S ≥ 0` or `-L·S < cos(cone)`. -/
def spotColor (light : Rat) (e : Nat) (ls : Rat) (cosCone : Option Rat) : Rat :=
  if 0 ≤ ls then 0
  else match cosCone with
    | some cc => if -ls < cc then 0 else light * (-ls) ^ e
    | none => light * (-ls) ^ e

theorem spot_cone_rules (light ls cc : Rat) (e : Nat) :
    (0 ≤ ls → spotColor light e ls none = 0) ∧
    (ls < 0 → -ls < cc → spotColor light e ls (some cc) = 0) ∧
    spotColor light 1 (-1) none = light := by
  refine ⟨fun h => by simp [spotColor, h], fun h1 h2 => ?_, ?_⟩
  · have : ¬ 0 ≤ ls := by grind
    simp [spotColor, this, h2]
  · have : ¬ (0 : Rat) ≤ -1 := by grind
    simp only [spotColor, this, ite_false]; grind

/-- `specularExponent` must lie in `[1, 128]`. -/
def specularExponentValid (e : Rat) : Bool := decide (1 ≤ e ∧ e ≤ 128)

theorem specular_exponent_range :
    specularExponentValid 1 = true ∧ specularExponentValid 0 = false ∧
    specularExponentValid 129 = false := by
  simp only [specularExponentValid, decide_eq_true_eq, decide_eq_false_iff_not]
  refine ⟨?_, ?_, ?_⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let ls := "spec:filters.html#LightSourceDefinitions"
  let d := "spec:filters.html#feDiffuseLightingElement"
  let sp := "spec:filters.html#feSpecularLightingElement"
  [ ⟨``distant_light_unit, .spec, s, ls, "-",
      ["filters.LightSourceDefinitions", "filters.LightSourceIntro", "filters.feDistantLightElement",
       "element.feDistantLight", "attribute.azimuth", "attribute.elevation",
       "filters.InterfaceSVGFEDistantLightElement"],
      "feDistantLight direction is a unit vector."⟩,
    ⟨``point_light_toward_source, .spec, s, ls, "-",
      ["filters.fePointLightElement", "element.fePointLight", "attribute.z",
       "filters.InterfaceSVGFEPointLightElement"],
      "Point/spot light vectors point from the surface to the light."⟩,
    ⟨``sobel_normals, .spec, s, d, "-",
      ["filters.feDiffuseLightingElement#3", "filters.feSpecularLightingElement#1", "filters.feDiffuseLightingElement", "attribute.surfaceScale", "attribute.kernelUnitLength"],
      "Sobel normals: flat surfaces face the viewer; ramps agree between interior and corner kernels."⟩,
    ⟨``diffuse_flat_distant, .spec, s, d, "-",
      ["filters.feDiffuseLightingElement", "element.feDiffuseLighting", "attribute.diffuseConstant",
       "property.lighting-color", "filters.LightingColorProperty",
       "filters.InterfaceSVGFEDiffuseLightingElement"],
      "Diffuse lighting of a flat surface is kd*sin(elevation)*light colour."⟩,
    ⟨``specular_overhead, .spec, s, sp, "-",
      ["filters.feSpecularLightingElement", "element.feSpecularLighting",
       "attribute.specularConstant", "attribute.specularExponent",
       "filters.InterfaceSVGFESpecularLightingElement"],
      "Specular lighting with an overhead light on a flat surface is ks*light colour."⟩,
    ⟨``specular_alpha_max, .spec, s, sp, "-", ["filters.feSpecularLightingElement"],
      "Specular alpha is max(Sr, Sg, Sb)."⟩,
    ⟨``spot_cone_rules, .spec, s, ls, "-",
      ["filters.feSpotLightElement", "element.feSpotLight", "attribute.pointsAtX",
       "attribute.pointsAtY", "attribute.pointsAtZ", "attribute.limitingConeAngle",
       "attribute.specularExponent", "filters.InterfaceSVGFESpotLightElement"],
      "Spot lights are dark behind (L.S >= 0) and outside the limiting cone."⟩,
    ⟨``specular_exponent_range, .spec, s, sp, "-", ["attribute.specularExponent"],
      "specularExponent must lie in [1, 128]."⟩ ]

end SvgSkiaLean.Spec.Filters.Lighting
