import SvgSkiaLean.Backend.SkiaSharp.SkiaModelBackend
import SvgSkiaLean.Backend.Template.FlattenedBackend

/-!
  # SvgSkiaLean.Backend.CrossBackend

  The reuse argument, instantiated with two concrete backends of different shape:

  * `SkiaModelBackend` — the SkiaSharp renderer (`SkiaModel.Draw`), a frame-record state machine;
  * `FlattenedBackend` — a non-SkiaSharp backend in the GPU/PDF style, keeping parallel matrix,
    clip and opacity stacks and submitting pre-transformed geometry.

  Neither proof mentions the other, yet both are lawful, so they emit identical draw events for
  every command stream and every SkiaSharp configuration. A new backend needs only its own
  `LawfulRenderBackend` instance to inherit this agreement.
-/

namespace SvgSkiaLean.Backend.CrossBackend
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Backend.Commands
open SvgSkiaLean.Backend.CanvasState
open SvgSkiaLean.Backend.Interface
open SvgSkiaLean.Backend.SkiaSharp.SkiaModelBackend
open SvgSkiaLean.Backend.Template.FlattenedBackend

/-- The parallel-stack backend and the SkiaSharp backend produce the same draw events for every
    command stream, whatever the SkiaSharp configuration. -/
theorem flattened_agrees_with_skia (α : Type) (B : SkiaSharp α) (cs : List (Cmd α)) :
    (cs.foldl fexec (⟨[Mat.id], [Region.univ], [1], []⟩ : FState α)).out =
      (cs.foldl (drawCmd B) ⟨Frame.init, [], []⟩).out := by
  rw [flattened_backend_refines_reference, skia_backend_refines_reference]

/-- The same agreement obtained generically from `lawful_backends_agree`, i.e. without using the
    two backends' internals beyond their lawfulness instances. -/
theorem flattened_agrees_with_skia_generic (α : Type) (B : SkiaSharp α) (cs : List (Cmd α)) :
    (flatBackend α).events (@execAll Unit α (flatBackend α) (flatBackend α).init cs) =
      (skiaBackend α B).events (@execAll (SkiaSharp α) α (skiaBackend α B) (skiaBackend α B).init cs) :=
  @lawful_backends_agree Unit (SkiaSharp α) α (flatBackend α) (flatLawful α) (skiaBackend α B) (skiaLawful α B) cs

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Backend/CrossBackend"
  let f := "src/ShimSkiaSharp/ICanvasCommandVisitor.cs"
  [ ⟨``flattened_agrees_with_skia, .backend, s, f, "L1-L22", ["render.RenderingOrder"],
      "A non-SkiaSharp parallel-stack backend emits exactly the SkiaSharp backend's draw events."⟩,
    ⟨``flattened_agrees_with_skia_generic, .backend, s, f, "L1-L22", ["render.RenderingOrder"],
      "Backend agreement follows from lawfulness alone (lawful_backends_agree)."⟩ ]

end SvgSkiaLean.Backend.CrossBackend
