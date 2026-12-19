import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterSource.cs — quantified laws

  Constructor argument validation.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterSourceDepth

/-- `SvgSceneFilterSource(sceneDocument, node)`: both arguments are required, the document
    checked first. -/
def create {D N : Type} (doc : Option D) (node : Option N) : Except String (D × N) :=
  match doc, node with
  | none, _ => .error "sceneDocument"
  | some _, none => .error "node"
  | some d, some n => .ok (d, n)

theorem create_requires_both {D N : Type} (doc : Option D) (node : Option N) :
    (∀ d n, create doc node = .ok (d, n) ↔ doc = some d ∧ node = some n) ∧
    (doc = none → create doc node = .error "sceneDocument") ∧
    (∀ d, doc = some d → node = none → create doc node = .error "node") := by
  refine ⟨?_, ?_, ?_⟩
  · intro d n; cases doc <;> cases node <;> simp [create]
  · rintro rfl; rfl
  · rintro d rfl rfl; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterSource"
  let f := "src/Svg.SceneGraph/SvgSceneFilterSource.cs"
  [ ⟨``create_requires_both, .impl, s, f, "L15-L19", [], "A filter source requires both a scene document and a node, checking the document first."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterSourceDepth
