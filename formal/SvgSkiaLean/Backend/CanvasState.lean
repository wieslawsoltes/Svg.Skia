import SvgSkiaLean.Backend.Commands

/-!
  # SvgSkiaLean.Backend.CanvasState

  Reference (denotational) semantics of the command stream: a current frame
  (total matrix, device clip, cumulative layer opacity), a save stack, and the list of
  emitted draw events. This is the semantics every backend must refine
  (`Backend.Interface`). Restores on an empty stack are no-ops (Skia/shim behaviour).
-/

namespace SvgSkiaLean.Backend.CanvasState
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Backend.Commands

structure Frame where
  mat : Mat
  clip : Region
  alpha : Rat

/-- A visible draw: payload, the device-space shape, and the clip/alpha in effect. -/
structure Event (α : Type) where
  payload : α
  device : Region
  clip : Region
  alpha : Rat

structure St (α : Type) where
  cur : Frame
  stack : List Frame
  out : List (Event α)

def Frame.init : Frame := ⟨Mat.id, Region.univ, 1⟩

def applyClip (f : Frame) (shape : Region) : ClipOp → Frame
  | .intersect => { f with clip := Region.inter f.clip (Region.image f.mat shape) }
  | .difference => { f with clip := fun p => f.clip p ∧ ¬ Region.image f.mat shape p }

mutual
  def step {α : Type} (s : St α) : Cmd α → St α
    | .save => { s with stack := s.cur :: s.stack }
    | .saveLayer o => { s with stack := s.cur :: s.stack, cur := { s.cur with alpha := s.cur.alpha * o } }
    | .restore =>
        match s.stack with
        | [] => s
        | f :: fs => { s with cur := f, stack := fs }
    | .setMatrix delta _ => { s with cur := { s.cur with mat := s.cur.mat.concat delta } }
    | .clip shape op => { s with cur := applyClip s.cur shape op }
    | .draw shape a =>
        { s with out := s.out ++ [⟨a, Region.image s.cur.mat shape, s.cur.clip, s.cur.alpha⟩] }
    | .inlinePicture cs => runList s cs
    | .picture cs =>
        let r := runList ⟨s.cur, [], []⟩ cs
        { s with out := s.out ++ r.out }
  def runList {α : Type} (s : St α) : List (Cmd α) → St α
    | [] => s
    | c :: cs => runList (step s c) cs
end

theorem run_nil {α : Type} (s : St α) : runList s [] = s := by simp [runList]

theorem run_cons {α : Type} (s : St α) (c : Cmd α) (cs : List (Cmd α)) :
    runList s (c :: cs) = runList (step s c) cs := by simp [runList]

theorem run_append {α : Type} (s : St α) (a b : List (Cmd α)) :
    runList s (a ++ b) = runList (runList s a) b := by
  induction a generalizing s with
  | nil => simp [runList]
  | cons c cs ih => simp [runList, ih]

/-- Context independence: a well-bracketed stream never touches the frames below it and only
    appends events, which are determined by the current frame alone. -/
theorem balanced_run_frame_local {α : Type} {cs : List (Cmd α)} (h : Balanced cs) :
    ∀ s : St α, runList s cs =
      ⟨(runList ⟨s.cur, [], []⟩ cs).cur, s.stack, s.out ++ (runList ⟨s.cur, [], []⟩ cs).out⟩ := by
  induction h with
  | nil => intro s; cases s; simp [runList]
  | @plain c rest hc _ ih =>
      intro s
      cases c <;> simp [Cmd.isBracket] at hc <;>
        (rw [run_cons, ih, run_cons, ih (step _ _)]; simp [step, List.append_assoc])
  | @bracketSave body rest _ _ ihb ihr =>
      intro s
      have key : ∀ t : St α, runList t (.save :: body ++ .restore :: rest) =
          ⟨(runList ⟨t.cur, [], []⟩ rest).cur, t.stack,
            t.out ++ ((runList ⟨(step t (.save)).cur, [], []⟩ body).out ++
              (runList ⟨t.cur, [], []⟩ rest).out)⟩ := by
        intro t
        rw [List.cons_append, run_cons, run_append, run_cons]
        have h1 : runList (step t (.save)) body =
            ⟨(runList ⟨(step t (.save)).cur, [], []⟩ body).cur, t.cur :: t.stack,
              t.out ++ (runList ⟨(step t (.save)).cur, [], []⟩ body).out⟩ := by
          rw [ihb]; rfl
        rw [h1]
        simp only [step]
        rw [ihr]; simp [List.append_assoc]
      rw [key s, key ⟨s.cur, [], []⟩]; simp [step]
  | @bracketLayer o body rest _ _ ihb ihr =>
      intro s
      have key : ∀ t : St α, runList t (Cmd.saveLayer o :: body ++ .restore :: rest) =
          ⟨(runList ⟨t.cur, [], []⟩ rest).cur, t.stack,
            t.out ++ ((runList ⟨(step t (Cmd.saveLayer o)).cur, [], []⟩ body).out ++
              (runList ⟨t.cur, [], []⟩ rest).out)⟩ := by
        intro t
        rw [List.cons_append, run_cons, run_append, run_cons]
        have h1 : runList (step t (Cmd.saveLayer o)) body =
            ⟨(runList ⟨(step t (Cmd.saveLayer o)).cur, [], []⟩ body).cur, t.cur :: t.stack,
              t.out ++ (runList ⟨(step t (Cmd.saveLayer o)).cur, [], []⟩ body).out⟩ := by
          rw [ihb]; rfl
        rw [h1]
        simp only [step]
        rw [ihr]; simp [List.append_assoc]
      rw [key s, key ⟨s.cur, [], []⟩]; simp [step]
  | @inline inner rest _ _ ihi ihr =>
      intro s
      rw [run_cons, ihr, run_cons, ihr (step _ _)]
      simp only [step]; rw [ihi, ihi ⟨s.cur, [], []⟩]
      simp [List.append_assoc]

/-- A well-bracketed stream leaves the save stack exactly as it found it. -/
theorem balanced_preserves_stack {α : Type} {cs : List (Cmd α)} (h : Balanced cs) (s : St α) :
    (runList s cs).stack = s.stack := by
  rw [balanced_run_frame_local h]

/-- `save; body; restore` restores matrix, clip and alpha for any well-bracketed body. -/
theorem save_restore_neutral {α : Type} {body : List (Cmd α)} (h : Balanced body) (s : St α) :
    (runList s (.save :: body ++ [.restore])).cur = s.cur ∧
    (runList s (.save :: body ++ [.restore])).stack = s.stack := by
  rw [List.cons_append, run_cons, run_append, balanced_run_frame_local h]
  simp [step, runList]

/-- For well-bracketed pictures, inline replay and guarded (`DrawPicture`) replay coincide. -/
theorem inline_eq_guarded_of_balanced {α : Type} {cs : List (Cmd α)} (h : Balanced cs)
    (s : St α) (hcur : (runList ⟨s.cur, [], []⟩ cs).cur = s.cur) :
    step s (.inlinePicture cs) = step s (.picture cs) := by
  simp only [step]; rw [balanced_run_frame_local h, hcur]

/-- Witness (unguarded playback before #588, `SkiaModel.Draw(SKPicture, SKCanvas)` and the uncached
    `DrawPictureCanvasCommand` path): an unbalanced picture `[restore]` replayed inline pops the
    HOST canvas' saved frame, while guarded `DrawPicture` replay leaves it untouched. -/
theorem inline_unbalanced_corrupts_host :
    let host : Frame := ⟨Mat.translate 5 5, Region.univ, 1⟩
    let s : St Unit := ⟨⟨Mat.id, Region.univ, 1⟩, [host], []⟩
    (step s (.inlinePicture [.restore])).stack = [] ∧
    (step s (.picture [.restore])).stack = [host] ∧
    (step s (.inlinePicture [.restore])).cur.mat = Mat.translate 5 5 ∧
    (step s (.picture [.restore])).cur.mat = Mat.id := by
  simp [step, runList]

/-- Witness (leak before #588): a picture that saves and concatenates but never restores leaks its
    matrix into everything the host draws afterwards when replayed inline. -/
theorem inline_missing_restore_leaks_matrix :
    let s : St Unit := ⟨Frame.init, [], []⟩
    (step s (.inlinePicture [.save, .setMatrix (Mat.scale 2 2) (Mat.scale 2 2)])).cur.mat = Mat.scale 2 2 ∧
    (step s (.picture [.save, .setMatrix (Mat.scale 2 2) (Mat.scale 2 2)])).cur.mat = Mat.id := by
  simp [step, runList, Frame.init, concat_id_left]

/-- Fixed (#588): inline playback is now guarded like `DrawPicture`, so for every picture —
    balanced or not — the host's current frame and save stack are unchanged afterwards. -/
theorem guarded_playback_preserves_host {α : Type} (cs : List (Cmd α)) (s : St α) :
    (step s (.picture cs)).cur = s.cur ∧ (step s (.picture cs)).stack = s.stack := by
  simp [step]

/-- Guarded playback still draws everything the picture draws, after what the host drew. -/
theorem guarded_playback_keeps_output {α : Type} (cs : List (Cmd α)) (s : St α) :
    ∃ r, (step s (.picture cs)).out = s.out ++ r := by
  exact ⟨_, rfl⟩

/-- Clips only shrink while no restore is executed. -/
theorem clip_monotone_step {α : Type} (s : St α) (shape : Region) (op : ClipOp) :
    Region.Subset (step s (.clip shape op)).cur.clip s.cur.clip := by
  cases op <;> intro p hp <;> simp [step, applyClip, Region.inter] at hp ⊢ <;> exact hp.1

/-- Every emitted event carries the clip in effect when it was drawn (drawing never escapes the
    current clip). -/
theorem draw_event_uses_current_clip {α : Type} (s : St α) (shape : Region) (a : α) :
    ∃ e, (step s (.draw shape a)).out = s.out ++ [e] ∧ e.clip = s.cur.clip ∧
      e.device = Region.image s.cur.mat shape := by
  exact ⟨_, rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Backend/CanvasState"
  [ ⟨``balanced_run_frame_local, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L250-L294", ["render.RenderingOrder"],
      "Well-bracketed streams are context independent: they only read the current frame."⟩,
    ⟨``balanced_preserves_stack, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L250-L294", ["render.RenderingOrder"],
      "Well-bracketed streams preserve the save stack."⟩,
    ⟨``save_restore_neutral, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L261-L277", ["render.RenderingOrder"],
      "save; body; restore restores matrix, clip and alpha."⟩,
    ⟨``inline_eq_guarded_of_balanced, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L339-L356", ["struct.UseElement"],
      "Inline and guarded picture replay coincide for well-bracketed, state-neutral pictures."⟩,
    ⟨``inline_unbalanced_corrupts_host, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L509-L573", [],
      "Witness: before #588 an extra Restore in inline replay popped the host canvas state."⟩,
    ⟨``guarded_playback_preserves_host, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L539-L575", ["render.RenderingOrder"],
      "Fixed (#588): inline playback leaves the host frame and save stack unchanged for every picture."⟩,
    ⟨``guarded_playback_keeps_output, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L539-L575", [],
      "Guarded playback keeps everything the picture draws."⟩,
    ⟨``inline_missing_restore_leaks_matrix, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L509-L573", [],
      "Witness: before #588 inline replay leaked unrestored matrix changes into the host."⟩,
    ⟨``clip_monotone_step, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L241-L260", ["masking.EstablishingANewClippingPath", "render.ClippingMaskingObjectOpacity#1"],
      "Clip commands only shrink the device clip."⟩,
    ⟨``draw_event_uses_current_clip, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L357-L424", ["render.PaintersModel", "render.ClippingMaskingObjectOpacity#1"],
      "Draws are emitted in order with the clip and matrix in effect."⟩ ]

end SvgSkiaLean.Backend.CanvasState
