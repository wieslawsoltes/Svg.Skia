import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.ShimSkiaSharp.SKFontStyleWeight

/-!
  # src/ShimSkiaSharp/SKTypeface.cs — font-style request record.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKTypeface

open SvgSkiaLean.Src.ShimSkiaSharp.SKFontStyleWeight

/-- CSS numeric weights map onto `SKFontStyleWeight` discriminants 0..1000 in steps of 100. -/
theorem weight_values_are_css_hundreds :
    SKFontStyleWeight.allMembers.map SKFontStyleWeight.discr = [0, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000] := by
  decide

theorem normal_bold_css (w : SKFontStyleWeight) :
    (w = .normal → w.discr = 400) ∧ (w = .bold → w.discr = 700) := by
  constructor <;> intro h <;> subst h <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKTypeface"
  [
    ⟨``weight_values_are_css_hundreds, .impl, s, "src/ShimSkiaSharp/SKTypeface.cs", "L9-L31", ["fonts.FontFaceElementFontWeightAttribute", "property.font-weight"],
      "Typeface weights use the CSS 100..900 scale (plus 0/1000)."⟩,
    ⟨``normal_bold_css, .impl, s, "src/ShimSkiaSharp/SKTypeface.cs", "L9-L31", ["property.font-weight"],
      "normal=400 and bold=700 as in CSS."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKTypeface
