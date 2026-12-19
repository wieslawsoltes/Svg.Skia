import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part02.cs — quantified laws

  Dispatch of direct structural nodes to their finalizers.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart02Depth

/-- Element classes seen by `FinalizeDirectStructuralNode` (`document` is an `SvgFragment` too). -/
inductive Structural | document | fragment | group | anchor | switch | foreignObject | other
  deriving DecidableEq

inductive Finalizer | fragment | group | anchor | switch | foreignObject | none
  deriving DecidableEq

def finalizer : Structural → Finalizer
  | .document | .fragment => .fragment
  | .group => .group
  | .anchor => .anchor
  | .switch => .switch
  | .foreignObject => .foreignObject
  | .other => .none

/-- Whether the chosen finalizer receives the ignore-attributes mask. -/
def passesIgnoreAttributes : Finalizer → Bool
  | .foreignObject | .none => false
  | _ => true

/-- Documents and nested fragments share the fragment finalizer, other elements are left
    untouched, and only `foreignObject` finalizes without the ignore-attributes mask. -/
theorem finalize_structural_dispatch (e : Structural) :
    (finalizer e = .fragment ↔ e = .document ∨ e = .fragment) ∧
    (finalizer e = .none ↔ e = .other) ∧
    (finalizer e ≠ .none → (passesIgnoreAttributes (finalizer e) = false ↔ e = .foreignObject)) := by
  cases e <;> simp [finalizer, passesIgnoreAttributes]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part02"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part02.cs"
  [ ⟨``finalize_structural_dispatch, .impl, s, f, "L475-L503", [], "Structural nodes reach the right finalizer; documents and fragments share one."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart02Depth
