import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs — quantified laws

  `getCharNumAtPosition` over measured clusters.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomDepth

/-- `SvgTextContentMetrics.GetCharNumAtPosition`: the first cluster containing the point. -/
def charNumAtPosition {C : Type} (hit : C → Option Int) : List C → Int
  | [] => -1
  | c :: cs => match hit c with
    | some i => i
    | none => charNumAtPosition hit cs

/-- The answer is the character index of the first cluster hit by the point, or `-1` when no
    cluster contains it; later clusters never override an earlier hit. -/
theorem char_num_first_hit {C : Type} (hit : C → Option Int) (cs : List C) :
    charNumAtPosition hit cs = (cs.findSome? hit).getD (-1) ∧
    (∀ c i, hit c = some i → ∀ rest, charNumAtPosition hit (c :: rest) = i) := by
  constructor
  · induction cs with
    | nil => rfl
    | cons c cs ih =>
      simp only [charNumAtPosition, List.findSome?_cons]
      cases hit c <;> simp [ih]
  · intro c i h rest; simp [charNumAtPosition, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.TextDom"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs"
  [ ⟨``char_num_first_hit, .impl, s, f, "L138-L151", [], "getCharNumAtPosition returns the first hit cluster's character index or -1."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomDepth
