import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — quantified laws

  Character-level breaking for inline-size line breaking.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDepth

/-- `InlineSizeLineBreakOptions.AllowsCharacterBreaks`. -/
def allowsCharacterBreaks (overflowWrapAnywhere wordBreakAll lineBreakAnywhere : Bool) : Bool :=
  overflowWrapAnywhere || wordBreakAll || lineBreakAnywhere

/-- Any one of `overflow-wrap: anywhere`, `word-break: break-all` or `line-break: anywhere`
    enables breaking between characters, and nothing else does. -/
theorem allows_character_breaks_iff (o w l : Bool) :
    allowsCharacterBreaks o w l = true ↔ o = true ∨ w = true ∨ l = true := by
  cases o <;> cases w <;> cases l <;> simp [allowsCharacterBreaks]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.cs"
  [ ⟨``allows_character_breaks_iff, .impl, s, f, "L100-L100", [], "Character breaks are allowed by overflow-wrap anywhere, word-break break-all or line-break anywhere."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDepth
