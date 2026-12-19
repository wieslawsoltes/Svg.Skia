import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — `GetDimensions(SvgFragment, viewport)`

  SVG 1.1 §7.12 (intrinsic sizing): the intrinsic width/height of SVG content come from the
  outermost `svg`'s `width`/`height`; an unspecified one is `100%`; the intrinsic aspect ratio
  follows from absolute width/height, else from the `viewBox`.

  For a document, `GetDimensions` resolves a percentage width/height against the viewport, or —
  without one — against the `viewBox` (`percentViewport = viewBox`), and an absolute length to its
  device value; the result is rounded to whole pixels (`Math.Round`). `SvgFragment.Width/Height`
  default to `100%`.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceDimensions

/-- A `width`/`height` value: absolute device length, or a percentage. -/
inductive Len | abs (v : Rat) | pct (p : Rat)

/-- The default for an unspecified `width`/`height` (`SvgFragment`): `100%`. -/
def orDefault : Option Len → Len
  | some l => l
  | none => .pct 100

/-- One axis of `GetDimensions` for a document (`ref` = viewport or viewBox extent), before
    `Math.Round`. -/
def resolve (ref : Rat) : Len → Rat
  | .abs v => v
  | .pct p => ref * (p * (1 / 100))

/-- Explicit absolute `width`/`height` give the intrinsic size. -/
theorem absolute_size_used (w h rw rh : Rat) :
    (resolve rw (orDefault (some (.abs w))), resolve rh (orDefault (some (.abs h)))) = (w, h) := rfl

/-- An unspecified `width`/`height` is `100%` of the reference box. -/
theorem missing_is_hundred_percent (rw : Rat) : resolve rw (orDefault none) = rw := by
  simp [resolve, orDefault]; grind

/-- Without absolute sizes and without a viewport, the size — hence the aspect ratio — is that of
    the `viewBox`. -/
theorem viewbox_aspect_ratio (vw vh : Rat) :
    resolve vw (orDefault none) * vh = resolve vh (orDefault none) * vw := by
  simp [resolve, orDefault]; grind

/-- With absolute width and height the aspect ratio is `width : height`. -/
theorem absolute_aspect_ratio (w h rw rh : Rat) :
    resolve rw (.abs w) * h = resolve rh (.abs h) * w := by
  simp [resolve]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  [ ⟨``absolute_size_used, .impl, s, "src/Svg.Model/Services/SvgService.Part02.cs", "L152-L211", ["coords.IntrinsicSizing#1"],
      "The intrinsic size comes from the width and height attributes."⟩,
    ⟨``missing_is_hundred_percent, .impl, s, "src/Svg.Model/Services/SvgService.Part02.cs", "L152-L211", ["coords.IntrinsicSizing#2"],
      "An unspecified width/height is 100%."⟩,
    ⟨``viewbox_aspect_ratio, .impl, s, "src/Svg.Model/Services/SvgService.Part02.cs", "L160-L196", ["coords.IntrinsicSizing#3", "struct.ImageElement#1"],
      "Without absolute sizes the intrinsic aspect ratio is the viewBox's."⟩,
    ⟨``absolute_aspect_ratio, .impl, s, "src/Svg.Model/Services/SvgService.Part02.cs", "L180-L196", ["coords.IntrinsicSizing#3"],
      "With absolute sizes the intrinsic aspect ratio is width:height."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceDimensions
