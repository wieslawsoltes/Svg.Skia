import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §20.7 `hkern` / `vkern`: required attributes

  A kerning pair applies only when both sides are specified (`u1` or `g1`, and `u2` or `g2`)
  and match; `k` is required, and an absent `k` contributes no adjustment. Mirrors Svg.Skia's
  `SvgKernRule.MatchesSide` (src/Svg.SceneGraph/SvgFontTextRenderer.cs): a side with neither a
  glyph-name nor a unicode matcher never matches.
-/

namespace SvgSkiaLean.Spec.Fonts.KernElements

def sideMatches {α : Type} (glyphM unicodeM : Option (α → Bool)) (x : α) : Bool :=
  match glyphM, unicodeM with
  | none, none => false
  | g, u => (g.map (· x)).getD false || (u.map (· x)).getD false

/-- Advance reduction of a pair `(a, b)` for kern rule sides `(g1, u1)`, `(g2, u2)` and `k`. -/
def kernAdjust {α : Type} (g1 u1 g2 u2 : Option (α → Bool)) (k : Option Rat) (a b : α) : Rat :=
  if sideMatches g1 u1 a && sideMatches g2 u2 b then k.getD 0 else 0

theorem kern_required_attributes {α : Type} (m : α → Bool) (a b : α) (k : Rat)
    (ha : m a = true) (hb : m b = true) :
    kernAdjust (some m) none none (some m) (some k) a b = k ∧
    kernAdjust none none none (some m) (some k) a b = 0 ∧
    kernAdjust (some m) none none none (some k) a b = 0 ∧
    kernAdjust (some m) none (some m) none none a b = 0 := by
  simp [kernAdjust, sideMatches, ha, hb]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``kern_required_attributes, .spec, "Spec/Fonts", "spec:fonts.html#KernElements", "-",
      ["fonts.KernElements#1", "fonts.KernElements#2", "element.hkern"],
      "A kern pair needs both sides (u1/g1 and u2/g2) and k; otherwise it has no effect."⟩ ]

end SvgSkiaLean.Spec.Fonts.KernElements
