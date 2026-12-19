import SvgSkiaLean.Backend.CanvasState

/-!
  # src/ShimSkiaSharp/SKCanvas.cs, SKPictureRecorder.cs

  The shim recording canvas: every API call appends a `CanvasCommand`; `SetMatrix` stores
  `(delta, TotalMatrix.PreConcat(delta))`, `Save*` push `TotalMatrix` and emit the current
  `_saveCount`, `Restore` pops (ignored on an empty stack but still emitted).

  We prove the recorder's annotations agree with the reference replay semantics for *every*
  call sequence (balanced or not). Fixed (#589): a restore without a save is ignored (as in Skia)
  and `EndRecording` closes every open save, so every recorded picture is balanced.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKCanvas
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Backend.Commands
open SvgSkiaLean.Backend.CanvasState

/-- Recorder API calls (subset relevant to state). -/
inductive Api (α : Type) where
  | save
  | saveLayer (o : Rat)
  | restore
  | setMatrix (delta : Mat)
  | clip (shape : Region) (op : ClipOp)
  | draw (shape : Region) (a : α)

/-- Shim recorder state: `TotalMatrix`, `_totalMatrices`, `_saveCount`, `Commands`. -/
structure Rec (α : Type) where
  total : Mat
  stack : List Mat
  saveCount : Nat
  cmds : List (Cmd α)

def Rec.init {α : Type} : Rec α := ⟨Mat.id, [], 0, []⟩

/-- One recorder call (`SKCanvas.Save/SaveLayer/Restore/SetMatrix/Clip*/Draw*`). -/
def record {α : Type} (r : Rec α) : Api α → Rec α
  | .save => ⟨r.total, r.total :: r.stack, r.saveCount + 1, r.cmds ++ [.save]⟩
  | .saveLayer o => ⟨r.total, r.total :: r.stack, r.saveCount + 1, r.cmds ++ [.saveLayer o]⟩
  | .restore =>
      match r.stack with
      | [] => r
      | m :: ms => ⟨m, ms, r.saveCount - 1, r.cmds ++ [.restore]⟩
  | .setMatrix d =>
      let t := r.total.concat d
      { r with total := t, cmds := r.cmds ++ [.setMatrix d t] }
  | .clip sh op => { r with cmds := r.cmds ++ [.clip sh op] }
  | .draw sh a => { r with cmds := r.cmds ++ [.draw sh a] }

def recordAll {α : Type} (r : Rec α) (calls : List (Api α)) : Rec α := calls.foldl record r

/-- Simulation invariant between recorder and reference replay. -/
def Inv {α : Type} (r : Rec α) (s : St α) : Prop :=
  r.total = s.cur.mat ∧ r.stack = s.stack.map Frame.mat ∧ r.saveCount = s.stack.length

theorem inv_step {α : Type} (r : Rec α) (s : St α) (c : Api α) (h : Inv r s) :
    Inv (record r c) (runList s ((record r c).cmds.drop r.cmds.length)) := by
  obtain ⟨h1, h2, h3⟩ := h
  cases c with
  | save => simp [record, runList, step, Inv, h1, h2, h3]
  | saveLayer o => simp [record, runList, step, Inv, h1, h2, h3]
  | restore =>
      cases hs : s.stack with
      | nil =>
          have : r.stack = [] := by simp [h2, hs]
          simp [record, this, runList, hs, Inv, h1, h3]
      | cons f fs =>
          have : r.stack = f.mat :: fs.map Frame.mat := by simp [h2, hs]
          simp [record, this, runList, step, hs, Inv, h3]
  | setMatrix d => simp [record, runList, step, Inv, h1, h2, h3]
  | clip sh op => cases op <;> simp [record, runList, step, applyClip, Inv, h1, h2, h3]
  | draw sh a => simp [record, runList, step, Inv, h1, h2, h3]

theorem record_cmds_prefix {α : Type} (r : Rec α) (c : Api α) :
    ∃ tail, (record r c).cmds = r.cmds ++ tail := by
  cases c with
  | restore => cases h : r.stack <;> simp [record, h]
  | _ => simp [record]

/-- **Recorder soundness**: for every call sequence, replaying the recorded commands from the
    initial state reproduces the recorder's `TotalMatrix`, matrix stack and `_saveCount`. -/
theorem recorder_matches_replay {α : Type} (calls : List (Api α)) :
    Inv (recordAll Rec.init calls) (runList ⟨Frame.init, [], []⟩ (recordAll Rec.init calls).cmds) := by
  suffices H : ∀ (r : Rec α), Inv r (runList ⟨Frame.init, [], []⟩ r.cmds) →
      Inv (recordAll r calls) (runList ⟨Frame.init, [], []⟩ (recordAll r calls).cmds) by
    exact H Rec.init (by simp [Inv, Rec.init, runList, Frame.init])
  induction calls with
  | nil => intro r h; simpa [recordAll] using h
  | cons c cs ih =>
      intro r h
      apply ih
      obtain ⟨tail, ht⟩ := record_cmds_prefix r c
      have hstep := inv_step r _ c h
      rw [ht, run_append]
      rw [ht] at hstep; simpa using hstep

/-- Every `SetMatrixCanvasCommand.TotalMatrix` equals the replayed total after its `delta`. -/
theorem set_matrix_total_is_replayed_total {α : Type} (r : Rec α) (s : St α) (d : Mat)
    (h : Inv r s) :
    (record r (.setMatrix d)).total = (step s (.setMatrix d (r.total.concat d))).cur.mat := by
  simp [record, step, h.1]

/-- Witness: the recorded commands alone (before `EndRecording` closes them) leave one save open,
    which before #589 ended up in the picture. -/
theorem end_recording_keeps_open_saves :
    (recordAll (α := Unit) Rec.init [.save, .setMatrix (Mat.scale 2 2)]).cmds =
      [.save, .setMatrix (Mat.scale 2 2) (Mat.id.concat (Mat.scale 2 2))] ∧
    netDepth (recordAll (α := Unit) Rec.init [.save, .setMatrix (Mat.scale 2 2)]).cmds = 1 := by
  simp [recordAll, record, Rec.init, netDepth]

/-- Balanced API usage produces a balanced command stream. -/
theorem balanced_api_records_balanced_save {α : Type} (r : Rec α) :
    (recordAll r [.save, .restore]).cmds = r.cmds ++ [.save, .restore] := by
  simp [recordAll, record]

/-- The command depth of a recording equals its open saves. -/
theorem record_depth {α : Type} (r : Rec α) (c : Api α) (h : netDepth r.cmds = r.stack.length) :
    netDepth (record r c).cmds = (record r c).stack.length := by
  cases c with
  | save => simp [record, net_depth_append, netDepth, h]
  | saveLayer o => simp [record, net_depth_append, netDepth, h]
  | restore =>
      cases hs : r.stack with
      | nil => simp [record, hs]; simpa [hs] using h
      | cons m ms => simp [record, hs, net_depth_append, netDepth]; rw [hs] at h; simp at h; omega
  | setMatrix d => simp [record, net_depth_append, netDepth, h]
  | clip sh op => simp [record, net_depth_append, netDepth, h]
  | draw sh a => simp [record, net_depth_append, netDepth, h]

theorem record_all_depth {α : Type} (calls : List (Api α)) (r : Rec α) (h : netDepth r.cmds = r.stack.length) :
    netDepth (recordAll r calls).cmds = (recordAll r calls).stack.length := by
  induction calls generalizing r with
  | nil => simpa [recordAll] using h
  | cons c cs ih => exact ih (record r c) (record_depth r c h)

/-- `EndRecording` (fixed #589): restore every open save. -/
def endRecording {α : Type} (r : Rec α) : Rec α := recordAll r (List.replicate r.stack.length .restore)

theorem close_all_empties {α : Type} (n : Nat) (r : Rec α) (h : r.stack.length = n) :
    (recordAll r (List.replicate n .restore)).stack = [] := by
  induction n generalizing r with
  | zero => simpa [recordAll] using List.eq_nil_of_length_eq_zero h
  | succ k ih =>
    cases hs : r.stack with
    | nil => rw [hs] at h; simp at h
    | cons m ms =>
      rw [List.replicate_succ]
      simp only [recordAll, List.foldl_cons]
      apply ih
      simp [record, hs]; rw [hs] at h; simpa using h

/-- Every picture the recorder returns is balanced, for every call sequence. -/
theorem end_recording_balanced {α : Type} (calls : List (Api α)) :
    netDepth (endRecording (recordAll Rec.init calls)).cmds = 0 := by
  have h0 := record_all_depth calls Rec.init (by simp [Rec.init, netDepth])
  have h1 := record_all_depth (List.replicate (recordAll Rec.init calls).stack.length .restore) _ h0
  unfold endRecording
  rw [h1, close_all_empties _ _ rfl]
  rfl

/-- A restore without a save records nothing. -/
theorem unmatched_restore_ignored {α : Type} (r : Rec α) (h : r.stack = []) : record r .restore = r := by
  simp [record, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKCanvas"
  let f := "src/ShimSkiaSharp/SKCanvas.cs"
  [ ⟨``recorder_matches_replay, .impl, s, f, "L289-L353", ["render.RenderingOrder", "coords.NestedTransformations"],
      "Recorded TotalMatrix/stack/_saveCount agree with reference replay for every call sequence."⟩,
    ⟨``inv_step, .impl, s, f, "L289-L353", ["render.RenderingOrder"],
      "Single-call preservation of the recorder/replay simulation invariant."⟩,
    ⟨``record_cmds_prefix, .impl, s, f, "L335-L353", [], "Recording only appends commands."⟩,
    ⟨``set_matrix_total_is_replayed_total, .impl, s, f, "L289-L293", ["coords.EstablishingANewUserSpace"],
      "SetMatrixCanvasCommand.TotalMatrix equals the replayed total matrix."⟩,
    ⟨``end_recording_keeps_open_saves, .impl, s, "src/ShimSkiaSharp/SKPictureRecorder.cs", "L27-L43", [],
      "Witness: the recorded commands alone leave a save open (EndRecording kept it before #589)."⟩,
    ⟨``end_recording_balanced, .impl, s, "src/ShimSkiaSharp/SKPictureRecorder.cs", "L27-L43", [],
      "Fixed (#589): every recorded picture is balanced."⟩,
    ⟨``unmatched_restore_ignored, .impl, s, f, "L319-L336", [],
      "A restore without a save records nothing, as in Skia."⟩,
    ⟨``balanced_api_records_balanced_save, .impl, s, f, "L295-L333", [],
      "Matched Save/Restore calls record a matched command pair."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKCanvas
