import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Animation/SvgElement.AnimationRuntime.cs — `attributeType` is not consulted (Chrome-aligned)

  SVG 1.1 19.2.7 (animate.TargetAttributes#4) asks a user agent to look `attributeName` up first
  among CSS properties, and lets `attributeType="XML"` target the attribute instead of the
  property. Chrome ignores `attributeType`, checked over HTTP: `set fill` with `attributeType`
  XML, CSS or auto overrides `style="fill:red"` in every case. `TrySetAnimationValue` takes the
  attribute name and value only, so the animated value wins over the style the same way whatever
  `attributeType` says (SpecBatch7Tests).
-/

namespace SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationAttributeTypeIgnored

inductive AttributeType | xml | css | auto
  deriving DecidableEq

/-- The animated fill: the animated value, when present, replaces the cascaded (style) value. -/
def animatedFill (_attributeType : AttributeType) (style : String) (animated : Option String) : String :=
  animated.getD style

/-- The result does not depend on `attributeType` (Chrome). -/
theorem attribute_type_irrelevant (a b : AttributeType) (style : String) (v : Option String) :
    animatedFill a style v = animatedFill b style v := rfl

/-- An active animation overrides the style declaration for every `attributeType`. -/
theorem animation_overrides_style (a : AttributeType) (style v : String) : animatedFill a style (some v) = v := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Animation"
  let f := "src/Svg.Custom/Animation/SvgElement.AnimationRuntime.cs"
  let r := ["animate.TargetAttributes#4"]
  [ ⟨``attribute_type_irrelevant, .impl, s, f, "L45-L86", r,
      "attributeType is not consulted, as in Chrome (Chrome-aligned deviation, #644)."⟩,
    ⟨``animation_overrides_style, .impl, s, f, "L45-L86", r,
      "An active animation overrides a style declaration for any attributeType (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationAttributeTypeIgnored
