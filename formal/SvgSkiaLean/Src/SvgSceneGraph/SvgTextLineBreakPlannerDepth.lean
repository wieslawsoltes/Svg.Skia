import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLineBreakPlanner.cs — quantified laws

  Character-level break permission of line-break options.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineBreakPlannerDepth

/-- `SvgTextLineBreakOptions.AllowsCharacterBreaks`. -/
def allowsCharacterBreaks (overflowWrapAnywhere wordBreakAll lineBreakAnywhere : Bool) : Bool :=
  overflowWrapAnywhere || wordBreakAll || lineBreakAnywhere

/-- Each of the three CSS switches alone enables character breaks; without them none occur. -/
theorem options_allow_character_breaks (o w l : Bool) :
    (allowsCharacterBreaks o w l = true ↔ o = true ∨ w = true ∨ l = true) ∧
    allowsCharacterBreaks false false false = false := by
  refine ⟨by cases o <;> cases w <;> cases l <;> simp [allowsCharacterBreaks], rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLineBreakPlanner"
  let f := "src/Svg.SceneGraph/SvgTextLineBreakPlanner.cs"
  [ ⟨``options_allow_character_breaks, .impl, s, f, "L32-L32", [], "Line-break options allow character breaks exactly when one of the anywhere/break-all switches is on."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineBreakPlannerDepth
