import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.2 Fonts, font tables and baselines: substitution and positioning tables

  A font may supply substitution tables (combining characters into composite glyphs such as
  ligatures) and positioning tables (adjusting glyph positions, e.g. kerning). Substitution
  groups the character sequence into clusters, one per output glyph, without losing or
  reordering characters; positioning only shifts glyph advances.
-/

namespace SvgSkiaLean.Spec.Text.FontsTablesBaselines

/-- Ligature substitution with a pair table: returns the character cluster of each glyph. -/
def ligate (isLig : Char → Char → Bool) : List Char → List (List Char)
  | a :: b :: rest => if isLig a b then [a, b] :: ligate isLig rest else [a] :: ligate isLig (b :: rest)
  | [a] => [[a]]
  | [] => []

theorem ligate_preserves_text (isLig : Char → Char → Bool) : ∀ s : List Char,
    (ligate isLig s).flatten = s ∧ ∀ c ∈ ligate isLig s, c ≠ []
  | [] => by simp [ligate]
  | [a] => by simp [ligate]
  | a :: b :: rest => by
    unfold ligate
    split
    · have ih := ligate_preserves_text isLig rest
      refine ⟨by simp [ih.1], ?_⟩
      intro c hc; rcases List.mem_cons.mp hc with rfl | hc
      · simp
      · exact ih.2 c hc
    · have ih := ligate_preserves_text isLig (b :: rest)
      refine ⟨by simp [ih.1], ?_⟩
      intro c hc; rcases List.mem_cons.mp hc with rfl | hc
      · simp
      · exact ih.2 c hc

/-- Positioning table: per-pair advance adjustment (kerning) applied to glyph advances. -/
def position (kern : Nat → Nat → Int) : List (Nat × Int) → List (Nat × Int)
  | (g, adv) :: (h, adv') :: rest => (g, adv + kern g h) :: position kern ((h, adv') :: rest)
  | gs => gs

theorem positioning_keeps_glyphs (kern : Nat → Nat → Int) : ∀ gs : List (Nat × Int),
    (position kern gs).map (·.1) = gs.map (·.1)
  | (g, a) :: (h, b) :: rest => by
    simp only [position, List.map_cons]
    have := positioning_keeps_glyphs kern ((h, b) :: rest)
    simp only [List.map_cons] at this
    rw [this]
  | [] => rfl
  | [_] => rfl

theorem ligature_example :
    ligate (fun a b => a == 'f' && b == 'i') "office".toList =
      [['o'], ['f'], ['f', 'i'], ['c'], ['e']] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:text.html#FontsTablesBaselines"
  [ ⟨``ligate_preserves_text, .spec, "Spec/Text", a, "-", ["text.FontsTablesBaselines#1"],
      "Substitution tables combine characters into glyph clusters without losing any."⟩,
    ⟨``positioning_keeps_glyphs, .spec, "Spec/Text", a, "-", ["text.FontsTablesBaselines#1"],
      "Positioning tables adjust advances but keep the glyph sequence."⟩,
    ⟨``ligature_example, .spec, "Spec/Text", a, "-", ["text.FontsTablesBaselines#1"],
      "An fi ligature combines two characters into one composite glyph."⟩ ]

end SvgSkiaLean.Spec.Text.FontsTablesBaselines
