import SvgSkiaLean.Backend.Interface

/-!
  # SvgSkiaLean.Backend.Template.FlattenedBackend

  Template for **new rendering backends** (GPU tessellator, PDF/vector writer, Direct2D,
  WebGPU, ...). Such backends typically keep *parallel stacks* (matrix stack, clip stack,
  layer-opacity stack) instead of frame records and pre-transform geometry before
  submission. This file shows the complete recipe:

  1. define the native state and `exec`,
  2. define the simulation relation `R` to the reference `St`,
  3. prove `exec_rel` by cases,
  4. obtain `lawful_backend_refines_reference` / `lawful_backends_agree` for free —
     including agreement with the SkiaSharp backend.

  Copy this file to `Backend/<NewBackend>/...` and replace the state/exec with the real API.
-/

namespace SvgSkiaLean.Backend.Template.FlattenedBackend
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Backend.Commands
open SvgSkiaLean.Backend.CanvasState
open SvgSkiaLean.Backend.Interface

/-- Parallel-stack native state; heads are the current values. -/
structure FState (α : Type) where
  mats : List Mat
  clips : List Region
  alphas : List Rat
  /-- Device-space submissions (geometry already transformed). -/
  out : List (Event α)

def top {γ : Type} (d : γ) : List γ → γ
  | [] => d
  | x :: _ => x

def setTop {γ : Type} (x : γ) : List γ → List γ
  | [] => [x]
  | _ :: xs => x :: xs

def pop {γ : Type} : List γ → List γ
  | [_] => []
  | [] => []
  | _ :: xs => xs

mutual
  def fexec {α : Type} (b : FState α) : Cmd α → FState α
    | .save => ⟨top Mat.id b.mats :: b.mats, top Region.univ b.clips :: b.clips,
                top 1 b.alphas :: b.alphas, b.out⟩
    | .saveLayer o => ⟨top Mat.id b.mats :: b.mats, top Region.univ b.clips :: b.clips,
                top 1 b.alphas * o :: b.alphas, b.out⟩
    | .restore =>
        match b.mats, b.clips, b.alphas with
        | _ :: m :: ms, _ :: c :: cs, _ :: a :: as_ => ⟨m :: ms, c :: cs, a :: as_, b.out⟩
        | _, _, _ => b
    | .setMatrix d _ => { b with mats := setTop ((top Mat.id b.mats).concat d) b.mats }
    | .clip sh op =>
        let f := applyClip ⟨top Mat.id b.mats, top Region.univ b.clips, top 1 b.alphas⟩ sh op
        { b with clips := setTop f.clip b.clips }
    | .draw sh a =>
        { b with out := b.out ++ [⟨a, Region.image (top Mat.id b.mats) sh, top Region.univ b.clips,
                                   top 1 b.alphas⟩] }
    | .inlinePicture cs => flist b cs
    | .picture cs =>
        let r := flist ⟨[top Mat.id b.mats], [top Region.univ b.clips], [top 1 b.alphas], []⟩ cs
        { b with out := b.out ++ r.out }
  def flist {α : Type} (b : FState α) : List (Cmd α) → FState α
    | [] => b
    | c :: cs => flist (fexec b c) cs
end

/-- Simulation relation: parallel stacks are the frame stack unzipped. -/
def R {α : Type} (b : FState α) (s : St α) : Prop :=
  b.mats = s.cur.mat :: s.stack.map Frame.mat ∧
  b.clips = s.cur.clip :: s.stack.map Frame.clip ∧
  b.alphas = s.cur.alpha :: s.stack.map Frame.alpha ∧
  b.out = s.out

theorem frame_eta (f : Frame) : (⟨f.mat, f.clip, f.alpha⟩ : Frame) = f := rfl

mutual
  theorem fexec_rel {α : Type} (b : FState α) (s : St α) (c : Cmd α) (h : R b s) :
      R (fexec b c) (step s c) := by
    obtain ⟨hm, hc, ha, ho⟩ := h
    cases c with
    | save => simp [fexec, step, R, hm, hc, ha, ho, top]
    | saveLayer o => simp [fexec, step, R, hm, hc, ha, ho, top]
    | restore =>
        cases hs : s.stack with
        | nil => simp [fexec, step, R, hm, hc, ha, ho, hs]
        | cons f fs => simp [fexec, step, R, hm, hc, ha, ho, hs]
    | setMatrix d t => simp [fexec, step, R, hm, hc, ha, ho, top, setTop]
    | clip sh op => cases op <;> simp [fexec, step, R, hm, hc, ha, ho, top, setTop, applyClip]
    | draw sh a => simp [fexec, step, R, hm, hc, ha, ho, top]
    | inlinePicture cs =>
        simp only [fexec, step]; exact flist_rel b s cs ⟨hm, hc, ha, ho⟩
    | picture cs =>
        have hr := flist_rel ⟨[top Mat.id b.mats], [top Region.univ b.clips], [top 1 b.alphas], []⟩
          ⟨s.cur, [], []⟩ cs (by simp [R, hm, hc, ha, top])
        simp only [fexec, step, R] at hr ⊢
        refine ⟨by simp [hm], by simp [hc], by simp [ha], ?_⟩
        rw [ho, hr.2.2.2]
  theorem flist_rel {α : Type} (b : FState α) (s : St α) (cs : List (Cmd α)) (h : R b s) :
      R (flist b cs) (runList s cs) := by
    cases cs with
    | nil => simpa [flist, runList] using h
    | cons c cs =>
        simp only [flist, runList]
        exact flist_rel _ _ cs (fexec_rel b s c h)
end

@[instance_reducible] def flatBackend (α : Type) : RenderBackend Unit α where
  State := FState α
  init := ⟨[Mat.id], [Region.univ], [1], []⟩
  exec := fexec
  events := FState.out

@[instance_reducible] def flatLawful (α : Type) : @LawfulRenderBackend Unit α (flatBackend α) :=
  letI := flatBackend α
  { R := R
    init_rel := ⟨rfl, rfl, rfl, rfl⟩
    exec_rel := fexec_rel
    events_rel := fun _ _ h => h.2.2.2 }

/-- The template backend emits exactly the reference events — and therefore exactly what the
    SkiaSharp backend emits (`SkiaModelBackend.skia_backend_refines_reference`). -/
theorem flattened_backend_refines_reference (α : Type) (cs : List (Cmd α)) :
    (cs.foldl fexec (⟨[Mat.id], [Region.univ], [1], []⟩ : FState α)).out =
      (runList ⟨Frame.init, [], []⟩ cs).out :=
  @lawful_backend_refines_reference Unit α (flatBackend α) (flatLawful α) cs

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Backend/Template"
  let f := "src/ShimSkiaSharp/ICanvasCommandVisitor.cs"
  [ ⟨``fexec_rel, .backend, s, f, "L1-L22", ["render.RenderingModel"],
      "Parallel-stack backends simulate the reference frame semantics command by command."⟩,
    ⟨``flist_rel, .backend, s, f, "L1-L22", ["render.RenderingModel"],
      "Parallel-stack simulation over whole streams."⟩,
    ⟨``flattened_backend_refines_reference, .backend, s, f, "L1-L22", ["render.RenderingModel"],
      "Template new-backend is lawful: identical events to the reference and to SkiaSharp."⟩ ]

end SvgSkiaLean.Backend.Template.FlattenedBackend
