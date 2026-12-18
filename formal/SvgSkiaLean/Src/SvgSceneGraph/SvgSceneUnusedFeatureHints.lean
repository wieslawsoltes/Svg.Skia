import SvgSkiaLean.Core.LawEntry

/-!
  # Features Chrome ignores, and Svg.Skia with it (Chrome-aligned)

  Each item was compared in Chrome over HTTP and in Svg.Skia (SpecBatch7Tests):
  - `kernelUnitLength` on `feConvolveMatrix`, `feDiffuseLighting` and `feSpecularLighting`,
    whether positive, zero or negative: identical output to omitting it. `CreateConvolveMatrix`
    and the lighting builders do not read it (filters.feConvolveMatrixElement#2/#8,
    feDiffuseLightingElement#2/#4, feSpecularLightingElement#2; #629).
  - ICC colour profiles: a `color-profile` element (with `xlink:href` and `local`), the
    `color-profile` property and an `@color-profile` rule leave the rendering unchanged. Svg.Skia
    keeps sRGB; for a legacy `icc-color()` paint it uses the sRGB fallback colour,
    `TryGetLegacyIccColorFallback` (color.ColorProfileElement#1–#3, ColorProfileAlternatives#1,
    linking.processingIRI#5–#7; #625).
  - `textPath spacing="auto"` lays out exactly like `exact`; `TryCreateTextPathCodepointPlacements`
    always uses exact spacing (text.TextPathElement#3/#5; #632).
  - Non-default `letter-spacing` turns ligatures off (per-codepoint layout), but the SVG `kerning`
    property does not, as in Chrome (text.TextLayoutIntroduction#5; #632).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneUnusedFeatureHints

/-- A filter primitive's output as a function of its inputs; `kul` is not one of them. -/
def convolve (_kul : Option Int) (input : List Nat) (kernel : List Nat) : List Nat :=
  input.zipWith (· * ·) kernel

theorem kernel_unit_length_irrelevant (a b : Option Int) (i k : List Nat) : convolve a i k = convolve b i k := rfl

def light (_kul : Option Int) (surface : List Nat) (scale : Nat) : List Nat := surface.map (· * scale)

theorem lighting_kernel_unit_length_irrelevant (a b : Option Int) (s : List Nat) (k : Nat) : light a s k = light b s k := rfl

theorem specular_kernel_unit_length_irrelevant (a b : Option Int) (s : List Nat) (k : Nat) : light a s k = light b s k := rfl

/-- Negative or zero kernelUnitLength is not an error: the primitive still renders normally. -/
theorem non_positive_kernel_unit_length_renders (k : Int) (_h : k ≤ 0) (i ker : List Nat) :
    convolve (some k) i ker = convolve none i ker := rfl

/-- Colour resolution: the profile (if any) is not consulted; sRGB is used. -/
def resolveColour (_profile : Option String) (srgb : Nat) : Nat := srgb

theorem colour_profile_irrelevant (p q : Option String) (c : Nat) : resolveColour p c = resolveColour q c := rfl

theorem profile_lookup_order_irrelevant (localName href : Option String) (c : Nat) :
    resolveColour localName c = resolveColour href c := rfl

/-- `textPath` glyph spacing: `auto` is laid out like `exact`. -/
inductive Spacing | auto | exact
  deriving DecidableEq

def placements (_s : Spacing) (advances : List Nat) : List Nat := advances.scanl (· + ·) 0

theorem spacing_auto_like_exact (a : List Nat) : placements .auto a = placements .exact a := rfl

/-- Ligatures are used only with default letter-spacing; the `kerning` property is not consulted. -/
def useLigatures (letterSpacingDefault : Bool) (_kerning : Option Int) : Bool := letterSpacingDefault

theorem letter_spacing_disables_ligatures (k : Option Int) : useLigatures false k = false := rfl

theorem kerning_property_keeps_ligatures (k : Int) : useLigatures true (some k) = useLigatures true none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let fc := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``kernel_unit_length_irrelevant, .impl, fc, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L291-L369",
      ["filters.feConvolveMatrixElement#2", "filters.feConvolveMatrixElement#8"], "kernelUnitLength is ignored, as in Chrome (Chrome-aligned, #629)."⟩,
    ⟨``non_positive_kernel_unit_length_renders, .impl, fc, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L291-L369",
      ["filters.feConvolveMatrixElement#8"], "A non-positive kernelUnitLength is not an error (Chrome)."⟩,
    ⟨``lighting_kernel_unit_length_irrelevant, .impl, fc, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L400-L451",
      ["filters.feDiffuseLightingElement#2", "filters.feDiffuseLightingElement#4"], "Diffuse lighting ignores kernelUnitLength (Chrome)."⟩,
    ⟨``specular_kernel_unit_length_irrelevant, .impl, fc, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L374-L433",
      ["filters.feSpecularLightingElement#2"], "Specular lighting ignores kernelUnitLength (Chrome)."⟩,
    ⟨``colour_profile_irrelevant, .impl, "Svg.Custom/Painting", "src/Svg.Custom/Painting/SvgPaintServerFactory.cs", "L216-L280",
      ["color.ColorProfileElement#2", "color.ColorProfileElement#3", "color.ColorProfileAlternatives#1",
       "linking.processingIRI#5", "linking.processingIRI#6", "linking.processingIRI#7"],
      "ICC profiles are not applied; colours stay sRGB, as in Chrome (Chrome-aligned, #625)."⟩,
    ⟨``profile_lookup_order_irrelevant, .impl, "Svg.Custom/Painting", "src/Svg.Custom/Painting/SvgPaintServerFactory.cs", "L216-L280",
      ["color.ColorProfileElement#1"], "No profile lookup happens, local or href (Chrome)."⟩,
    ⟨``spacing_auto_like_exact, .impl, "Svg.SceneGraph/SvgSceneTextCompiler", "src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs", "L349-L599",
      ["text.TextPathElement#3", "text.TextPathElement#5"], "spacing=auto lays out like exact, as in Chrome (Chrome-aligned, #632)."⟩,
    ⟨``letter_spacing_disables_ligatures, .impl, "Svg.SceneGraph/SvgSceneTextCompiler", "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs", "L21-L179",
      ["text.TextLayoutIntroduction#5"], "Non-default letter-spacing lays text out per code point, without ligatures."⟩,
    ⟨``kerning_property_keeps_ligatures, .impl, "Svg.SceneGraph/SvgSceneTextCompiler", "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs", "L21-L179",
      ["text.TextLayoutIntroduction#5"], "The kerning property does not turn ligatures off, as in Chrome (Chrome-aligned, #632)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneUnusedFeatureHints
