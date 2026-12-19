import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part05.cs — quantified laws

  Positioned text blobs are created once and then reused.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart05Depth

/-- `DrawSimplePositionedTextBlob`: `(blob drawn and kept, whether a blob was created)`. -/
def drawPositionedBlob {B : Type} (create : Unit → B) (blob : Option B) : B × Bool :=
  match blob with
  | some b => (b, false)
  | none => (create (), true)

/-- A cached blob is reused unchanged; a blob is created only when none is cached, and drawing
    again with the kept blob never creates another one. -/
theorem draw_positioned_blob_reuse {B : Type} (create : Unit → B) (blob : Option B) :
    (∀ b, blob = some b → drawPositionedBlob create blob = (b, false)) ∧
    ((drawPositionedBlob create blob).2 = true ↔ blob = none) ∧
    (drawPositionedBlob create (some (drawPositionedBlob create blob).1)).2 = false := by
  cases blob <;> simp [drawPositionedBlob]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part05"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part05.cs"
  [ ⟨``draw_positioned_blob_reuse, .impl, s, f, "L431-L452", [], "Positioned text blobs are created at most once and reused afterwards."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart05Depth
