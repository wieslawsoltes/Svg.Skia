import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerShapes

/-!
  # src/Svg.SceneGraph/SvgSceneClipCompiler.cs — general laws of clip references and basic shapes

  Quantified companions of `SvgSceneClipCompilerShapes` (SVG 1.1 §14.3, CSS Masking 1 basic shapes):
  * clip references are never empty and never come from `none`/`inherit`;
  * basic-shape values start with a shape function and are never fragment references; raw values
    are present and non-empty; trimming never lengthens a value;
  * range comparisons need matching or sufficient lengths, and shape functions need at least five
    characters;
  * the matching-paren scan returns the index of a `)` inside the scanned text;
  * circles and ellipses need positive radii, `closest-side` never exceeds `farthest-side`, and
    uniform rounded insets always have positive radii.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerShapesGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerShapes

/-! ## References and values -/

theorem reference_uri_sound (v r : List Char) (h : referenceUri v = some r) :
    r ≠ [] ∧ v ≠ "none".toList ∧ v ≠ "inherit".toList := by
  unfold referenceUri at h
  split at h
  · simp at h
  · rename_i hk
    dsimp only at h
    split at h
    · simp at h
    · rename_i hne
      simp only [Option.some.injEq] at h
      subst h
      simp only [Bool.or_eq_true, decide_eq_true_eq, not_or] at hk
      exact ⟨by simpa using hne, hk.1, hk.2⟩

theorem basic_shape_value_sound (s : List Char) (h : basicShapeValue s = true) :
    basicShapeStart (trimmed s) = true ∧ (trimmed s).head? ≠ some '#' := by
  simp only [basicShapeValue, Bool.and_eq_true, Bool.not_eq_true', bne_iff_ne, ne_eq] at h
  exact ⟨h.2, h.1.2⟩

theorem raw_value_sound (v : Option String) (s : String) (h : rawValue v = some s) : v = some s ∧ s ≠ "" := by
  simp only [rawValue, Option.filter_eq_some_iff, Bool.not_eq_true', String.isEmpty_eq_false_iff] at h
  exact h

theorem trimmed_length_le (s : List Char) : (trimmed s).length ≤ s.length := by
  unfold trimmed
  simp only [List.length_reverse]
  exact Nat.le_trans (List.dropWhile_suffix _).length_le (by simpa using (List.dropWhile_suffix _).length_le)

theorem equals_range_length (s e : List Char) (h : equalsRange s e = true) : s.length = e.length := by
  simp only [equalsRange, Bool.and_eq_true, beq_iff_eq] at h
  exact h.1

theorem starts_with_range_length (s e : List Char) (h : startsWithRange s e = true) : e.length ≤ s.length := by
  simp only [startsWithRange, Bool.and_eq_true, decide_eq_true_eq] at h
  exact h.1

/-- Every basic-shape function name with its parenthesis has at least five characters. -/
theorem basic_shape_start_length (s : List Char) (h : basicShapeStart s = true) : 5 ≤ s.length := by
  simp only [basicShapeStart, List.any_eq_true, List.mem_cons, List.not_mem_nil, or_false] at h
  obtain ⟨f, hf, hs⟩ := h
  have := starts_with_range_length _ _ hs
  rcases hf with rfl | rfl | rfl | rfl | rfl <;> simp at this <;> omega

/-! ## Parentheses -/

/-- The matching-paren scan returns the index of a `)` inside the scanned text. -/
theorem match_paren_sound (s : List Char) (d : Nat) (q : Option Char) (i j : Nat) (h : matchParen s d q i = some j) :
    i ≤ j ∧ j < i + s.length ∧ s[j - i]? = some ')' := by
  induction s generalizing d q i with
  | nil => simp [matchParen] at h
  | cons c cs ih =>
    cases q with
    | some q =>
      simp only [matchParen] at h
      split at h
      all_goals
        obtain ⟨h1, h2, h3⟩ := ih _ _ _ h
        refine ⟨by omega, by simp; omega, ?_⟩
        rw [show j - i = (j - (i + 1)) + 1 by omega]
        simpa using h3
    | none =>
      simp only [matchParen] at h
      repeat' split at h
      all_goals first
        | (simp only [Option.some.injEq] at h; subst h; simp_all)
        | (obtain ⟨h1, h2, h3⟩ := ih _ _ _ h
           refine ⟨by omega, by simp; omega, ?_⟩
           rw [show j - i = (j - (i + 1)) + 1 by omega]
           simpa using h3)

/-! ## Shapes -/

theorem oval_ok_iff (rx ry : Rat) : ovalOk rx ry = true ↔ 0 < rx ∧ 0 < ry := by
  simp [ovalOk]

/-- `closest-side` never exceeds `farthest-side` for circles. -/
theorem circle_keyword_order (cx cy l t r b : Rat) :
    circleKeyword false cx cy l t r b ≤ circleKeyword true cx cy l t r b := by
  simp only [circleKeyword, Bool.false_eq_true, ite_false, ite_true]
  simp only [Rat.min_def, Rat.max_def]
  repeat' split
  all_goals grind

/-- Uniform rounded insets always have positive radii. -/
theorem corner_uniform_positive (rs : List Rat) (x y : Rat) (h : cornerShape rs = .uniform x y) : 0 < x ∧ 0 < y := by
  unfold cornerShape at h
  split at h
  · split at h
    · split at h
      · simp at h
      · rename_i hle
        simp only [Corners.uniform.injEq] at h
        obtain ⟨rfl, rfl⟩ := h
        simp only [not_or, Rat.not_le] at hle
        exact hle
    · simp at h
  · simp at h

theorem corner_uniform_of_equal (a b : Rat) (ha : 0 < a) (hb : 0 < b) :
    cornerShape [a, b, a, b, a, b, a, b] = .uniform a b := by
  have h1 : ¬ a ≤ 0 := Rat.not_le.mpr ha
  have h2 : ¬ b ≤ 0 := Rat.not_le.mpr hb
  simp [cornerShape, h1, h2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneClipCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneClipCompiler.cs"
  let r := ["masking.ClippingPaths"]
  [ ⟨``reference_uri_sound, .impl, s, f, "L139-L171", r, "Clip references are non-empty and never none or inherit."⟩,
    ⟨``basic_shape_value_sound, .impl, s, f, "L173-L189", r, "Basic-shape values start with a shape function and are not fragments."⟩,
    ⟨``raw_value_sound, .impl, s, f, "L191-L201", r, "Raw clip-path values are present and non-empty."⟩,
    ⟨``trimmed_length_le, .impl, s, f, "L203-L220", r, "Trimming never lengthens a value."⟩,
    ⟨``basic_shape_start_length, .impl, s, f, "L236-L243", r, "Shape functions need at least five characters."⟩,
    ⟨``equals_range_length, .impl, s, f, "L245-L249", r, "Equal ranges have equal lengths."⟩,
    ⟨``starts_with_range_length, .impl, s, f, "L251-L255", r, "A prefix range fits the value."⟩,
    ⟨``match_paren_sound, .impl, s, f, "L316-L351", r, "The matching parenthesis is a closing parenthesis inside the text."⟩,
    ⟨``oval_ok_iff, .impl, s, f, "L377-L430", r, "Circles need a positive radius."⟩,
    ⟨``circle_keyword_order, .impl, s, f, "L517-L527", r, "closest-side never exceeds farthest-side."⟩,
    ⟨``corner_uniform_positive, .impl, s, f, "L651-L691", r, "Uniform rounded insets have positive radii."⟩,
    ⟨``corner_uniform_of_equal, .impl, s, f, "L651-L691", r, "Equal positive corner radii give a uniform rounded inset."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerShapesGeneral
