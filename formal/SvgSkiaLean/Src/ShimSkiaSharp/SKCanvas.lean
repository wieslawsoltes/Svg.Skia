import SvgSkiaLean.Backend.CanvasState

/-!
  # src/ShimSkiaSharp/SKCanvas.cs, SKPictureRecorder.cs

  The shim recording canvas: every API call appends a `CanvasCommand`; `SetMatrix` stores
  `(delta, TotalMatrix.PreConcat(delta))`, `Save*` push `TotalMatrix` and emit the current
  `_saveCount`, `Restore` pops (ignored on an empty stack but still emitted).

  We prove the recorder's annotations agree with the reference replay semantics for *every*
  call sequence (balanced or not), and that `EndRecording` does not close open saves.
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
      | [] => { r with cmds := r.cmds ++ [.restore] }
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
          simp [record, this, runList, step, hs, Inv, h1, h3]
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

/-- `EndRecording` keeps commands verbatim: an unclosed `Save` yields an unbalanced picture
    (Skia's native recorder would auto-restore). Combined with unguarded replay
    (`Backend.CanvasState.inline_missing_restore_leaks_matrix`) this leaks state. -/
theorem end_recording_keeps_open_saves :
    (recordAll (α := Unit) Rec.init [.save, .setMatrix (Mat.scale 2 2)]).cmds =
      [.save, .setMatrix (Mat.scale 2 2) (Mat.id.concat (Mat.scale 2 2))] ∧
    netDepth (recordAll (α := Unit) Rec.init [.save, .setMatrix (Mat.scale 2 2)]).cmds = 1 := by
  simp [recordAll, record, Rec.init, netDepth]

/-- Balanced API usage produces a balanced command stream. -/
theorem balanced_api_records_balanced_save {α : Type} (r : Rec α) :
    (recordAll r [.save, .restore]).cmds = r.cmds ++ [.save, .restore] := by
  simp [recordAll, record]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKCanvas"
  let f := "src/ShimSkiaSharp/SKCanvas.cs"
  [ ⟨``recorder_matches_replay, .impl, s, f, "L289-L346", ["render.RenderingModel", "coords.NestedTransformations"],
      "Recorded TotalMatrix/stack/_saveCount agree with reference replay for every call sequence."⟩,
    ⟨``inv_step, .impl, s, f, "L289-L346", ["render.RenderingModel"],
      "Single-call preservation of the recorder/replay simulation invariant."⟩,
    ⟨``record_cmds_prefix, .impl, s, f, "L333-L346", [], "Recording only appends commands."⟩,
    ⟨``set_matrix_total_is_replayed_total, .impl, s, f, "L289-L293", ["coords.EstablishingANewUserSpace"],
      "SetMatrixCanvasCommand.TotalMatrix equals the replayed total matrix."⟩,
    ⟨``end_recording_keeps_open_saves, .impl, s, "src/ShimSkiaSharp/SKPictureRecorder.cs", "L23-L31", [],
      "DEFECT: EndRecording does not auto-close open saves (unbalanced pictures possible)."⟩,
    ⟨``balanced_api_records_balanced_save, .impl, s, f, "L295-L331", [],
      "Matched Save/Restore calls record a matched command pair."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKCanvas
