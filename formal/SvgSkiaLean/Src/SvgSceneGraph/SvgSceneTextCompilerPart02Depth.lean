import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part02.cs — quantified laws

  Absolute position state: missing position lists are empty.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart02Depth

structure PositionState where
  xs : List Int
  ys : List Int

/-- `AbsolutePositionState(xs, ys)`: `null` lists become empty. -/
def mkState (xs ys : Option (List Int)) : PositionState := ⟨xs.getD [], ys.getD []⟩

/-- `HasAnyPositions`. -/
def hasAnyPositions (s : PositionState) : Bool := !s.xs.isEmpty || !s.ys.isEmpty

theorem mk_state_null_empty (xs ys : Option (List Int)) :
    (xs = none → (mkState xs ys).xs = []) ∧ (ys = none → (mkState xs ys).ys = []) ∧
    (∀ l, xs = some l → (mkState xs ys).xs = l) ∧ (∀ l, ys = some l → (mkState xs ys).ys = l) := by
  exact ⟨fun h => by simp [mkState, h], fun h => by simp [mkState, h], fun l h => by simp [mkState, h],
    fun l h => by simp [mkState, h]⟩

theorem has_any_positions_iff (s : PositionState) :
    hasAnyPositions s = false ↔ s.xs = [] ∧ s.ys = [] := by
  cases s with
  | mk xs ys => cases xs <;> cases ys <;> simp [hasAnyPositions]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part02"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part02.cs"
  [ ⟨``mk_state_null_empty, .impl, s, f, "L220-L224", [], "Missing absolute position lists become empty; present ones are kept."⟩,
    ⟨``has_any_positions_iff, .impl, s, f, "L226-L226", [], "A position state has positions unless both lists are empty."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart02Depth
