import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneDocument.Part02.cs — quantified laws

  Which retained nodes need paint payloads.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentPart02Depth

/-- The node facts consulted by the payload predicates. -/
structure NodeFacts where
  isText : Bool
  hasLocalVisuals : Bool
  hasHitTestPath : Bool
  supportsFillHitTest : Bool
  supportsStrokeHitTest : Bool

/-- `HasOwnPaintPayload`. -/
def hasOwnPaintPayload (n : NodeFacts) : Bool :=
  n.hasLocalVisuals || n.hasHitTestPath || n.supportsFillHitTest || n.supportsStrokeHitTest

/-- A node needs no paint payload exactly when it draws nothing and supports no hit testing;
    any single source of paint or hit geometry is enough. -/
theorem has_own_paint_payload_iff (n : NodeFacts) :
    hasOwnPaintPayload n = false ↔
      n.hasLocalVisuals = false ∧ n.hasHitTestPath = false ∧
      n.supportsFillHitTest = false ∧ n.supportsStrokeHitTest = false := by
  simp [hasOwnPaintPayload, and_assoc]

/-- `RequiresResolvedFillPayload`. -/
def requiresResolvedFillPayload (n : NodeFacts) : Bool := !n.isText || n.hasHitTestPath

/-- Only text nodes without a hit-test path may skip resolving their fill payload. -/
theorem requires_resolved_fill_payload_iff (n : NodeFacts) :
    requiresResolvedFillPayload n = false ↔ n.isText = true ∧ n.hasHitTestPath = false := by
  simp [requiresResolvedFillPayload]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneDocument.Part02"
  let f := "src/Svg.SceneGraph/SvgSceneDocument.Part02.cs"
  [ ⟨``has_own_paint_payload_iff, .impl, s, f, "L270-L276", [], "A node has its own paint payload when it draws or supports any hit testing."⟩,
    ⟨``requires_resolved_fill_payload_iff, .impl, s, f, "L278-L282", [], "Only text nodes without a hit-test path skip the resolved fill payload."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentPart02Depth
