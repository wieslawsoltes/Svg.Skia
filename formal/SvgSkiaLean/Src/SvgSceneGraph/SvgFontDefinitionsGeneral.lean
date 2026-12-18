import SvgSkiaLean.Src.SvgSceneGraph.SvgFontDefinitions

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs — general laws of SVG font definitions

  Quantified companions of `SvgFontDefinitions` (SVG 1.1 §20):
  * a `U+X??` wildcard token covers exactly `16^k` code points, from `X·16^k` to `X·16^k + 16^k − 1`;
  * a `unicode-range` matcher keeps exactly the parsed tokens and exists only when one parses;
    a code point is supported exactly when it lies in a token, or when there are no tokens;
  * code point counts never exceed the UTF-16 length, never fall below half of it, and equal it for
    text without surrogates;
  * `arabic-form`, `font-style` and `font-variant` parse only their keywords; weights are the number,
    700 for `bold`, else 400;
  * glyph, unicode and kerning matchers need a matcher on each side, and a multi-character unicode
    match is always literal.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontDefinitionsGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgFontDefinitions

/-! ## unicode-range -/

theorem wildcard_range_ordered (p w : Nat) : (wildcardRange p w).1 ≤ (wildcardRange p w).2 := by
  simp [wildcardRange]

/-- A wildcard token covers exactly `16^w` code points. -/
theorem wildcard_range_size (p w : Nat) : (wildcardRange p w).2 + 1 - (wildcardRange p w).1 = 16 ^ w := by
  have : 0 < 16 ^ w := Nat.pow_pos (by decide)
  simp [wildcardRange]; omega

/-- Every completion of the wildcard digits is covered. -/
theorem wildcard_range_covers (p w d : Nat) (h : d < 16 ^ w) : tokenMatches (wildcardRange p w) (p * 16 ^ w + d) = true := by
  simp [tokenMatches, wildcardRange]; omega

theorem token_matches_iff (r : Nat × Nat) (cp : Nat) : tokenMatches r cp = true ↔ r.1 ≤ cp ∧ cp ≤ r.2 := by
  simp [tokenMatches]

theorem matcher_some_iff (p : List (Option (Nat × Nat))) (ts : List (Nat × Nat)) :
    matcher p = some ts ↔ ts = p.filterMap id ∧ ts ≠ [] := by
  unfold matcher
  dsimp only
  split
  · rename_i h
    simp only [reduceCtorEq, false_iff, not_and]
    intro e; subst e; simpa using h
  · rename_i h
    simp only [Option.some.injEq]
    constructor
    · rintro rfl; exact ⟨rfl, by simpa using h⟩
    · rintro ⟨rfl, _⟩; rfl

/-- The matcher keeps exactly the tokens that parsed. -/
theorem matcher_tokens (p : List (Option (Nat × Nat))) (ts : List (Nat × Nat)) (h : matcher p = some ts)
    (t : Nat × Nat) : t ∈ ts ↔ some t ∈ p := by
  obtain ⟨rfl, _⟩ := (matcher_some_iff p ts).mp h
  simp

theorem supports_cp_iff (ts : List (Nat × Nat)) (cp : Nat) :
    supportsCp ts cp = true ↔ ts = [] ∨ ∃ t ∈ ts, t.1 ≤ cp ∧ cp ≤ t.2 := by
  simp [supportsCp, tokenMatches]

/-! ## Code points -/

theorem count_codepoints_le (cs : List (Bool × Bool)) : countCodepoints cs ≤ cs.length := by
  fun_induction countCodepoints cs <;> simp_all <;> omega

theorem count_codepoints_half (cs : List (Bool × Bool)) : cs.length ≤ 2 * countCodepoints cs := by
  fun_induction countCodepoints cs <;> simp_all <;> omega

theorem count_codepoints_bmp (cs : List (Bool × Bool)) (h : ∀ c ∈ cs, c.1 = false) : countCodepoints cs = cs.length := by
  induction cs with
  | nil => rfl
  | cons c rest ih =>
    obtain ⟨hi, lo⟩ := c
    have hc : hi = false := h (hi, lo) List.mem_cons_self
    subst hc
    have := ih (fun x hx => h x (List.mem_cons_of_mem _ hx))
    simp [countCodepoints, this]; omega

/-- Matcher code point counts follow the same rule. -/
theorem matcher_count_codepoints_le (cs : List (Bool × Bool)) : countCodepoints cs ≤ cs.length :=
  count_codepoints_le cs

/-- `SvgFontEntry.CountCodepoints` uses the same surrogate rule. -/
theorem entry_count_codepoints_half (cs : List (Bool × Bool)) : cs.length ≤ 2 * countCodepoints cs :=
  count_codepoints_half cs

/-! ## Glyphs and descriptors -/

theorem arabic_form_none_iff (v : String) :
    arabicForm v = .none ↔ v ≠ "isolated" ∧ v ≠ "initial" ∧ v ≠ "medial" ∧ v ≠ "terminal" := by
  unfold arabicForm
  repeat' split
  all_goals simp_all

theorem parse_style_normal_iff (v : Option String) : parseStyle v = .normal ↔ v ≠ some "italic" ∧ v ≠ some "oblique" := by
  unfold parseStyle
  split <;> simp_all

