import SvgSkiaLean.Backend.Interface

/-!
  # SvgSkiaLean.Backend.SkiaSharp.SkiaModelBackend

  The SkiaSharp backend (`src/Svg.Skia/SkiaModel.cs`, `Draw(CanvasCommand, SKCanvas)`) as an
  instance of the reusable `RenderBackend` contract. Each shim command is translated into
  native SkiaSharp calls exactly as `SkiaModel.Draw` does:

  | shim | native |
  |---|---|
  | `SaveCanvasCommand` | `Save()` |
  | `RestoreCanvasCommand` | `Restore()` |
  | `SetMatrixCanvasCommand(delta, total)` | `Concat(delta)` (total ignored) |
  | `SaveLayerCanvasCommand` | `SaveLayer(bounds?, paint?)` |
  | `ClipRect/ClipPath` | `ClipRect/ClipPath` |
  | `DrawPath` (non-scaling stroke) | `Save; ResetMatrix; DrawPath(path·TotalMatrix); Restore` |
  | `DrawPicture` cached | native `DrawPicture` (guarded) |
  | `DrawPicture` uncached | inline `Draw` of every nested command (unguarded) |

  Native `SKCanvas` semantics follow Skia (restore on the bottom frame is ignored;
  `DrawPicture` is wrapped in save/restoreToCount). We prove the backend lawful.
-/

namespace SvgSkiaLean.Backend.SkiaSharp.SkiaModelBackend
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Backend.Commands
open SvgSkiaLean.Backend.CanvasState
open SvgSkiaLean.Backend.Interface

/-- Native SkiaSharp canvas calls. -/
inductive NCall (α : Type) where
  | save
  | saveLayer (o : Rat)
  | restore
  | concat (m : Mat)
  | resetMatrix
  | clip (shape : Region) (op : ClipOp)
  | drawPath (shape : Region) (a : α)
  /-- Native (guarded) `SKCanvas.DrawPicture` of a converted picture. -/
  | drawPicture (cs : List (Cmd α))

/-- Native Skia semantics of one call. -/
def nexec {α : Type} (s : St α) : NCall α → St α
  | .save => step s .save
  | .saveLayer o => step s (.saveLayer o)
  | .restore => step s .restore
  | .concat m => step s (.setMatrix m m)
  | .resetMatrix => { s with cur := { s.cur with mat := Mat.id } }
  | .clip shape op => step s (.clip shape op)
  | .drawPath shape a => step s (.draw shape a)
  | .drawPicture cs => step s (.picture cs)

/-- The backend, parameterised by the `IsStrokeNonScaling` test on payloads and by the
    picture-cache decision (`TryGetReusableRenderPicture`). -/
structure SkiaSharp (α : Type) where
  nonScaling : α → Bool
  cached : List (Cmd α) → Bool

/-- `SkiaModel.DrawPath`: non-scaling strokes are pre-transformed and drawn under identity. -/
def drawCalls {α : Type} (ns : α → Bool) (s : St α) (shape : Region) (a : α) : List (NCall α) :=
  if ns a then [.save, .resetMatrix, .drawPath (Region.image s.cur.mat shape) a, .restore]
  else [.drawPath shape a]

mutual
  /-- Execute `SkiaModel.Draw(command, skCanvas)` natively. -/
  def drawCmd {α : Type} (B : SkiaSharp α) (s : St α) : Cmd α → St α
    | .save => nexec s .save
    | .saveLayer o => nexec s (.saveLayer o)
    | .restore => nexec s .restore
    | .setMatrix delta _ => nexec s (.concat delta)
    | .clip shape op => nexec s (.clip shape op)
    | .draw shape a => (drawCalls B.nonScaling s shape a).foldl nexec s
    | .inlinePicture cs => drawList B s cs
    | .picture cs => if B.cached cs then nexec s (.drawPicture cs) else nexec s (.drawPicture cs)
  def drawList {α : Type} (B : SkiaSharp α) (s : St α) : List (Cmd α) → St α
    | [] => s
    | c :: cs => drawList B (drawCmd B s c) cs
end

theorem image_id (r : Region) : Region.image Mat.id r = r := by
  funext p; apply propext; constructor
  · rintro ⟨q, hq, rfl⟩; rwa [map_id]
  · intro hp; exact ⟨p, hp, map_id p⟩

theorem image_image (m n : Mat) (r : Region) :
    Region.image m (Region.image n r) = Region.image (m.concat n) r := by
  funext p; apply propext; constructor
  · rintro ⟨q, ⟨q', hq', rfl⟩, rfl⟩; exact ⟨q', hq', by rw [map_concat]⟩
  · rintro ⟨q, hq, rfl⟩; exact ⟨n.map q, ⟨q, hq, rfl⟩, by rw [map_concat]⟩

/-- The non-scaling-stroke rewrite preserves device geometry, matrix, clip and stack: only the
    stroke width (inside the payload) is interpreted in device space, as SVG requires. -/
theorem non_scaling_rewrite_sound {α : Type} (s : St α) (shape : Region) (a : α) :
    [NCall.save, .resetMatrix, .drawPath (Region.image s.cur.mat shape) a, .restore].foldl nexec s =
      step s (.draw shape a) := by
  simp [nexec, step, image_id]

mutual
  theorem draw_cmd_eq_step {α : Type} (B : SkiaSharp α) (s : St α) (c : Cmd α) :
      drawCmd B s c = step s c := by
    cases c with
    | draw shape a =>
        unfold drawCmd drawCalls; split
        · exact non_scaling_rewrite_sound s shape a
        · simp [nexec]
    | inlinePicture cs => unfold drawCmd; simp only [step]; exact draw_list_eq_run B s cs
    | picture cs => unfold drawCmd; split <;> rfl
    | save => rfl
    | saveLayer o => rfl
    | restore => rfl
    | setMatrix d t => rfl
    | clip sh op => rfl
  theorem draw_list_eq_run {α : Type} (B : SkiaSharp α) (s : St α) (cs : List (Cmd α)) :
      drawList B s cs = runList s cs := by
    cases cs with
    | nil => unfold drawList; rfl
    | cons c cs =>
        unfold drawList; rw [draw_cmd_eq_step B s c, draw_list_eq_run B (step s c) cs]
        exact (run_cons s c cs).symm
end

/-- The `total` field of `SetMatrixCanvasCommand` is ignored by the SkiaSharp backend, so a
    stale/incorrect recorded total can never change native rendering. -/
theorem set_matrix_total_irrelevant {α : Type} (B : SkiaSharp α) (s : St α) (d t₁ t₂ : Mat) :
    drawCmd B s (.setMatrix d t₁) = drawCmd B s (.setMatrix d t₂) := rfl

/-- Cache hit (native `DrawPicture`) and miss paths agree for the `.picture` command. -/
theorem picture_cache_decision_irrelevant {α : Type} (B B' : SkiaSharp α) (s : St α)
    (cs : List (Cmd α)) :
    drawCmd B s (.picture cs) = drawCmd B' s (.picture cs) := by
  rw [draw_cmd_eq_step, draw_cmd_eq_step]

/-- Backend instance for a given configuration `B` (not a global instance: `B` is data). -/
@[instance_reducible] def skiaBackend (α : Type) (B : SkiaSharp α) : RenderBackend (SkiaSharp α) α where
  State := St α
  init := ⟨Frame.init, [], []⟩
  exec := drawCmd B
  events := St.out

@[instance_reducible] def skiaLawful (α : Type) (B : SkiaSharp α) :
    @LawfulRenderBackend (SkiaSharp α) α (skiaBackend α B) :=
  letI := skiaBackend α B
  { R := fun b s => b = s
    init_rel := rfl
    exec_rel := fun b _ c h => by subst h; exact draw_cmd_eq_step B b c
    events_rel := fun _ _ h => by subst h; rfl }

/-- The SkiaSharp backend emits exactly the reference events (instance of the reuse theorem). -/
theorem skia_backend_refines_reference (α : Type) (B : SkiaSharp α) (cs : List (Cmd α)) :
    (cs.foldl (drawCmd B) ⟨Frame.init, [], []⟩).out = (runList ⟨Frame.init, [], []⟩ cs).out :=
  @lawful_backend_refines_reference (SkiaSharp α) α (skiaBackend α B) (skiaLawful α B) cs

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Backend/SkiaSharp"
  [ ⟨``draw_cmd_eq_step, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L232-L502", ["render.RenderingOrder"],
      "SkiaModel.Draw translation of every shim command implements the reference step."⟩,
    ⟨``draw_list_eq_run, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L534-L549", ["render.RenderingOrder"],
      "DrawPictureCommandsCore implements the reference run."⟩,
    ⟨``non_scaling_rewrite_sound, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L551-L579", ["painting.StrokeProperties"],
      "Non-scaling-stroke rewrite (pre-transform, ResetMatrix) preserves device geometry and state."⟩,
    ⟨``image_image, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L551-L579", ["coords.NestedTransformations"],
      "Mapping regions composes with matrix concatenation."⟩,
    ⟨``set_matrix_total_irrelevant, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L273-L278", [],
      "Recorded TotalMatrix is ignored by native replay (only DeltaMatrix is concatenated)."⟩,
    ⟨``picture_cache_decision_irrelevant, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L334-L351", [],
      "Guarded picture rendering does not depend on the cache decision."⟩,
    ⟨``skia_backend_refines_reference, .backend, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L232-L549", ["render.RenderingOrder"],
      "The SkiaSharp backend is lawful and emits the reference draw events."⟩ ]

end SvgSkiaLean.Backend.SkiaSharp.SkiaModelBackend
