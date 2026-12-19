import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part43.cs — quantified laws

  Collecting flattened text codepoints.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart43Depth

/-- `TryCollectFlattenedTextCodepoints`: collect, inject collapsed sibling spaces, optionally
    apply root positions; succeed only with codepoints. -/
def collectFlattened {C : Type} (collect : Option (List C)) (inject positions : List C → List C)
    (applyRootPositions : Bool) : Option (List C) :=
  match collect with
  | none => none
  | some l =>
    let r := if applyRootPositions then positions (inject l) else inject l
    if r.isEmpty then none else some r

theorem collect_flattened_cases {C : Type} (collect : Option (List C)) (inject positions : List C → List C)
    (apply : Bool) :
    (collect = none → collectFlattened collect inject positions apply = none) ∧
    (∀ r, collectFlattened collect inject positions apply = some r → r ≠ [] ∧
      ∃ l, collect = some l ∧ r = (if apply then positions (inject l) else inject l)) := by
  refine ⟨fun h => by simp [collectFlattened, h], fun r h => ?_⟩
  cases collect with
  | none => simp [collectFlattened] at h
  | some l =>
    simp only [collectFlattened] at h
    generalize hr : (if apply then positions (inject l) else inject l) = r' at h
    split at h
    · simp at h
    · rename_i hne
      simp only [Option.some.injEq] at h
      subst h
      exact ⟨by simpa using hne, l, rfl, hr.symm⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part43"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part43.cs"
  [ ⟨``collect_flattened_cases, .impl, s, f, "L143-L168", [], "Flattened collection fails on collection errors and empty results, else injects and positions."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart43Depth