theorem parse_variant_iff (v : Option String) : parseVariant v = true ↔ v = some "small-caps" := by
  simp [parseVariant]

theorem parse_weight_cases (v : Option String) (n : Option Int) :
    parseWeight v n = 400 ∨ parseWeight v n = 700 ∨ ∃ k, n = some k ∧ parseWeight v n = k := by
  unfold parseWeight
  split
  · exact Or.inl rfl
  · rename_i k; exact Or.inr (Or.inr ⟨k, rfl, rfl⟩)
  · split
    · exact Or.inr (Or.inl rfl)
    · exact Or.inl rfl

theorem glyph_name_prefers_name (n : String) (i u : Option String) : glyphName (some n) i u = n := rfl

/-! ## Matchers -/

theorem glyph_matcher_some_iff (names : List String) (m : List String) :
    glyphMatcher names = some m ↔ names ≠ [] ∧ m = names := by
  unfold glyphMatcher
  cases names <;> simp [eq_comm]

theorem unicode_matcher_iff (r l : Nat) : unicodeMatcher r l = true ↔ 0 < r ∨ 0 < l := by
  simp [unicodeMatcher]; omega

/-- A multi-character unicode match is always literal. -/
theorem unicode_multi_literal (lit : Bool) (n : Nat) (inR : Bool) (hn : n ≠ 1) (h : unicodeMatches lit n inR = true) :
    lit = true := by
  simp [unicodeMatches] at h
  rcases h with h | ⟨h1, _⟩
  · exact h
  · exact absurd h1 hn

theorem kern_matches_iff (l1 l2 r1 r2 : Option Bool) :
    kernMatches l1 l2 r1 r2 = true ↔ side l1 l2 = true ∧ side r1 r2 = true := by
  simp [kernMatches]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs"
  let f2 := "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs"
  [ ⟨``glyph_name_prefers_name, .impl, s, f, "L48-L67", ["fonts.GlyphElement"], "glyph-name wins over id and unicode."⟩,
    ⟨``arabic_form_none_iff, .impl, s, f, "L105-L115", ["fonts.GlyphElement"], "Only the four arabic-form keywords are recognised."⟩,
    ⟨``count_codepoints_le, .impl, s, f, "L117-L130", [], "Code point counts never exceed the UTF-16 length."⟩,
    ⟨``count_codepoints_half, .impl, s, f, "L117-L130", [], "Code point counts are at least half the UTF-16 length."⟩,
    ⟨``count_codepoints_bmp, .impl, s, f, "L117-L130", [], "Text without surrogates counts one code point per unit."⟩,
    ⟨``parse_style_normal_iff, .impl, s, f, "L178-L186", ["fonts.FontFaceElement"], "Only italic and oblique are non-normal styles."⟩,
    ⟨``parse_variant_iff, .impl, s, f, "L188-L193", ["fonts.FontFaceElement"], "Only small-caps is a variant."⟩,
    ⟨``parse_weight_cases, .impl, s, f, "L195-L209", ["fonts.FontFaceElement"], "Weights are the number, 700 for bold, else 400."⟩,
    ⟨``supports_cp_iff, .impl, s, f, "L268-L271", ["fonts.FontFaceElement"], "A code point is supported exactly inside a token or without tokens."⟩,
    ⟨``matcher_some_iff, .impl, s, f, "L286-L306", ["fonts.FontFaceElement"], "A unicode-range matcher exists exactly when a token parses."⟩,
    ⟨``matcher_tokens, .impl, s, f, "L286-L306", ["fonts.FontFaceElement"], "The matcher keeps exactly the parsed tokens."⟩,
    ⟨``token_matches_iff, .impl, s, f, "L320-L323", ["fonts.FontFaceElement"], "Tokens match their inclusive range."⟩,
    ⟨``wildcard_range_size, .impl, s, f, "L325-L371", ["fonts.FontFaceElement"], "A wildcard token covers exactly 16^k code points."⟩,
    ⟨``wildcard_range_covers, .impl, s, f, "L325-L371", ["fonts.FontFaceElement"], "Every completion of the wildcard digits is covered."⟩,
    ⟨``wildcard_range_ordered, .impl, s, f, "L325-L371", ["fonts.FontFaceElement"], "Wildcard ranges are ordered."⟩,
    ⟨``kern_matches_iff, .impl, s, f, "L391-L394", ["fonts.KernElements"], "Kerning needs a match on both sides."⟩,
    ⟨``glyph_matcher_some_iff, .impl, s, f, "L450-L470", ["fonts.KernElements"], "Glyph matchers exist exactly for non-empty lists."⟩,
    ⟨``unicode_multi_literal, .impl, s, f, "L484-L506", ["fonts.KernElements"], "Multi-character unicode matches are literal."⟩,
    ⟨``unicode_matcher_iff, .impl, s, f, "L508-L541", ["fonts.KernElements"], "Unicode matchers need a range or a literal."⟩,
    ⟨``matcher_count_codepoints_le, .impl, s, f, "L543-L556", [], "Matcher code point counts never exceed the length."⟩,
    ⟨``entry_count_codepoints_half, .impl, s, f2, "L768-L781", [], "Font entry code point counts are at least half the length."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontDefinitionsGeneral
