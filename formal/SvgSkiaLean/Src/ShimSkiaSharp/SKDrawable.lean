import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKDrawable.cs — `Snapshot` records `OnDraw` into a picture.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKDrawable

/-- Snapshot = run the draw callback on a fresh recorder; the picture holds exactly the recorded
    commands, and the default `OnGetBounds` is `SKRect.Empty`. -/
def snapshot {α : Type} (onDraw : List α → List α) : List α := onDraw []

theorem snapshot_default_empty {α : Type} : snapshot (α := α) id = [] := rfl

theorem snapshot_records_on_draw {α : Type} (cmds : List α) : snapshot (fun l => l ++ cmds) = cmds := by
  simp [snapshot]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKDrawable"
  [
    ⟨``snapshot_default_empty, .impl, s, "src/ShimSkiaSharp/SKDrawable.cs", "L9-L25", [],
      "Default OnDraw snapshots an empty picture."⟩,
    ⟨``snapshot_records_on_draw, .impl, s, "src/ShimSkiaSharp/SKDrawable.cs", "L9-L25", [],
      "Snapshot captures exactly the commands drawn by OnDraw."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKDrawable
