import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSpacingPredicates

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs — spacing predicates, general theorems

  `SvgSceneTextCompilerSpacingPredicates.lean` models the per-glyph and spacing predicates with
  worked examples. These theorems characterise them for every input:

  * `HasSpacingAdjustment` holds exactly for a set, non-zero length or percentage, and
    `HasSpacingAdjustments` exactly when letter- or word-spacing has one;
  * `HasPerGlyphLayoutAdjustments` holds exactly when one of its five triggers does;
  * `HasInheritedRotateValues` holds exactly when some ancestor has a non-blank `rotate`;
  * `SuppressesLetterSpacingForRun` holds exactly for runs whose non-white-space code points
    include a cursive one and no non-cursive one that supports letter-spacing;
  * the emoji/cursive scans hold exactly when some scalar matches, and `IsWhitespaceCodepoint`
    tests exactly the first character;
  * `HasPositionedDescendantTextChunk` holds exactly when some child is positioned.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSpacingGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSpacingPredicates

/-- `HasSpacingAdjustment` holds exactly for a set, non-zero value. -/
theorem has_spacing_iff (s : Spacing) :
    hasSpacing s = true ↔ ∃ v, v ≠ 0 ∧ (s = .length v ∨ s = .percent v) := by
  cases s with
  | none => simp [hasSpacing]
  | empty => simp [hasSpacing]
  | length v => simp [hasSpacing]
  | percent v => simp [hasSpacing]

/-- `HasSpacingAdjustments` holds exactly when letter- or word-spacing has an adjustment. -/
theorem has_spacings_iff (l w : Spacing) :
    hasSpacings l w = true ↔ hasSpacing l = true ∨ hasSpacing w = true := by
  simp [hasSpacings]

/-- `HasPerGlyphLayoutAdjustments` holds exactly when one of its triggers does. -/
theorem per_glyph_iff (a b c d e : Bool) :
    perGlyph a b c d e = true ↔ a = true ∨ b = true ∨ c = true ∨ d = true ∨ e = true := by
  simp [perGlyph, or_assoc]

/-- `HasInheritedRotateValues` holds exactly when some ancestor has a non-blank `rotate`. -/
theorem inherited_rotate_iff (ancestors : List (Option String)) :
    inheritedRotate ancestors = true ↔
      ∃ s, some s ∈ ancestors ∧ s.toList.all Char.isWhitespace = false := by
  unfold inheritedRotate
  simp only [List.any_eq_true]
  constructor
  · rintro ⟨r, hr, h⟩
    cases r with
    | none => simp at h
    | some s => exact ⟨s, hr, by simpa using h⟩
  · rintro ⟨s, hs, h⟩
    exact ⟨some s, hs, by simp [h]⟩

/-- `SuppressesLetterSpacingForRun`: suppressed exactly when, among non-white-space code points,
  some is cursive and none is a non-cursive code point that supports letter-spacing. -/
theorem suppresses_iff (cps : List (Bool × Bool × Bool)) :
    suppresses cps = true ↔
      (∃ c ∈ cps, c.1 = false ∧ c.2.1 = true) ∧
      (∀ c ∈ cps, c.1 = false → c.2.1 = false → c.2.2 = false) := by
  unfold suppresses
  simp only [Bool.and_eq_true, Bool.not_eq_true', List.any_eq_true, List.mem_filter,
    List.any_eq_false]
  constructor
  · rintro ⟨⟨c, ⟨hc, h1⟩, h2⟩, h3⟩
    refine ⟨⟨c, hc, by simpa using h1, h2⟩, fun d hd hw hcur => ?_⟩
    have := h3 d ⟨hd, by simp [hw]⟩
    simpa [hcur] using this
  · rintro ⟨⟨c, hc, h1, h2⟩, h3⟩
    refine ⟨⟨c, ⟨hc, by simp [h1]⟩, h2⟩, fun d ⟨hd, hw⟩ hcur => ?_⟩
    have hw' : d.1 = false := by simpa using hw
    have hc' : d.2.1 = false ∧ d.2.2 = true := by simpa using hcur
    have := h3 d hd hw' hc'.1
    rw [hc'.2] at this
    exact Bool.noConfusion this

/-- A run with a non-cursive code point that supports letter-spacing never suppresses it. -/
theorem suppresses_kept (cps : List (Bool × Bool × Bool)) (c : Bool × Bool × Bool) (hc : c ∈ cps)
    (h : c = (false, false, true)) : suppresses cps = false := by
  cases hs : suppresses cps with
  | false => rfl
  | true =>
    have := ((suppresses_iff cps).mp hs).2 c hc (by rw [h]) (by rw [h])
    rw [h] at this; simp at this

/-- The scalar scans hold exactly when some scalar matches. -/
theorem contains_any_iff (p : Nat → Bool) (ss : List Nat) : containsAny p ss = true ↔ ∃ s ∈ ss, p s = true := by
  simp [containsAny]

/-- `IsWhitespaceCodepoint` tests exactly the first character. -/
theorem ws_codepoint_head (cp : List Char) : isWsCodepoint cp = (cp.head?.map Char.isWhitespace).getD false := by
  cases cp <;> rfl

/-- `HasPositionedDescendantTextChunk` holds exactly when some child has x/y, dx/dy or a positioned
  descendant. -/
theorem positioned_desc_iff (cs : List (Bool × Bool × Bool)) :
    positionedDesc cs = true ↔ ∃ c ∈ cs, c.1 = true ∨ c.2.1 = true ∨ c.2.2 = true := by
  simp [positionedDesc, or_assoc]

/-- `HasOwnTextLengthAdjustment`: a blank `textLength` is no adjustment, whatever its device value. -/
theorem own_text_length_blank (r : String) (d : Rat) (h : r.toList.all Char.isWhitespace = true) :
    ownTextLength (some r) d = none := by
  simp [ownTextLength, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs"
  let sp := ["property.letter-spacing", "property.word-spacing"]
  [ ⟨``positioned_desc_iff, .impl, s, f, "L21-L41", ["attribute.dx", "attribute.x"],
      "A positioned descendant chunk exists exactly when some child is positioned."⟩,
    ⟨``per_glyph_iff, .impl, s, f, "L252-L261", ["attribute.rotate", "attribute.textLength"],
      "Per-glyph layout is needed exactly when rotate, inherited rotate, a shift, spacing or textLength applies."⟩,
    ⟨``inherited_rotate_iff, .impl, s, f, "L263-L275", ["attribute.rotate"],
      "Inherited rotate applies exactly when some ancestor has a non-blank rotate."⟩,
    ⟨``has_spacings_iff, .impl, s, f, "L277-L281", sp, "Spacing applies exactly when letter- or word-spacing is set."⟩,
    ⟨``contains_any_iff, .impl, s, f, "L419-L436", [], "The emoji and cursive scans hold exactly when some scalar matches."⟩,
    ⟨``suppresses_iff, .impl, s, f, "L452-L477", sp,
      "Letter-spacing is suppressed exactly for runs that are cursive apart from white space."⟩,
    ⟨``suppresses_kept, .impl, s, f, "L452-L477", sp,
      "A run with a non-cursive letter that supports spacing keeps letter-spacing."⟩,
    ⟨``own_text_length_blank, .impl, s, f, "L479-L483", ["attribute.textLength"], "A blank textLength is no adjustment."⟩,
    ⟨``has_spacing_iff, .impl, s, f, "L508-L513", sp, "Spacing applies exactly for a set, non-zero value."⟩,
    ⟨``ws_codepoint_head, .impl, s, f, "L539-L542", ["text.WhiteSpace"], "IsWhitespaceCodepoint tests exactly the first character."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSpacingGeneral
