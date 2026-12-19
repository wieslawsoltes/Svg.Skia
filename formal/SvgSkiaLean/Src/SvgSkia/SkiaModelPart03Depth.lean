import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.Part03.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelPart03Depth

/-- `DisposeCachedTextBlob`: only live blobs are disposed (never twice). -/
def disposes (present alive : Bool) : Bool := present && alive

theorem disposes_spec (p a : Bool) : disposes p a = true ↔ p = true ∧ a = true := by
  cases p <;> cases a <;> decide

/-- Disposing kills the handle, so a second dispose is a no-op. -/
theorem dispose_once (p a : Bool) : disposes p (a && !disposes p a) = false := by
  cases p <;> cases a <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Part03"
  let f := "src/Svg.Skia/SkiaModel.Part03.cs"
  [ ⟨``disposes_spec, .impl, s, f, "L291-L297", [], "Only present blobs with live handles are disposed."⟩,
    ⟨``dispose_once, .impl, s, f, "L291-L297", [], "A cached text blob is never disposed twice."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelPart03Depth
