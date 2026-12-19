import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PaintingService.cs — font weight, text-anchor

  `ResolveFontWeight` implements CSS Fonts `bolder`/`lighter` with tables over the parent's
  computed weight; `ToTextAlign` maps `text-anchor` with RTL mirroring.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingServiceFonts

def weights : List Nat := [100, 200, 300, 400, 500, 600, 700, 800, 900]

/-- Implementation table for `bolder`. -/
def bolderImpl : Nat → Nat
  | 100 | 200 | 300 => 400
  | 400 | 500 => 700
  | _ => 900

/-- Implementation table for `lighter`. -/
def lighterImpl : Nat → Nat
  | 100 | 200 | 300 | 400 | 500 => 100
  | 600 | 700 => 400
  | _ => 700

/-- CSS Fonts Level 4 §2.2.1 relative weight table. -/
def bolderCss (w : Nat) : Nat := if w < 350 then 400 else if w < 550 then 700 else 900
def lighterCss (w : Nat) : Nat := if w < 550 then 100 else if w < 750 then 400 else 700

theorem bolder_matches_css : ∀ w ∈ weights, bolderImpl w = bolderCss w := by decide
theorem lighter_matches_css : ∀ w ∈ weights, lighterImpl w = lighterCss w := by decide

theorem bolder_monotone_not_lighter : ∀ w ∈ weights, w ≤ bolderImpl w ∨ w = 900 := by decide
theorem lighter_never_heavier : ∀ w ∈ weights, lighterImpl w ≤ w := by decide

inductive Anchor | start | middle | finish
  deriving DecidableEq
inductive Align | left | center | right
  deriving DecidableEq

def toTextAlign : Anchor → Bool → Align
  | .middle, _ => .center
  | .finish, rtl => if rtl then .left else .right
  | .start, rtl => if rtl then .right else .left

/-- `start` and `end` swap under RTL, `middle` is direction independent. -/
theorem text_anchor_rtl_mirror (a : Anchor) :
    toTextAlign a true = (match toTextAlign a false with | .left => .right | .right => .left | .center => .center) := by
  cases a <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService/Fonts"
  [ ⟨``bolder_matches_css, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L366-L389", ["property.font-weight", "property.font-weight"],
      "bolder resolves exactly per the CSS relative-weight table."⟩,
    ⟨``lighter_matches_css, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L390-L407", ["property.font-weight"],
      "lighter resolves exactly per the CSS relative-weight table."⟩,
    ⟨``bolder_monotone_not_lighter, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L366-L389", [], "bolder never decreases weight."⟩,
    ⟨``lighter_never_heavier, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L390-L407", [], "lighter never increases weight."⟩,
    ⟨``text_anchor_rtl_mirror, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L21-L29", ["property.text-anchor", "property.text-anchor"],
      "text-anchor start/end mirror under right-to-left direction."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingServiceFonts
