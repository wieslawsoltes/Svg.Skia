import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.7.4 Relationship with bidirectionality

  * the Unicode bidirectional algorithm is applied independently inside each block (text
    chunk): reordering only permutes characters within their own chunk;
  * an element that does not start a new text chunk changes the embedding direction only with
    `unicode-bidi: embed | bidi-override`; with `normal` its `direction` has no effect.
-/

namespace SvgSkiaLean.Spec.Text.RelationshipWithBiDirectionality

/-- Visual order: each chunk reordered on its own. -/
def visualOrder {α : Type} (reorder : List α → List α) (chunks : List (List α)) : List (List α) :=
  chunks.map reorder

theorem bidi_within_chunks {α : Type} (reorder : List α → List α)
    (hperm : ∀ l, (reorder l).Perm l) (chunks : List (List α)) :
    (visualOrder reorder chunks).length = chunks.length ∧
    ∀ i (h1 : i < (visualOrder reorder chunks).length) (h2 : i < chunks.length),
      ((visualOrder reorder chunks)[i]'h1).Perm (chunks[i]'h2) := by
  refine ⟨by simp [visualOrder], fun i h1 h2 => ?_⟩
  simp only [visualOrder, List.getElem_map]
  exact hperm _

inductive UnicodeBidi | normal | embed | bidiOverride
  deriving DecidableEq, Repr

inductive Direction | ltr | rtl
  deriving DecidableEq, Repr

/-- Embedding direction in effect for an element's characters. -/
def effectiveDirection (startsChunk : Bool) (ub : UnicodeBidi) (inherited own : Direction) :
    Direction :=
  if startsChunk || ub != .normal then own else inherited

theorem direction_needs_embedding (inherited own : Direction) :
    effectiveDirection false .normal inherited own = inherited ∧
    effectiveDirection false .embed inherited own = own ∧
    effectiveDirection false .bidiOverride inherited own = own ∧
    effectiveDirection true .normal inherited own = own := by
  simp [effectiveDirection]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#RelationshipWithBiDirectionality"
  [ ⟨``bidi_within_chunks, .spec, s, a, "-", ["text.RelationshipWithBiDirectionality#1"],
      "The bidi algorithm reorders characters only within their own text chunk."⟩,
    ⟨``direction_needs_embedding, .spec, s, a, "-",
      ["text.RelationshipWithBiDirectionality#2", "property.unicode-bidi"],
      "Inside a chunk, direction takes effect only with unicode-bidi embed/bidi-override."⟩ ]

end SvgSkiaLean.Spec.Text.RelationshipWithBiDirectionality
