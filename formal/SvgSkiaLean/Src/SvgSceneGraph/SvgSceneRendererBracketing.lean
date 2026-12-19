import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Backend.Commands
import SvgSkiaLean.Backend.CanvasState

/-!
  # src/Svg.SceneGraph/SvgSceneRenderer.cs — Save/SaveLayer/Restore bracketing per node.

  `RenderNodeToCanvasCore` emits `Save`, plain clip/matrix commands, then conditional
  `SaveLayer`s for isolation, blend, mask, opacity and filter (global filter layers add a
  `Save` + `SaveLayer`), the content, the mask `DstIn` layer, and finally `RestoreNode`, which
  pops in reverse with its own conditions. The model emits the stream from the two sets of
  conditions separately, so balance is a theorem about the conditions agreeing, not an
  assumption baked into the model.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererBracketing

open SvgSkiaLean.Backend.Commands
open SvgSkiaLean.Backend.CanvasState

/-- Node effect flags as `RenderNodeToCanvasCore` sees them. -/
structure Flags where
  isolation : Bool
  blend : Bool
  /-- `node.MaskPaint is {}` -/
  maskPaint : Bool
  /-- `node.MaskNode is not null && enableMask` -/
  maskNode : Bool
  opacity : Bool
  filter : Bool
  globalFilter : Bool
  /-- `node.MaskDstIn is {}` -/
  maskDstIn : Bool

def opt {α : Type} (b : Bool) (c : Cmd α) : List (Cmd α) := if b then [c] else []

/-- Opening sequence (save side). -/
def opening {α : Type} (f : Flags) : List (Cmd α) :=
  opt f.isolation (.saveLayer 1) ++ opt f.blend (.saveLayer 1) ++
  opt (f.maskPaint && f.maskNode) (.saveLayer 1) ++ opt f.opacity (.saveLayer 1) ++
  (if f.filter then (if f.globalFilter then [.save, .saveLayer 1] else [.saveLayer 1]) else [])

/-- `RestoreNode` (restore side), with the conditions exactly as written in the source. -/
def restoreNode {α : Type} (f : Flags) : List (Cmd α) :=
  (if f.filter then (if f.globalFilter then [.restore, .restore] else [.restore]) else []) ++
  opt f.opacity .restore ++ opt f.maskNode .restore ++ opt f.blend .restore ++
  opt f.isolation .restore ++ [.restore]

/-- The mask `DstIn` pass: `SaveLayer`, mask subtree, `Restore`. -/
def maskPass {α : Type} (f : Flags) (maskContent : List (Cmd α)) : List (Cmd α) :=
  if f.maskNode && f.maskDstIn then .saveLayer 1 :: maskContent ++ [.restore] else []

/-- The full per-node stream. `pre` are the overflow/transform/clip commands. -/
def nodeStream {α : Type} (f : Flags) (pre content maskContent : List (Cmd α)) : List (Cmd α) :=
  .save :: pre ++ opening f ++ content ++ maskPass f maskContent ++ restoreNode f

theorem net_depth_opt_layer {α : Type} (b : Bool) :
    netDepth (opt b (Cmd.saveLayer (α := α) 1)) = if b then 1 else 0 := by
  cases b <;> simp [opt, netDepth]

theorem net_depth_opt_restore {α : Type} (b : Bool) :
    netDepth (opt b (Cmd.restore (α := α))) = if b then -1 else 0 := by
  cases b <;> simp [opt, netDepth]

theorem net_depth_plain {α : Type} (pre : List (Cmd α)) (h : ∀ c ∈ pre, c.isBracket = false) :
    netDepth pre = 0 := by
  induction pre with
  | nil => rfl
  | cons c cs ih =>
      have hc := h c (by simp)
      have ih' := ih (fun x hx => h x (by simp [hx]))
      cases c <;> simp_all [Cmd.isBracket, netDepth]

theorem net_depth_mask_pass {α : Type} (f : Flags) (m : List (Cmd α)) (hm : netDepth m = 0) :
    netDepth (maskPass f m) = 0 := by
  unfold maskPass; split
  · simp [netDepth, net_depth_append, hm]
  · rfl

/-- Net stack depth of a node stream: zero exactly when the mask save/restore conditions agree. -/
theorem node_net_depth {α : Type} (f : Flags) (pre content maskContent : List (Cmd α))
    (hpre : ∀ c ∈ pre, c.isBracket = false) (hc : netDepth content = 0) (hm : netDepth maskContent = 0) :
    netDepth (nodeStream f pre content maskContent) =
      (if f.maskPaint && f.maskNode then 1 else 0) - (if f.maskNode then 1 else 0) := by
  simp only [nodeStream, opening, restoreNode, netDepth, List.cons_append, net_depth_append,
    net_depth_plain pre hpre, hc, net_depth_mask_pass f maskContent hm, net_depth_opt_layer,
    net_depth_opt_restore]
  cases f.filter <;> cases f.globalFilter <;> cases f.isolation <;> cases f.blend <;>
    cases f.maskPaint <;> cases f.maskNode <;> cases f.opacity <;> simp [netDepth] <;> omega

