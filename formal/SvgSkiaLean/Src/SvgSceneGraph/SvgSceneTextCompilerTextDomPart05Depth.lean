import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part05.cs — quantified laws

  Paragraph separators, char-offset lookup and text DOM cluster bounds.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomPart05Depth

/-- `HasPlainTextParagraphSeparator`. -/
def hasParagraphSeparator (text : List Char) : Bool := text.contains '\n' || text.contains '\r'

theorem has_paragraph_separator_iff (pre post : List Char) (text : List Char) :
    (hasParagraphSeparator text = true ↔ '\n' ∈ text ∨ '\r' ∈ text) ∧
    hasParagraphSeparator (pre ++ '\r' :: post) = true := by
  constructor
  · simp [hasParagraphSeparator]
  · simp [hasParagraphSeparator]

/-- `GetCodepointIndexFromCharOffset`: search all offsets except the trailing end sentinel. -/
def indexFromCharOffset (offsets : List Int) (c : Int) : Int :=
  match offsets.dropLast.findIdx? (· == c) with
  | some i => i
  | none => -1

/-- A found index points at a non-sentinel offset equal to the character offset; the end
    sentinel alone is never matched. -/
theorem index_from_char_offset_sound (offsets : List Int) (c : Int) :
    (∀ i : Nat, indexFromCharOffset offsets c = i → i + 1 < offsets.length ∧ offsets[i]? = some c) ∧
    (indexFromCharOffset offsets c = -1 ↔ c ∉ offsets.dropLast) := by
  unfold indexFromCharOffset
  constructor
  · intro i h
    split at h
    · rename_i j hj
      have hij : j = i := by omega
      subst hij
      obtain ⟨hlt, hv, _⟩ := List.findIdx?_eq_some_iff_getElem.mp hj
      simp only [List.length_dropLast] at hlt
      refine ⟨by omega, ?_⟩
      simp only [beq_iff_eq] at hv
      rw [List.getElem_dropLast] at hv
      simp [List.getElem?_eq_getElem (by omega : j < offsets.length), hv]
    · omega
  · split
    · rename_i j hj
      obtain ⟨hlt, hv, _⟩ := List.findIdx?_eq_some_iff_getElem.mp hj
      simp only [beq_iff_eq] at hv
      constructor
      · intro h; omega
      · intro h; exact absurd (hv ▸ List.getElem_mem hlt) h
    · rename_i hj
      constructor
      · intro _ hm
        rw [List.findIdx?_eq_none_iff] at hj
        have := hj c hm
        simp at this
      · intro _; rfl

/-- The three measuring paths of `TryMeasureTextDomClusterBounds`. -/
inductive Path | svgFont (empty : Bool) (adv : Int) | glyph (adv : Int) | metrics (adv : Int)

def Path.adv : Path → Int | .svgFont _ a | .glyph a | .metrics a => a

inductive HitBox | advanceBox | glyphBounds
  deriving DecidableEq

/-- Pre-transform hit extent and the advance; the measurement always succeeds. -/
def clusterHit (whitespaceOnly : Bool) (p : Path) (scale : Int) : HitBox × Int :=
  match p with
  | .svgFont empty a => (if whitespaceOnly || empty then .advanceBox else .glyphBounds, a * scale)
  | .glyph a => (if whitespaceOnly then .advanceBox else .glyphBounds, a * scale)
  | .metrics a => (.glyphBounds, a * scale)

/-- The advance is always the path's advance scaled horizontally; whitespace-only text hit-tests
    with its advance box whenever glyph geometry exists, and visible glyphs with their bounds. -/
theorem cluster_hit_extent (ws : Bool) (p : Path) (scale : Int) :
    (clusterHit ws p scale).2 = p.adv * scale ∧
    (ws = true → ∀ e a, (p = .svgFont e a ∨ p = .glyph a) → (clusterHit ws p scale).1 = .advanceBox) ∧
    (ws = false → ∀ a, p = .glyph a → (clusterHit ws p scale).1 = .glyphBounds) := by
  refine ⟨by cases p <;> rfl, ?_, ?_⟩
  · rintro rfl e a (rfl | rfl) <;> simp [clusterHit]
  · rintro rfl a rfl; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part05"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part05.cs"
  [ ⟨``has_paragraph_separator_iff, .impl, s, f, "L133-L136", [], "Plain text has a paragraph separator when it contains a line feed or carriage return."⟩,
    ⟨``index_from_char_offset_sound, .impl, s, f, "L471-L482", [], "Char-offset lookup finds a matching non-sentinel offset or returns -1."⟩,
    ⟨``cluster_hit_extent, .impl, s, f, "L524-L582", [], "Cluster advances scale horizontally; whitespace hit-tests with its advance box."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomPart05Depth
