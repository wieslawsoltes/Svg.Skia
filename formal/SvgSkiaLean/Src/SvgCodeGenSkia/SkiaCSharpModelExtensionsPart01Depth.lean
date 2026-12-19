import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensionsPart01Depth

/-- Colour filters as seen by `ToSKColorFilter` (presence of the required data only). -/
inductive Filter
  | blendMode
  | colorMatrix (hasMatrix : Bool)
  | luma
  | gamma (srgbToLinear : Bool)
  | table (a r g b : Bool)
  | unknown

inductive Emit | blend | matrix | luma | srgbToLinear | linearToSrgb | table | defaultFilter
  deriving DecidableEq

/-- The factory call emitted for each filter; missing data or an unknown filter emits
    `default(SKColorFilter)`. -/
def emit : Filter → Emit
  | .blendMode => .blend
  | .colorMatrix m => if m then .matrix else .defaultFilter
  | .luma => .luma
  | .gamma toLinear => if toLinear then .srgbToLinear else .linearToSrgb
  | .table a r g b => if a && r && g && b then .table else .defaultFilter
  | .unknown => .defaultFilter

/-- The generated code never calls a factory with missing data: `default(SKColorFilter)` is
    emitted exactly for an unknown filter, a matrix filter without a matrix, or a table filter
    missing any of its four tables. -/
theorem to_sk_color_filter_default_iff (f : Filter) :
    emit f = .defaultFilter ↔
      (f = .unknown ∨ f = .colorMatrix false ∨ ∃ a r g b, f = .table a r g b ∧ (a && r && g && b) = false) := by
  cases f with
  | blendMode => simp [emit]
  | colorMatrix m => cases m <;> simp [emit]
  | luma => simp [emit]
  | gamma t => cases t <;> simp [emit]
  | table a r g b => cases a <;> cases r <;> cases g <;> cases b <;> simp [emit]
  | unknown => simp [emit]

/-- The gamma filter direction is preserved. -/
theorem to_sk_color_filter_gamma (t : Bool) :
    emit (.gamma t) = (if t then .srgbToLinear else .linearToSrgb) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpModelExtensions"
  let f := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part01.cs"
  [ ⟨``to_sk_color_filter_default_iff, .impl, s, f, "L186-L252", [], "Colour-filter code falls back to default exactly when the filter is unknown or lacks its data."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensionsPart01Depth
