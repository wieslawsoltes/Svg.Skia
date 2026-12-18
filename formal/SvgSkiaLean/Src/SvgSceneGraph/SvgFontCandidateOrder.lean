import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.cs — SVG font candidate ordering.

  Candidates are compared by style distance, then weight distance, then registration `Order`
  (`_nextOrder++`, unique per entry). The comparer is a strict total order, so the selected
  font is deterministic.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontCandidateOrder

structure Candidate where
  styleDistance : Nat
  weightDistance : Nat
  order : Nat

/-- `left` sorts before `right`. -/
def Before (a b : Candidate) : Prop :=
  a.styleDistance < b.styleDistance ∨
    (a.styleDistance = b.styleDistance ∧
      (a.weightDistance < b.weightDistance ∨
        (a.weightDistance = b.weightDistance ∧ a.order < b.order)))

theorem before_irrefl (a : Candidate) : ¬ Before a a := by
  unfold Before; omega

theorem before_trans (a b c : Candidate) (h1 : Before a b) (h2 : Before b c) : Before a c := by
  unfold Before at *; omega

theorem before_asymm (a b : Candidate) (h : Before a b) : ¬ Before b a := by
  unfold Before at *; omega

/-- Unique registration order makes the comparer total: the winner is deterministic. -/
theorem before_total (a b : Candidate) (h : a.order ≠ b.order) : Before a b ∨ Before b a := by
  unfold Before; omega

/-- Style distance dominates weight distance and registration order. -/
theorem style_distance_dominates (a b : Candidate) (h : a.styleDistance < b.styleDistance) :
    Before a b := Or.inl h

/-- With equal style and weight distance the earlier-registered font wins. -/
theorem earlier_font_wins_ties (a b : Candidate) (hs : a.styleDistance = b.styleDistance)
    (hw : a.weightDistance = b.weightDistance) (ho : a.order < b.order) : Before a b :=
  Or.inr ⟨hs, Or.inr ⟨hw, ho⟩⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  [
    ⟨``before_irrefl, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L154-L166", ["fonts.FontDescriptions"],
      "The SVG font candidate order is irreflexive."⟩,
    ⟨``before_trans, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L154-L166", ["fonts.FontDescriptions"],
      "The SVG font candidate order is transitive."⟩,
    ⟨``before_asymm, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L154-L166", ["fonts.FontDescriptions"],
      "The SVG font candidate order is asymmetric."⟩,
    ⟨``before_total, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L154-L166", ["fonts.FontDescriptions"],
      "Unique registration order makes font selection deterministic."⟩,
    ⟨``style_distance_dominates, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L156-L160", ["property.font-style"],
      "Font style match takes precedence."⟩,
    ⟨``earlier_font_wins_ties, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L162-L165", ["property.font-weight"],
      "Ties go to the earlier font."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontCandidateOrder
