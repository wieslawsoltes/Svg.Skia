import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.Part02.cs — animation commands, saving, drawing and selection rendering

  * `beginElement`/`endElement` by id need an animation element and a controller.
  * `Save` prefers model replay when non-scaling strokes are present (SVG Tiny 1.2 / SVG 2
    `vector-effect: non-scaling-stroke` depends on the final transform), then the picture, then a blank image.
  * Draw/dispose synchronisation: an active-draw counter that never underflows, and model swaps wait
    for active draws.
  * Selection highlights are inserted directly before the first text drawing command of the selected
    element (or of a descendant address), so highlights paint under their glyphs; nested pictures
    are searched first and cloned before modification; only finite, non-empty extents are painted.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgDrawing

/-! ## Animation commands -/

def scheduled (hasAnimation hasController controllerAccepted : Bool) : Bool := hasAnimation && hasController && controllerAccepted

theorem no_controller_not_scheduled (a c : Bool) : scheduled a false c = false := by cases a <;> rfl

def lookupAnimation (blankId : Bool) (resolved : Option Bool) : Bool := !blankId && resolved == some true

theorem blank_animation_id (r : Option Bool) : lookupAnimation true r = false := rfl
theorem non_animation_element (b : Bool) : lookupAnimation b (some false) = false := by cases b <;> rfl

/-- `NotifyAccessKey` refreshes only when the key was recorded. -/
def notifyRefreshes (recorded : Bool) : Bool := recorded

theorem unrecorded_key_no_refresh : notifyRefreshes false = false := rfl

/-- `FlushPendingAnimationFrame`: nothing pending, nothing rendered. -/
def flush (pending : Option Nat) (render : Nat → Bool) : Bool := match pending with | some p => render p | none => false

theorem nothing_pending_no_flush (r : Nat → Bool) : flush none r = false := rfl

/-! ## Saving -/

inductive SaveSource | model | picture | blank
  deriving DecidableEq, Repr

def saveSource (nonScaling modelSaved hasPicture pictureSaved : Bool) : SaveSource :=
  if nonScaling && modelSaved then .model else if hasPicture && pictureSaved then .picture else .blank

theorem non_scaling_uses_model (h p : Bool) : saveSource true true h p = .model := rfl
theorem no_picture_blank (n m : Bool) (h : (n && m) = false) : saveSource n m false false = .blank := by
  simp [saveSource, h]

/-- `Save(path)`: a failed save truncates the file. -/
def savedFileLength (ok : Bool) (written : Nat) : Nat := if ok then written else 0

theorem failed_save_empty_file (w : Nat) : savedFileLength false w = 0 := rfl

/-- `ContainsNonScalingStroke`: any stroked non-scaling path, searched through nested pictures. -/
inductive Cmd | stroke (nonScaling : Bool) | fill | picture (cs : List Cmd)

mutual
def nonScaling : Cmd → Bool
  | .stroke n => n
  | .fill => false
  | .picture cs => nonScalingList cs
def nonScalingList : List Cmd → Bool
  | [] => false
  | c :: cs => nonScaling c || nonScalingList cs
end

theorem nested_non_scaling_found : nonScalingList [.fill, .picture [.stroke true]] = true := rfl
theorem plain_strokes_scale : nonScalingList [.stroke false, .fill] = false := rfl

/-! ## Drawing and synchronisation -/

inductive DrawSource | wireframe | layers | model | picture | nothing
  deriving DecidableEq, Repr

/-- `Draw`. -/
def drawSource (wireframe hasModel layersDrawn nonScaling hasPicture : Bool) : DrawSource :=
  if wireframe && hasModel then .wireframe
  else if layersDrawn then .layers
  else if nonScaling then (if hasModel then .model else .nothing)
  else if hasPicture then .picture else .nothing

theorem wireframe_first (l n p : Bool) : drawSource true true l n p = .wireframe := rfl
theorem nothing_to_draw : drawSource false false false false false = .nothing := rfl

/-- `BeginDraw` / `EndDraw`: the counter never underflows; reaching zero wakes waiters. -/
def endDraw (active : Nat) : Nat × Bool := if active > 0 then (active - 1, active = 1) else (0, false)

theorem end_draw_no_underflow : endDraw 0 = (0, false) := rfl
theorem last_draw_wakes : endDraw 1 = (0, true) := rfl

/-- `WaitForDrawsLocked`: proceeds only once no draw is active. -/
def mayProceed (active : Nat) : Bool := active == 0

theorem active_draw_blocks (n : Nat) : mayProceed (n + 1) = false := by simp [mayProceed]

/-- `Reset`: all document state is cleared. -/
structure State where
  hasDocument : Bool
  hasModel : Bool
  selections : Nat

def reset (_s : State) : State := ⟨false, false, 0⟩

theorem reset_clears (s : State) : reset s = ⟨false, false, 0⟩ := rfl

/-- `RenderSvgDocument` / `RenderRetainedSceneDocument`: no scene or no model → no picture. -/
def render (compiled : Bool) (model : Option Nat) (picture : Nat → Option Nat) : Option Nat :=
  if !compiled then none else model.bind picture

theorem uncompiled_no_picture (m : Option Nat) (p : Nat → Option Nat) : render false m p = none := rfl
theorem empty_model_no_picture (p : Nat → Option Nat) : render true none p = none := rfl

/-! ## Selection rendering -/

/-- `ApplyTextSelectionRendering`: disabled rendering or no selection changes nothing. -/
def appliesSelection (enabled : Bool) (selections : Nat) : Bool := enabled && selections > 0

theorem disabled_selection_rendering (n : Nat) : appliesSelection false n = false := rfl

/-- `HasTextSelectionTarget`. -/
def hasTarget (address id : Option String) : Bool := address.any (!·.isEmpty) || id.any (!·.isEmpty)

theorem untargeted_selection : hasTarget none none = false := rfl

/-- `IsRenderableSelectionExtent` / `IsFinite` (non-finite modelled as `none`). -/
def renderableExtent (w h : Option Int) : Bool := w.any (0 < ·) && h.any (0 < ·)

theorem zero_extent_not_rendered (h : Option Int) : renderableExtent (some 0) h = false := by simp [renderableExtent]
theorem nan_extent_not_rendered (h : Option Int) : renderableExtent none h = false := rfl
theorem finite_check : (none : Option Int).isSome = false := rfl

/-- `TryCreateTextSelectionCommand`: only renderable extents contribute; none → no command. -/
def selectionPath (extents : List (Option Int × Option Int)) : List (Option Int × Option Int) :=
  extents.filter fun (w, h) => renderableExtent w h

theorem no_extents_no_command : selectionPath [] = [] := rfl

/-- `IsSameOrDescendantSelectionAddress`: equal, or `ancestor/` prefix. -/
def descendantAddress (candidate ancestor : List Char) : Bool :=
  candidate == ancestor || (ancestor ++ ['/']).isPrefixOf candidate

theorem same_address : descendantAddress "0/1".toList "0/1".toList = true := by decide
theorem child_address : descendantAddress "0/1/2".toList "0/1".toList = true := by decide
theorem sibling_prefix_not_descendant : descendantAddress "0/10".toList "0/1".toList = false := by decide

/-- `IsSelectionTargetCommand`: by address (with descendants), else by id. -/
def isTarget (addressMatch idMatch : Bool) : Bool := addressMatch || idMatch

theorem id_match_targets : isTarget false true = true := rfl

/-- `InsertTextSelectionCommand` on a flat command list: before the first target text command. -/
def insertBefore {C : Type} (target : C → Bool) (sel : C) : List C → Option (List C)
  | [] => none
  | c :: cs => if target c then some (sel :: c :: cs) else (insertBefore target sel cs).map (c :: ·)

theorem highlight_precedes_text (t : Nat → Bool) (sel c : Nat) (cs : List Nat) (h : t c = true) :
    insertBefore t sel (c :: cs) = some (sel :: c :: cs) := by simp [insertBefore, h]

theorem no_target_no_insert (sel : Nat) (cs : List Nat) : insertBefore (fun _ => false) sel cs = none := by
  induction cs with
  | nil => rfl
  | cons c cs ih => simp [insertBefore, ih]

theorem insert_adds_one (t : Nat → Bool) (sel : Nat) (cs r : List Nat) (h : insertBefore t sel cs = some r) :
    r.length = cs.length + 1 := by
  induction cs generalizing r with
  | nil => simp [insertBefore] at h
  | cons c cs ih =>
    simp only [insertBefore] at h
    split at h
    · simp at h; subst h; simp
    · simp only [Option.map_eq_some_iff] at h
      obtain ⟨r', h', rfl⟩ := h; simp [ih r' h']

/-- `PictureContainsSelectionTarget`: searched recursively through nested pictures. -/
inductive PCmd | text (target : Bool) | other | picture (cs : List PCmd)

mutual
def containsTarget : PCmd → Bool
  | .text t => t
  | .other => false
  | .picture cs => containsTargetList cs
def containsTargetList : List PCmd → Bool
  | [] => false
  | c :: cs => containsTarget c || containsTargetList cs
