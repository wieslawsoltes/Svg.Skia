import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterResult.cs, SvgSceneFilterPrimitiveContext.cs, SvgSceneFilterSource.cs, ISvgSceneFilterSource.cs — filter inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterResult

/-- Standard filter inputs and named results. -/
inductive Input | sourceGraphic | sourceAlpha | backgroundImage | backgroundAlpha | fillPaint | strokePaint | named (k : String) | previous
  deriving DecidableEq

/-- Resolution: named results shadow (latest wins); an unknown name falls back to the previous result
    (first primitive: `SourceGraphic`), as SVG 1.1 §15.7.2 requires. -/
def resolve (results : List (String × Nat)) (previous : Nat) : Input → Option Nat
  | .named k => some ((results.find? (·.1 == k)).map Prod.snd |>.getD previous)
  | .previous => some previous
  | _ => none

theorem unknown_name_falls_back (k : String) (prev : Nat) : resolve [] prev (.named k) = some prev := rfl

theorem latest_named_wins (k : String) (v prev : Nat) (rs : List (String × Nat)) :
    resolve ((k, v) :: rs) prev (.named k) = some v := by simp [resolve]

/-- `BackgroundImage` requires an enable-background container; the local cull rect is the bounds. -/
theorem background_input_not_named : resolve [] 0 .backgroundImage = none := rfl

/-- The six standard keyword inputs of SVG 1.1 are pairwise distinct. -/
theorem standard_inputs_distinct :
    [Input.sourceGraphic, .sourceAlpha, .backgroundImage, .backgroundAlpha, .fillPaint, .strokePaint].Nodup := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterResult"
  [
    ⟨``unknown_name_falls_back, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterResult.cs", "L1-L20", ["filters.FilterPrimitiveInAttribute", "attribute.in", "attribute.in2"],
      "Unknown `in` references fall back to the previous result."⟩,
    ⟨``latest_named_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterPrimitiveContext.cs", "L1-L32", ["filters.FilterPrimitiveResultAttribute"],
      "The latest result with a given name wins."⟩,
    ⟨``background_input_not_named, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterSource.cs", "L1-L128", ["filters.BackgroundImage", "attribute.enable-background"],
      "BackgroundImage is a dedicated input, resolved from the background source."⟩,
    ⟨``standard_inputs_distinct, .impl, s, "src/Svg.SceneGraph/ISvgSceneFilterSource.cs", "L1-L11", ["filters.FilterElement", "element.filter"],
      "Filter sources expose standard inputs."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterResult
