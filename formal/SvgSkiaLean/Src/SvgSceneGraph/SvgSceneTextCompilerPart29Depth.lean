import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part29.cs — quantified laws

  The ad-hoc scene document used for text compiled outside a document.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart29Depth

structure AdHocRoot (R : Type) where
  typeName : String
  renderable : Bool
  visible : Bool
  identityTransform : Bool
  geometryBounds : R
  transformedBounds : R

/-- `CreateAdHocSceneDocument`: the root fragment node. -/
def adHocRoot {D R : Type} (typeNameOf : D → String) (doc : Option D) (viewport : R) : AdHocRoot R :=
  { typeName := match doc with | some d => typeNameOf d | none => "SvgDocument",
    renderable := false, visible := true, identityTransform := true,
    geometryBounds := viewport, transformedBounds := viewport }

/-- The root is an invisible-to-rendering, identity-transformed fragment covering the viewport;
    without a source document it is named `SvgDocument`, otherwise after the document. -/
theorem ad_hoc_root_shape {D R : Type} (typeNameOf : D → String) (doc : Option D) (viewport : R) :
    (adHocRoot typeNameOf doc viewport).geometryBounds = viewport ∧
    (adHocRoot typeNameOf doc viewport).transformedBounds = viewport ∧
    (adHocRoot typeNameOf doc viewport).renderable = false ∧
    (doc = none → (adHocRoot typeNameOf doc viewport).typeName = "SvgDocument") ∧
    (∀ d, doc = some d → (adHocRoot typeNameOf doc viewport).typeName = typeNameOf d) := by
  refine ⟨rfl, rfl, rfl, ?_, ?_⟩
  · rintro rfl; rfl
  · rintro d rfl; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part29"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part29.cs"
  [ ⟨``ad_hoc_root_shape, .impl, s, f, "L413-L436", [], "Ad-hoc scene roots cover the viewport and are named after the source document or SvgDocument."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart29Depth
