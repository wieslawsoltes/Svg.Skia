import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/ICanvasCommandVisitor.cs, Editing/CanvasCommandVisitorExtensions.cs — exhaustive visitor dispatch.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.ICanvasCommandVisitor

/-- The 13 concrete `CanvasCommand` record types. -/
inductive Kind
  | clipPath | clipRect | drawImage | drawPicture | drawPath | drawPositionedTextRun
  | drawTextBlob | drawText | drawTextOnPath | restore | save | saveLayer | setMatrix
  deriving DecidableEq, Repr

def Kind.all : List Kind :=
  [.clipPath, .clipRect, .drawImage, .drawPicture, .drawPath, .drawPositionedTextRun,
   .drawTextBlob, .drawText, .drawTextOnPath, .restore, .save, .saveLayer, .setMatrix]

/-- `ICanvasCommandVisitor.Visit` overload index used by `Accept`. -/
def visitIndex : Kind → Nat
  | .clipPath => 0 | .clipRect => 1 | .drawImage => 2 | .drawPicture => 3 | .drawPath => 4
  | .drawPositionedTextRun => 5 | .drawTextBlob => 6 | .drawText => 7 | .drawTextOnPath => 8
  | .restore => 9 | .save => 10 | .saveLayer => 11 | .setMatrix => 12

theorem visitor_exhaustive : ∀ k : Kind, k ∈ Kind.all := by intro k; cases k <;> decide

theorem visitor_dispatch_injective : ∀ a b : Kind, visitIndex a = visitIndex b → a = b := by
  intro a b; cases a <;> cases b <;> decide

theorem visitor_overload_count : Kind.all.length = 13 ∧ (Kind.all.map visitIndex).Nodup := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/ICanvasCommandVisitor"
  [
    ⟨``visitor_exhaustive, .impl, s, "src/ShimSkiaSharp/ICanvasCommandVisitor.cs", "L5-L22", ["render.RenderingModel"],
      "Visitor covers every CanvasCommand type."⟩,
    ⟨``visitor_dispatch_injective, .impl, s, "src/ShimSkiaSharp/Editing/CanvasCommandVisitorExtensions.cs", "L9-L66", [],
      "Accept dispatches each command type to a distinct Visit overload."⟩,
    ⟨``visitor_overload_count, .impl, s, "src/ShimSkiaSharp/ICanvasCommandVisitor.cs", "L5-L22", [],
      "Exactly 13 distinct Visit overloads."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.ICanvasCommandVisitor