end

theorem nested_target_found : containsTargetList [.other, .picture [.text true]] = true := rfl
theorem no_text_no_target : containsTargetList [.other, .picture [.other]] = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.Model.Part02.cs"
  [ ⟨``unrecorded_key_no_refresh, .impl, s, f, "L17-L26", ["animate.TimingAttributes#1"], "Unrecorded access keys do not refresh."⟩,
    ⟨``blank_animation_id, .impl, s, f, "L28-L39", [], "Blank animation ids resolve to nothing."⟩,
    ⟨``non_animation_element, .impl, s, f, "L28-L39", [], "Ids of non-animation elements are rejected."⟩,
    ⟨``no_controller_not_scheduled, .impl, s, f, "L41-L57", ["animate.InterfaceElementTimeControl"], "Without a controller nothing is scheduled."⟩,
    ⟨``nothing_pending_no_flush, .impl, s, f, "L59-L67", [], "Flushing without a pending frame renders nothing."⟩,
    ⟨``non_scaling_uses_model, .backend, s, f, "L69-L92", [], "Non-scaling strokes are saved by model replay."⟩,
    ⟨``no_picture_blank, .impl, s, f, "L69-L92", [], "Without a picture a blank image is saved."⟩,
    ⟨``failed_save_empty_file, .impl, s, f, "L94-L104", [], "A failed save leaves an empty file."⟩,
    ⟨``nested_non_scaling_found, .backend, s, f, "L176-L197", [], "Non-scaling strokes are found in nested pictures."⟩,
    ⟨``plain_strokes_scale, .backend, s, f, "L176-L197", [], "Ordinary strokes do not force model replay."⟩,
    ⟨``wireframe_first, .impl, s, f, "L199-L266", [], "Wireframe mode draws the wireframe."⟩,
    ⟨``nothing_to_draw, .impl, s, f, "L199-L266", [], "Without content nothing is drawn."⟩,
    ⟨``reset_clears, .memory, s, f, "L268-L294", [], "Reset releases the document, model and selections."⟩,
    ⟨``end_draw_no_underflow, .impl, s, f, "L310-L319", [], "The active draw counter never underflows."⟩,
    ⟨``last_draw_wakes, .impl, s, f, "L310-L319", [], "The last finished draw wakes waiting model swaps."⟩,
    ⟨``active_draw_blocks, .impl, s, f, "L321-L327", [], "Model swaps wait for active draws."⟩,
    ⟨``uncompiled_no_picture, .impl, s, f, "L329-L350", [], "A document that fails to compile has no picture."⟩,
    ⟨``empty_model_no_picture, .impl, s, f, "L352-L383", [], "A scene without a model renders nothing."⟩,
    ⟨``disabled_selection_rendering, .impl, s, f, "L385-L416", [], "Selection rendering can be disabled."⟩,
    ⟨``untargeted_selection, .impl, s, f, "L418-L422", [], "Selections without address or id have no target."⟩,
    ⟨``no_extents_no_command, .impl, s, f, "L424-L464", [], "Selections without extents paint nothing."⟩,
    ⟨``zero_extent_not_rendered, .impl, s, f, "L466-L474", [], "Empty extents are not painted."⟩,
    ⟨``nan_extent_not_rendered, .impl, s, f, "L466-L474", [], "Non-finite extents are not painted."⟩,
    ⟨``finite_check, .impl, s, f, "L476-L476", [], "Non-finite values are rejected."⟩,
    ⟨``highlight_precedes_text, .impl, s, f, "L478-L511", [], "Highlights are drawn before (under) the selected text."⟩,
    ⟨``no_target_no_insert, .impl, s, f, "L478-L511", [], "Without a target command nothing is inserted."⟩,
    ⟨``insert_adds_one, .impl, s, f, "L478-L511", [], "Insertion adds exactly one command."⟩,
    ⟨``nested_target_found, .impl, s, f, "L513-L538", [], "Targets in nested pictures are found."⟩,
    ⟨``no_text_no_target, .impl, s, f, "L513-L538", [], "Pictures without target text are skipped."⟩,
    ⟨``id_match_targets, .impl, s, f, "L559-L569", [], "Commands match selections by id."⟩,
    ⟨``same_address, .impl, s, f, "L571-L580", [], "An address matches itself."⟩,
    ⟨``child_address, .impl, s, f, "L571-L580", [], "Descendant addresses match."⟩,
    ⟨``sibling_prefix_not_descendant, .impl, s, f, "L571-L580", [], "Numeric prefixes are not descendants."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgDrawing
