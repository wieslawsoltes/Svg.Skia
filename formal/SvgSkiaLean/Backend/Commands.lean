import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SvgSkiaLean.Backend.Commands

  Backend-agnostic canvas command stream mirroring `ShimSkiaSharp.CanvasCommand`
  (`Save`, `SaveLayer`, `Restore`, `SetMatrix(delta,total)`, `ClipRect`, `ClipPath`, `Draw*`).
  Geometry is abstracted as point sets (`Region`), paints/payloads as an opaque `α`, so the
  same stream can be interpreted by SkiaSharp, a GPU backend, a PDF/vector exporter, or
  the reference semantics in `Backend.CanvasState`.
-/

namespace SvgSkiaLean.Backend.Commands
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- A (possibly infinite) set of points in some coordinate space. -/
abbrev Region := Point → Prop

def Region.univ : Region := fun _ => True
def Region.inter (a b : Region) : Region := fun p => a p ∧ b p
def Region.ofRect (r : Rect) : Region := fun p => r.containsPt p
def Region.Subset (a b : Region) : Prop := ∀ p, a p → b p
/-- Device-space image of a local region under `m`. -/
def Region.image (m : Mat) (s : Region) : Region := fun p => ∃ q, s q ∧ m.map q = p

/-- `SKClipOperation`. -/
inductive ClipOp | intersect | difference
  deriving Repr, DecidableEq

/-- Canvas commands, generic in the draw payload `α` (path+paint, image, text run, ...). -/
inductive Cmd (α : Type) where
  | save
  | saveLayer (opacity : Rat)
  | restore
  /-- `SetMatrixCanvasCommand(delta, total)`: backends `Concat(delta)`; `total` is the
      recorder's claim about the resulting matrix. -/
  | setMatrix (delta total : Mat)
  | clip (shape : Region) (op : ClipOp)
  | draw (shape : Region) (payload : α)
  /-- Inline (unguarded) replay of a nested picture. -/
  | inlinePicture (cmds : List (Cmd α))
  /-- Guarded nested picture (`SKCanvas.DrawPicture`: save … restoreToCount). -/
  | picture (cmds : List (Cmd α))

/-- Atomic commands: neither brackets nor nested inline pictures. -/
def Cmd.isBracket {α : Type} : Cmd α → Bool
  | .save | .saveLayer _ | .restore | .inlinePicture _ => true
  | _ => false

/-- Well-bracketed command lists: every `save`/`saveLayer` matched by a later `restore`. -/
inductive Balanced {α : Type} : List (Cmd α) → Prop
  | nil : Balanced []
  | plain {c : Cmd α} {cs : List (Cmd α)} : c.isBracket = false → Balanced cs → Balanced (c :: cs)
  | bracketSave {body rest : List (Cmd α)} :
      Balanced body → Balanced rest → Balanced (.save :: body ++ .restore :: rest)
  | bracketLayer {o : Rat} {body rest : List (Cmd α)} :
      Balanced body → Balanced rest → Balanced (.saveLayer o :: body ++ .restore :: rest)
  | inline {inner rest : List (Cmd α)} :
      Balanced inner → Balanced rest → Balanced (.inlinePicture inner :: rest)

theorem balanced_append {α : Type} {a b : List (Cmd α)} (ha : Balanced a) (hb : Balanced b) :
    Balanced (a ++ b) := by
  induction ha with
  | nil => simpa using hb
  | plain h _ ih => exact .plain h ih
  | bracketSave hbody _ _ ih2 =>
      simpa [List.append_assoc] using Balanced.bracketSave hbody ih2
  | bracketLayer hbody _ _ ih2 =>
      simpa [List.append_assoc] using Balanced.bracketLayer hbody ih2
  | inline hi _ _ ih2 => exact .inline hi ih2

/-- Number of `save`/`saveLayer` minus number of `restore` (as an integer). -/
def netDepth {α : Type} : List (Cmd α) → Int
  | [] => 0
  | .save :: cs => netDepth cs + 1
  | .saveLayer _ :: cs => netDepth cs + 1
  | .restore :: cs => netDepth cs - 1
  | _ :: cs => netDepth cs

theorem net_depth_append {α : Type} (a b : List (Cmd α)) :
    netDepth (a ++ b) = netDepth a + netDepth b := by
  induction a with
  | nil => simp [netDepth]
  | cons c cs ih => cases c <;> simp [netDepth, ih] <;> omega

theorem balanced_net_zero {α : Type} {cs : List (Cmd α)} (h : Balanced cs) : netDepth cs = 0 := by
  induction h with
  | nil => rfl
  | @plain c _ hb _ ih => cases c <;> simp_all [Cmd.isBracket, netDepth]
  | bracketSave _ _ ih1 ih2 => simp [netDepth, net_depth_append, ih1, ih2]
  | bracketLayer _ _ ih1 ih2 => simp [netDepth, net_depth_append, ih1, ih2]
  | inline _ _ _ ih2 => simp [netDepth, ih2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Backend/Commands"
  let f := "src/ShimSkiaSharp/SKCanvas.cs"
  [ ⟨``balanced_append, .backend, s, f, "L9-L116", ["render.RenderingOrder"],
      "Concatenation of well-bracketed command streams is well-bracketed."⟩,
    ⟨``balanced_net_zero, .backend, s, f, "L9-L116", ["render.RenderingOrder"],
      "Well-bracketed streams have zero net save depth."⟩ ]

end SvgSkiaLean.Backend.Commands