/-- Balance: whenever the scene invariant `MaskNode ≠ null → MaskPaint ≠ null` holds, every
    node leaves the canvas save stack exactly as it found it. -/
theorem node_stream_depth_neutral {α : Type} (f : Flags) (pre content maskContent : List (Cmd α))
    (hpre : ∀ c ∈ pre, c.isBracket = false) (hc : netDepth content = 0) (hm : netDepth maskContent = 0)
    (hinv : f.maskNode = true → f.maskPaint = true) :
    netDepth (nodeStream f pre content maskContent) = 0 := by
  rw [node_net_depth f pre content maskContent hpre hc hm]
  cases h1 : f.maskNode <;> cases h2 : f.maskPaint <;> simp_all

/-- Witness: if a node carried a mask node without a mask paint, `RestoreNode` would pop one
    frame too many (the save side requires `MaskPaint`, the restore side does not). -/
theorem mask_condition_mismatch_unbalances {α : Type} (pre content maskContent : List (Cmd α))
    (hpre : ∀ c ∈ pre, c.isBracket = false) (hc : netDepth content = 0) (hm : netDepth maskContent = 0) :
    netDepth (nodeStream ⟨false, false, false, true, false, false, false, false⟩ pre content maskContent) = -1 := by
  rw [node_net_depth _ pre content maskContent hpre hc hm]; rfl

/-! ## Fixed bracketing (#620): one mask predicate (`OpensMaskLayer`) on both sides -/

def restoreNodeFixed {α : Type} (f : Flags) : List (Cmd α) :=
  (if f.filter then (if f.globalFilter then [.restore, .restore] else [.restore]) else []) ++
  opt f.opacity .restore ++ opt (f.maskPaint && f.maskNode) .restore ++ opt f.blend .restore ++
  opt f.isolation .restore ++ [.restore]

def maskPassFixed {α : Type} (f : Flags) (maskContent : List (Cmd α)) : List (Cmd α) :=
  if (f.maskPaint && f.maskNode) && f.maskDstIn then .saveLayer 1 :: maskContent ++ [.restore] else []

def nodeStreamFixed {α : Type} (f : Flags) (pre content maskContent : List (Cmd α)) : List (Cmd α) :=
  .save :: pre ++ opening f ++ content ++ maskPassFixed f maskContent ++ restoreNodeFixed f

/-- Fixed (#620): every node is balanced for every flag combination, without relying on the scene
    invariant `MaskNode → MaskPaint`. -/
theorem node_stream_fixed_neutral {α : Type} (f : Flags) (pre content maskContent : List (Cmd α))
    (hpre : ∀ c ∈ pre, c.isBracket = false) (hc : netDepth content = 0) (hm : netDepth maskContent = 0) :
    netDepth (nodeStreamFixed f pre content maskContent) = 0 := by
  have hmp : netDepth (maskPassFixed f maskContent) = 0 := by
    unfold maskPassFixed; split
    · simp [netDepth, net_depth_append, hm]
    · rfl
  simp only [nodeStreamFixed, opening, restoreNodeFixed, netDepth, List.cons_append, net_depth_append,
    net_depth_plain pre hpre, hc, hmp, net_depth_opt_layer, net_depth_opt_restore]
  cases f.filter <;> cases f.globalFilter <;> cases f.isolation <;> cases f.blend <;>
    cases f.maskPaint <;> cases f.maskNode <;> cases f.opacity <;> simp [netDepth]

/-- The former mismatch witness is balanced under the fixed predicate. -/
theorem mask_node_without_paint_balanced {α : Type} (pre content maskContent : List (Cmd α))
    (hpre : ∀ c ∈ pre, c.isBracket = false) (hc : netDepth content = 0) (hm : netDepth maskContent = 0) :
    netDepth (nodeStreamFixed ⟨false, false, false, true, false, false, false, false⟩ pre content maskContent) = 0 :=
  node_stream_fixed_neutral _ pre content maskContent hpre hc hm

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRenderer"
  [
    ⟨``net_depth_plain, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L222-L247", ["render.RenderingOrder"],
      "Overflow, transform and clip commands do not change the save depth."⟩,
    ⟨``net_depth_mask_pass, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L289-L294", ["masking.Masking"],
      "The mask DstIn pass is balanced."⟩,
    ⟨``node_net_depth, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L151-L298", ["render.RenderingOrder"],
      "Per-node save depth equals the mask save/restore condition difference."⟩,
    ⟨``node_stream_depth_neutral, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L151-L298", ["render.RenderingOrder", "render.Grouping"],
      "Every rendered node restores the canvas save stack it started with."⟩,
    ⟨``mask_condition_mismatch_unbalances, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.Part02.cs", "L292-L295", ["masking.Masking"],
      "Witness: before #620 a mask node without paint would over-restore."⟩,
    ⟨``node_stream_fixed_neutral, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.Part02.cs", "L257-L260", ["render.RenderingOrder", "render.Grouping"],
      "Fixed (#620): one mask predicate on both sides balances every node for every flag combination."⟩,
    ⟨``mask_node_without_paint_balanced, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.Part02.cs", "L262-L308", ["masking.Masking"],
      "RestoreNode no longer over-restores for a mask node without paint."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererBracketing
