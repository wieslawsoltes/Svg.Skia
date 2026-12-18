import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.cs — `SvgKernRule`: side matching and lookup

  SVG 1.1 §20.7: an `hkern`/`vkern` needs at least one of `u1`/`g1` and at least one of
  `u2`/`g2`. `SvgKernRule.MatchesSide` returns `false` for a side with neither a glyph-name nor a
  unicode matcher, so such a rule never applies; `GetKerning` returns the `k` of the first rule
  matching both sides, `0` when none does.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontKernRules

/-- A side of a kern rule: optional glyph-name and unicode matchers (as predicates). -/
structure Side (G : Type) where
  glyph : Option (G → Bool)
  unicode : Option (G → Bool)

/-- `MatchesSide`. -/
def matchesSide {G : Type} (s : Side G) (g : G) : Bool :=
  match s.glyph, s.unicode with
  | none, none => false
  | gm, um => (gm.map (· g)).getD false || (um.map (· g)).getD false

structure Rule (G : Type) where
  left : Side G
  right : Side G
  k : Rat

def Rule.matches {G : Type} (r : Rule G) (a b : G) : Bool := matchesSide r.left a && matchesSide r.right b

/-- `GetKerning`. -/
def kerning {G : Type} : List (Rule G) → G → G → Rat
  | [], _, _ => 0
  | r :: rs, a, b => if r.matches a b then r.k else kerning rs a b

/-- A side without `u`/`g` never matches. -/
theorem empty_side_never_matches {G : Type} (g : G) : matchesSide ⟨none, none⟩ g = false := rfl

/-- A rule missing both `u1` and `g1` (or both `u2` and `g2`) never applies. -/
theorem incomplete_rule_never_applies {G : Type} (r : Rule G) (a b : G)
    (h : (r.left.glyph = none ∧ r.left.unicode = none) ∨ (r.right.glyph = none ∧ r.right.unicode = none)) :
    r.matches a b = false := by
  rcases h with ⟨h1, h2⟩ | ⟨h1, h2⟩ <;> simp [Rule.matches, matchesSide, h1, h2]

/-- Hence an incomplete rule can be dropped from the table without changing any kerning. -/
theorem incomplete_rule_ignored {G : Type} (r : Rule G) (rs : List (Rule G)) (a b : G)
    (h : (r.left.glyph = none ∧ r.left.unicode = none) ∨ (r.right.glyph = none ∧ r.right.unicode = none)) :
    kerning (r :: rs) a b = kerning rs a b := by
  simp [kerning, incomplete_rule_never_applies r a b h]

/-- No matching rule means no adjustment. -/
theorem no_rule_no_kerning {G : Type} (a b : G) : kerning ([] : List (Rule G)) a b = 0 := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  [ ⟨``empty_side_never_matches, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs", "L396-L411", ["fonts.KernElements#2"],
      "A kern side with neither u nor g never matches."⟩,
    ⟨``incomplete_rule_never_applies, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs", "L391-L411", ["fonts.KernElements#2", "element.hkern"],
      "A kern rule missing u1/g1 or u2/g2 never applies."⟩,
    ⟨``incomplete_rule_ignored, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs", "L420-L431", ["fonts.KernElements#2"],
      "Incomplete kern rules are ignored by GetKerning."⟩,
    ⟨``no_rule_no_kerning, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs", "L420-L431", ["fonts.KernElements"],
      "Without a matching kern rule there is no adjustment."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontKernRules
