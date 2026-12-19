import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs — quantified laws

  The CSS calc parser's function-name lookahead.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart05Depth

/-- `CssCalcParser.StartsWithFunction(name)` at index `i` of `v`. -/
def startsWithFunction (v : List Char) (i : Nat) (name : List Char) : Bool :=
  decide (i + name.length + 1 ≤ v.length) &&
    ((v.drop i).take name.length).map Char.toLower == name.map Char.toLower &&
    (v.drop (i + name.length)).head? == some '('

/-- A match means the text at the index is the function name (ignoring case) immediately
    followed by `(`; there must be room for the parenthesis. -/
theorem starts_with_function_shape (v : List Char) (i : Nat) (name : List Char)
    (h : startsWithFunction v i name = true) :
    ∃ pfx rest, v.drop i = pfx ++ '(' :: rest ∧ pfx.length = name.length ∧
      pfx.map Char.toLower = name.map Char.toLower := by
  simp only [startsWithFunction, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at h
  obtain ⟨⟨hlen, hname⟩, hpar⟩ := h
  obtain ⟨rest, hrest⟩ : ∃ rest, v.drop (i + name.length) = '(' :: rest := by
    cases hd : v.drop (i + name.length) with
    | nil => simp [hd] at hpar
    | cons c cs => simp [hd] at hpar; exact ⟨cs, by rw [hpar]⟩
  refine ⟨(v.drop i).take name.length, rest, ?_, ?_, hname⟩
  · rw [← hrest, ← List.drop_drop, List.take_append_drop]
  · simp only [List.length_take, List.length_drop]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext.Part05"
  let f := "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs"
  [ ⟨``starts_with_function_shape, .impl, s, f, "L358-L363", [], "A calc function lookahead matches only the name (any case) directly followed by '('."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart05Depth
