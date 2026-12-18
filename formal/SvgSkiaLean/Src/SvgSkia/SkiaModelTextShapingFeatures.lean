import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.TextShaping.cs — `CreateHarfBuzzFeatures`

  SVG 1.1 §10.2 / §10.11: proper rendering of some scripts requires ligatures, and
  `kerning: auto` (the initial value) means the font's kerning tables are used.

  `CreateHarfBuzzFeatures(fontFeatureSettings, fontKerning, fontVariantLigatures)` returns an
  empty feature list when all three are unset/`auto`/`normal`, so HarfBuzz shapes with its default
  features (`kern`, `liga`, `rlig`, `ccmp`, … all on). `AddFontKerningFeatures` adds `kern` only for
  an explicit `font-kerning` other than `auto` (`kern=0` only for `none`). The SVG 1.1 `kerning`
  property is not an input (see `text.SpacingProperties#1`), so `kerning: auto` always shapes
  with kerning enabled.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelTextShapingFeatures

/-- A CSS keyword value as seen by the shaper (`unset` = null or whitespace). -/
inductive Kw | unset | auto | normal | none | other
  deriving DecidableEq, Repr

structure Feature where
  tag : String
  value : Nat
  deriving DecidableEq, Repr

def isDefaultKerning : Kw → Bool
  | .unset | .auto => true
  | _ => false

def isDefaultNormal : Kw → Bool
  | .unset | .normal => true
  | _ => false

/-- `AddFontKerningFeatures`. -/
def kerningFeatures : Kw → List Feature
  | .unset | .auto => []
  | .none => [⟨"kern", 0⟩]
  | _ => [⟨"kern", 1⟩]

/-- `CreateHarfBuzzFeatures`; ligature and settings features are abstract (`lig`, `settings`). -/
def features (settings kerning ligatures : Kw) (lig : Kw → List Feature)
    (set : Kw → List Feature) : List Feature :=
  if isDefaultKerning kerning && isDefaultNormal ligatures && isDefaultNormal settings then []
  else kerningFeatures kerning ++ lig ligatures ++ set settings

/-- With the default properties no HarfBuzz feature is overridden: required ligatures, standard
    ligatures and kerning stay as the font's defaults enable them. -/
theorem default_shaping_keeps_font_features (lig set : Kw → List Feature) :
    features .unset .unset .unset lig set = [] ∧ features .normal .auto .normal lig set = [] :=
  ⟨rfl, rfl⟩

/-- Kerning is only switched off by an explicit `font-kerning: none`. -/
theorem kerning_disabled_only_by_none (k : Kw) :
    ⟨"kern", 0⟩ ∈ kerningFeatures k ↔ k = .none := by
  cases k <;> simp [kerningFeatures]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.TextShaping"
  let file := "src/Svg.Skia/SkiaModel.TextShaping.cs"
  [ ⟨``default_shaping_keeps_font_features, .impl, s, file, "L406-L425",
      ["text.CharactersAndGlyphs#1", "text.SpacingProperties#2", "property.kerning"],
      "Default text shapes with the font's default HarfBuzz features (ligatures, kerning)."⟩,
    ⟨``kerning_disabled_only_by_none, .impl, s, file, "L445-L459", ["text.SpacingProperties#2"],
      "Kerning is only disabled by an explicit font-kerning: none."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelTextShapingFeatures
