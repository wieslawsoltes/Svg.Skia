import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Svg2/SvgElementHrefExtensions.cs — `href` vs `xlink:href`.
-/

namespace SvgSkiaLean.Src.SvgCustom.Svg2.SvgElementHrefExtensions

/-- Effective href with SVG 2 preference: plain `href` wins over `xlink:href`; legacy mode reverses. -/
def effective (preferSvg2 : Bool) (href xlink : Option String) : Option String :=
  if preferSvg2 then (href <|> xlink) else (xlink <|> href)

theorem svg2_href_wins (h x : String) : effective true (some h) (some x) = some h := rfl
theorem legacy_xlink_wins (h x : String) : effective false (some h) (some x) = some x := rfl
theorem single_attribute_used (b : Bool) (h : String) : effective b (some h) none = some h ∧ effective b none (some h) = some h := by
  cases b <;> simp [effective]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementHrefExtensions"
  [
    ⟨``svg2_href_wins, .impl, s, "src/Svg.Custom/Svg2/SvgElementHrefExtensions.cs", "L40-L105", ["linking.XLinkHrefAttribute", "attribute.xlink:href"],
      "SVG 2 mode: href takes precedence over xlink:href."⟩,
    ⟨``legacy_xlink_wins, .impl, s, "src/Svg.Custom/Svg2/SvgElementHrefExtensions.cs", "L76-L97", ["linking.XLinkHrefAttribute"],
      "Legacy mode: xlink:href takes precedence."⟩,
    ⟨``single_attribute_used, .impl, s, "src/Svg.Custom/Svg2/SvgElementHrefExtensions.cs", "L40-L105", ["linking.IRIReference"],
      "A lone href or xlink:href is always used."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Svg2.SvgElementHrefExtensions
