import SvgSkiaLean.Backend.CanvasState

/-!
  # SvgSkiaLean.Backend.Interface

  The reusable backend contract. A renderer (SkiaSharp today; GPU, PDF, Direct2D,
  WebGPU, ... tomorrow) is a `RenderBackend`: an opaque state machine executing
  shim `Cmd`s plus an observation (the draw events it produced). It is *lawful* when a
  simulation relation ties it to the reference semantics `CanvasState.step`.

  `lawful_backend_refines_reference` then gives every lawful backend, for free, every
  property proved about the reference semantics (bracket neutrality, clip monotonicity,
  painter's order, compositing algebra on its events, ...).
-/

namespace SvgSkiaLean.Backend.Interface
open SvgSkiaLean.Backend.Commands
open SvgSkiaLean.Backend.CanvasState

/-- A rendering backend for payloads `α`. -/
class RenderBackend (β : Type) (α : Type) where
  /-- Backend-native state (native canvas handle, GPU encoder, PDF stream, ...). -/
  State : Type
  init : State
  /-- Execute one shim command. -/
  exec : State → Cmd α → State
  /-- Observable output: the ordered draw events. -/
  events : State → List (Event α)

/-- Execute a whole stream. -/
def execAll {β α : Type} [B : RenderBackend β α] (b : B.State) (cs : List (Cmd α)) : B.State :=
  cs.foldl B.exec b

/-- Lawfulness: a simulation relation with the reference semantics, preserved by every command,
    that relates the initial states and agrees on observed events. -/
class LawfulRenderBackend (β : Type) (α : Type) [B : RenderBackend β α] where
  R : B.State → St α → Prop
  init_rel : R B.init ⟨Frame.init, [], []⟩
  exec_rel : ∀ b s c, R b s → R (B.exec b c) (step s c)
  events_rel : ∀ b s, R b s → B.events b = s.out

/-- Reference run as a fold. -/
theorem run_list_eq_foldl {α : Type} (s : St α) (cs : List (Cmd α)) :
    runList s cs = cs.foldl step s := by
  induction cs generalizing s with
  | nil => simp [runList]
  | cons c cs ih => simp [runList, ih]

theorem exec_all_rel {β α : Type} [B : RenderBackend β α] [L : LawfulRenderBackend β α]
    (b : B.State) (s : St α) (cs : List (Cmd α)) (h : L.R b s) :
    L.R (execAll (β := β) b cs) (runList s cs) := by
  induction cs generalizing b s with
  | nil => simpa [execAll, runList] using h
  | cons c cs ih =>
      simp only [execAll, List.foldl_cons, runList] at *
      exact ih _ _ (L.exec_rel b s c h)

/-- **Main reuse theorem**: any lawful backend produces exactly the reference events for every
    command stream. -/
theorem lawful_backend_refines_reference {β α : Type} [B : RenderBackend β α]
    [L : LawfulRenderBackend β α] (cs : List (Cmd α)) :
    B.events (execAll (β := β) B.init cs) = (runList ⟨Frame.init, [], []⟩ cs).out :=
  L.events_rel _ _ (exec_all_rel _ _ cs L.init_rel)

/-- Corollary: two lawful backends are observationally equivalent (e.g. a SkiaSharp raster
    and a future GPU backend render the same event sequence). -/
theorem lawful_backends_agree {β₁ β₂ α : Type} [B₁ : RenderBackend β₁ α] [L₁ : LawfulRenderBackend β₁ α]
    [B₂ : RenderBackend β₂ α] [L₂ : LawfulRenderBackend β₂ α] (cs : List (Cmd α)) :
    B₁.events (execAll (β := β₁) B₁.init cs) = B₂.events (execAll (β := β₂) B₂.init cs) := by
  rw [lawful_backend_refines_reference, lawful_backend_refines_reference]

/-- The reference semantics is itself a (trivially) lawful backend. -/
structure Reference where

instance referenceBackend (α : Type) : RenderBackend Reference α where
  State := St α
  init := ⟨Frame.init, [], []⟩
  exec := step
  events := St.out

instance referenceLawful (α : Type) : LawfulRenderBackend Reference α where
  R b s := b = s
  init_rel := rfl
  exec_rel _ _ _ h := by subst h; rfl
  events_rel _ _ h := by subst h; rfl

/-- Sanity: the reference instance satisfies the main theorem by `rfl`-level reasoning. -/
theorem reference_backend_events (α : Type) (cs : List (Cmd α)) :
    (referenceBackend α).events (execAll (β := Reference) (referenceBackend α).init cs) =
      (runList ⟨Frame.init, [], []⟩ cs).out :=
  lawful_backend_refines_reference (β := Reference) cs

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Backend/Interface"
  let f := "src/ShimSkiaSharp/ICanvasCommandVisitor.cs"
  [ ⟨``lawful_backend_refines_reference, .backend, s, f, "L1-L22", ["render.RenderingOrder", "render.Introduction", "render.Introduction#1"],
      "Any lawful backend emits exactly the reference draw events for every command stream."⟩,
    ⟨``lawful_backends_agree, .backend, s, f, "L1-L22", ["render.RenderingOrder"],
      "Any two lawful backends are observationally equivalent."⟩,
    ⟨``exec_all_rel, .backend, s, f, "L1-L22", ["render.RenderingOrder"],
      "The simulation relation is preserved over whole command streams."⟩,
    ⟨``reference_backend_events, .backend, s, f, "L1-L22", ["render.RenderingOrder"],
      "The reference semantics is a lawful backend."⟩ ]

end SvgSkiaLean.Backend.Interface
