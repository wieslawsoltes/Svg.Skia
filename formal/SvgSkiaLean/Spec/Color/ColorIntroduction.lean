import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §12.1 Colour: ICC colours and their sRGB fallback

  A paint `#rrggbb icc-color(name, c...)` uses the ICC colour only when the user agent
  supports ICC colour and the profile is available; otherwise the sRGB fallback must be used.
  Svg.Skia does not implement ICC colour, so it always uses the fallback
  (`SvgPaintServerFactory.TryGetLegacyIccColorFallback`).
-/

namespace SvgSkiaLean.Spec.Color.ColorIntroduction

def resolveIccPaint {C : Type} (supportsIcc : Bool) (iccColor : Option C) (fallback : C) : C :=
  if supportsIcc then iccColor.getD fallback else fallback

theorem icc_fallback_rules {C : Type} (icc fallback : C) :
    resolveIccPaint true (some icc) fallback = icc ∧ resolveIccPaint true none fallback = fallback ∧
    resolveIccPaint false (some icc) fallback = fallback := by
  simp [resolveIccPaint]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``icc_fallback_rules, .spec, "Spec/Color", "spec:color.html#ColorIntroduction", "-",
      ["color.ColorIntroduction#2", "property.fill"],
      "ICC colours take precedence only when supported; otherwise the sRGB fallback is used."⟩ ]

end SvgSkiaLean.Spec.Color.ColorIntroduction
