import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityStyleTokenScan
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLinkedStylesheets

/-!
  # src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs — general laws of the compatibility loader

  Quantified companions of the style-source token scan and the linked style sheet models:
  * case-insensitive prefix and suffix tests accept every exact prefix and suffix, and only fit
    tokens that fit the input;
  * the span scan finds every exact occurrence of a style-source token, the stream scan finds every
    token inside a chunk, and the carried tail is a suffix of what was read, at most 15 bytes long;
  * attribute lookups return a stored value under a case-insensitively equal name, the exact
    attribute wins, and a `rel` list containing `alternate` is never a style sheet;
  * pseudo-attribute parsing adds at most one attribute per step, whitespace skipping stops at a
    non-blank character, and aggregated text needs at least one content node.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLoaderGeneral

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityStyleTokenScan
open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLinkedStylesheets
  (Str lower blank skipWs setCI lookupCI parsePseudo isCssType wsTokens containsStylesheetRel attributeCI
   ElementKind isStyleSheetElement aggregate)

/-! ## Case-insensitive token tests -/

theorem to_lower_ascii_non_upper (c : Char) (h : ¬ ('A' ≤ c ∧ c ≤ 'Z')) : toLowerAscii c = c := by
  simp [toLowerAscii, h]

theorem starts_with_ci_length (v tok : Bytes) (h : startsWithCI v tok = true) : tok.length ≤ v.length := by
  simp only [startsWithCI, Bool.and_eq_true, decide_eq_true_eq] at h
  exact h.1

theorem starts_with_ci_prefix (v tok : Bytes) (h : List.IsPrefix tok v) : startsWithCI v tok = true := by
  have hl := h.length_le
  have ht : v.take tok.length = tok := (List.prefix_iff_eq_take.mp h).symm
  simp [startsWithCI, hl, ht]

theorem ends_with_ci_suffix (v tok : Bytes) (h : List.IsSuffix tok v) : endsWithCI v tok = true := by
  have hl := h.length_le
  have hd : v.drop (v.length - tok.length) = tok := (List.suffix_iff_eq_drop.mp h).symm
  simp only [endsWithCI, hl, decide_true, Bool.true_and, hd]
  exact starts_with_ci_prefix tok tok (List.prefix_refl _)

theorem starts_at_in_bounds (s : Bytes) (i : Nat) (tok : Bytes) (h : startsAt s i tok = true) :
    i + tok.length ≤ s.length ∨ tok = [] := by
  have := starts_with_ci_length _ _ h
  simp only [List.length_drop] at this
  rcases Nat.eq_zero_or_pos tok.length with h0 | h0
  · exact Or.inr (List.eq_nil_of_length_eq_zero h0)
  · exact Or.inl (by omega)

/-! ## Style source scans -/

theorem tokens_nonempty : ∀ t ∈ tokens, t ≠ [] := by decide

/-- The span scan finds every exact occurrence of a style-source token. -/
theorem span_contains_of_token (a tok b : Bytes) (ht : tok ∈ tokens) : spanContains (a ++ tok ++ b) = true := by
  have hne := tokens_nonempty tok ht
  simp only [spanContains, List.any_eq_true, List.mem_range]
  refine ⟨a.length, ?_, tok, ht, ?_⟩
  · have : 0 < tok.length := List.length_pos_iff.mpr hne
    simp; omega
  · simp only [startsAt, List.append_assoc, List.drop_left]
    exact starts_with_ci_prefix _ _ (List.prefix_append _ _)

/-- The stream scan finds every token that lies inside one chunk. -/
theorem stream_contains_of_chunk (tail : Bytes) (chunks : List Bytes) (c : Bytes) (hc : c ∈ chunks)
    (h : spanContains c = true) : streamContains tail chunks = true := by
  induction chunks generalizing tail with
  | nil => simp at hc
  | cons x xs ih =>
    simp only [streamContains, Bool.or_eq_true]
    rcases List.mem_cons.mp hc with rfl | hm
    · exact Or.inl (Or.inr h)
    · exact Or.inr (ih _ hm)

/-- The carried tail never exceeds 15 bytes. -/
theorem update_tail_length (span tail : Bytes) (h : tail.length ≤ 15) : (updateTail span tail).length ≤ 15 := by
  unfold updateTail
  split
  · simp; omega
  · split
    · simp; omega
    · simp; omega

/-- The carried tail is the end of what has been read. -/
theorem update_tail_suffix (span tail : Bytes) : List.IsSuffix (updateTail span tail) (tail ++ span) := by
  unfold updateTail
  split
  · exact (List.drop_suffix _ _).trans (List.suffix_append _ _)
  · split
    · exact List.suffix_refl _
    · exact ⟨tail.take (tail.length - (15 - span.length)), by rw [← List.append_assoc, List.take_append_drop]⟩

theorem boundary_token_empty_tail (head tok : Bytes) : boundaryToken [] head tok = false := by
  simp [boundaryToken]

theorem boundary_contains_empty_tail (head : Bytes) : boundaryContains [] head = false := by
  simp [boundaryContains, boundary_token_empty_tail]

/-! ## Attributes and links -/

theorem lookup_ci_sound (acc : List (Str × Str)) (n v : Str) (h : lookupCI acc n = some v) :
    ∃ k, (k, v) ∈ acc ∧ lower k = lower n := by
  simp only [lookupCI, Option.map_eq_some_iff] at h
  obtain ⟨⟨k, w⟩, hf, rfl⟩ := h
  have hm := List.mem_of_find?_eq_some hf
  have hp := List.find?_some hf
  simp only [beq_iff_eq] at hp
  exact ⟨k, hm, hp⟩

theorem attribute_ci_exact (v : Str) (custom : List (Str × Str)) (n : Str) : attributeCI (some v) custom n = some v := rfl

theorem attribute_ci_sound (custom : List (Str × Str)) (n v : Str) (h : attributeCI none custom n = some v) :
    ∃ k, (k, v) ∈ custom ∧ lower k = lower n :=
  lookup_ci_sound custom n v h

/-- A `rel` list is a style sheet exactly when it lists `stylesheet` and not `alternate`. -/
theorem stylesheet_rel_iff (r : Str) :
    containsStylesheetRel r = true ↔
      (∃ t ∈ wsTokens r, lower t = "stylesheet".toList) ∧ ¬ ∃ t ∈ wsTokens r, lower t = "alternate".toList := by
  simp [containsStylesheetRel]

theorem css_type_blank (t : Str) (h : blank t = true) : isCssType t = true := by
  simp [isCssType, h]

theorem style_sheet_element_other (n : Str) : isStyleSheetElement .other n = false := rfl

theorem style_sheet_element_svg_iff (n : Str) : isStyleSheetElement .svgStyle n = true ↔ n = "style".toList := by
  simp [isStyleSheetElement]

/-! ## Pseudo-attributes, whitespace and text -/

theorem set_ci_length (acc : List (Str × Str)) (n v : Str) : (setCI acc n v).length ≤ acc.length + 1 := by
  unfold setCI; split <;> simp

/-- Each parsing step adds at most one pseudo-attribute. -/
theorem parse_pseudo_length (f : Nat) (s : Str) (acc : List (Str × Str)) :
    (parsePseudo f s acc).length ≤ acc.length + f := by
  induction f generalizing s acc with
  | zero => simp [parsePseudo]
  | succ k ih =>
    simp only [parsePseudo]
    repeat' split
    all_goals first
      | omega
      | (refine Nat.le_trans (ih _ _) ?_
         exact Nat.le_trans (Nat.add_le_add_right (set_ci_length _ _ _) k) (by omega))
      | exact Nat.le_trans (ih _ acc) (by omega)

theorem skip_ws_head (s : Str) (c : Char) (h : (skipWs s).head? = some c) : c.isWhitespace = false := by
  induction s with
  | nil => simp [skipWs] at h
  | cons x xs ih =>
    simp only [skipWs, List.dropWhile_cons] at h
    split at h
    · exact ih h
    · rename_i hx
      simp at h; subst h; simpa using hx

/-- Aggregated text needs at least one content node. -/
theorem aggregate_none_without_content (nodes : List (Bool × Str)) (h : ∀ n ∈ nodes, n.1 = false) :
    aggregate nodes = none := by
  unfold aggregate
  split
  · rfl
  · rename_i isContent c
    have := h (isContent, c) List.mem_cons_self
    simp_all
  · split
    · rename_i hany
      obtain ⟨n, hn, h1⟩ := List.any_eq_true.mp hany
      simp_all
    · rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocumentCompatibilityLoader"
  let f := "src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs"
  let se := ["styling.StyleElement"]
  let ext := ["styling.ReferencingExternalStyleSheets"]
  [ ⟨``stream_contains_of_chunk, .impl, s, f, "L253-L279", se, "The stream scan finds every token inside a chunk."⟩,
    ⟨``boundary_contains_empty_tail, .impl, s, f, "L281-L286", se, "Nothing straddles an empty tail."⟩,
    ⟨``update_tail_length, .impl, s, f, "L288-L311", [], "The carried tail never exceeds 15 bytes."⟩,
    ⟨``update_tail_suffix, .impl, s, f, "L288-L311", [], "The carried tail is the end of what was read."⟩,
    ⟨``boundary_token_empty_tail, .impl, s, f, "L313-L332", [], "A token cannot straddle an empty tail."⟩,
    ⟨``span_contains_of_token, .impl, s, f, "L334-L365", se, "The span scan finds every exact token occurrence."⟩,
    ⟨``starts_at_in_bounds, .impl, s, f, "L367-L371", [], "A token found at an offset fits the input."⟩,
    ⟨``starts_with_ci_prefix, .impl, s, f, "L373-L384", [], "Every exact prefix matches case-insensitively."⟩,
    ⟨``starts_with_ci_length, .impl, s, f, "L373-L384", [], "A matched prefix is no longer than the input."⟩,
    ⟨``ends_with_ci_suffix, .impl, s, f, "L386-L390", [], "Every exact suffix matches case-insensitively."⟩,
    ⟨``to_lower_ascii_non_upper, .impl, s, f, "L392-L397", [], "Only ASCII upper-case letters are lowered."⟩,
    ⟨``style_sheet_element_svg_iff, .impl, s, f, "L586-L596", se, "SVG style elements are exactly named style."⟩,
    ⟨``style_sheet_element_other, .impl, s, f, "L586-L596", se, "Other elements are never style sheets."⟩,
    ⟨``attribute_ci_exact, .impl, s, f, "L659-L678", [], "The exact attribute wins."⟩,
    ⟨``attribute_ci_sound, .impl, s, f, "L659-L678", [], "Custom attributes match case-insensitively."⟩,
    ⟨``lookup_ci_sound, .impl, s, f, "L659-L678", [], "Lookups return a stored value under an equal name."⟩,
    ⟨``stylesheet_rel_iff, .impl, s, f, "L680-L697", ext, "A rel list is a style sheet exactly with stylesheet and without alternate."⟩,
    ⟨``css_type_blank, .impl, s, f, "L699-L703", ext, "A missing type is CSS."⟩,
    ⟨``parse_pseudo_length, .impl, s, f, "L705-L757", ext, "Each parsing step adds at most one pseudo-attribute."⟩,
    ⟨``skip_ws_head, .impl, s, f, "L759-L765", [], "Whitespace skipping stops at a non-blank character."⟩,
    ⟨``aggregate_none_without_content, .impl, s, f, "L772-L837", ["text.WhiteSpace"], "Aggregated text needs a content node."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLoaderGeneral
