import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part11.cs — quantified laws

  Custom text-shaping properties on a paint.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart11Depth

/-- `HasCustomTextShapingProperties` (`null` and `""` are both "unset"). -/
def hasCustomShaping (features kerning ligatures : Option String) : Bool :=
  !(features.getD "").isEmpty || !(kerning.getD "").isEmpty || !(ligatures.getD "").isEmpty

theorem has_custom_shaping_iff (features kerning ligatures : Option String) :
    hasCustomShaping features kerning ligatures = false ↔
      (features.getD "" = "" ∧ kerning.getD "" = "" ∧ ligatures.getD "" = "") := by
  simp [hasCustomShaping, String.isEmpty_iff, and_assoc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part11"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part11.cs"
  [ ⟨``has_custom_shaping_iff, .impl, s, f, "L79-L84", [], "Custom shaping applies unless font features, kerning and ligatures are all unset."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart11Depth
