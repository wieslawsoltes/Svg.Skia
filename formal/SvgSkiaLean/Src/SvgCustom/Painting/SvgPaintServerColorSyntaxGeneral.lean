import SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorSyntax
import SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValues

/-!
  # src/Svg.Custom/Painting/SvgPaintServerFactory.cs — general laws of CSS colour syntax

  Quantified companions of the colour syntax and colour value models (CSS Color 4):
  * the function-end scan returns the index of a `)` inside the scanned text;
  * function content is never empty, and an alias result comes from the name or the alias;
  * `IsFunctionAt` holds only with a `(` right after the name;
  * the top-level splitter yields between one and (separators + 1) arguments; a top-level solidus
    is a `/` in the text; space tokens are never empty;
  * split colour components always have exactly three channels;
  * colour functions need exactly three components; zero saturation is grey; hex output has 7 or
    9 characters; system colours are always named colours.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorSyntaxGeneral

open SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorSyntax
open SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValues
  (hsl hex2 formatHex isSystemColor colorFunction)

/-! ## Function syntax -/

/-- The function-end scan returns the index of a `)` inside the scanned text. -/
theorem find_end_aux_sound (s : Str) (i : Nat) (q : Option Char) (e : Bool) (d : Int) (j : Nat)
    (h : findEndAux s i q e d = some j) : i ≤ j ∧ j < i + s.length ∧ s[j - i]? = some ')' := by
  induction s generalizing i q e d with
  | nil => simp [findEndAux] at h
  | cons c cs ih =>
    cases q with
    | some q =>
      simp only [findEndAux] at h
      repeat' split at h
      all_goals
        obtain ⟨h1, h2, h3⟩ := ih _ _ _ _ h
        refine ⟨by omega, by simp; omega, ?_⟩
        rw [show j - i = (j - (i + 1)) + 1 by omega]
        simpa using h3
    | none =>
      simp only [findEndAux] at h
      repeat' split at h
      all_goals first
        | (simp only [Option.some.injEq] at h; subst h; rename_i hc _; simp_all)
        | simp at h
        | (obtain ⟨h1, h2, h3⟩ := ih _ _ _ _ h
           refine ⟨by omega, by simp; omega, ?_⟩
           rw [show j - i = (j - (i + 1)) + 1 by omega]
           simpa using h3)

theorem function_end_sound (s : Str) (o j : Nat) (h : findFunctionEnd s o = some j) :
    o ≤ j ∧ j < s.length ∧ s[j]? = some ')' := by
  obtain ⟨h1, h2, h3⟩ := find_end_aux_sound _ _ _ _ _ _ h
  simp only [List.length_drop, List.getElem?_drop] at h2 h3
  refine ⟨h1, by omega, ?_⟩
  rwa [show o + (j - o) = j by omega] at h3

/-- Function content is never empty. -/
theorem function_content_nonempty (s name c : Str) (h : functionContent s name = some c) : c ≠ [] := by
  unfold functionContent at h
  repeat' split at h
  all_goals (try dsimp only at h)
  all_goals (try split at h)
  all_goals first
    | (rename_i hne; rw [← h]; simpa using hne)
    | (rename_i hne; simp only [Option.some.injEq] at h; rw [← h]; simpa using hne)
    | simp at h

theorem function_content_alias_source (s name alias c : Str) (h : functionContentAlias s name alias = some c) :
    functionContent s name = some c ∨ functionContent s alias = some c := by
  unfold functionContentAlias at h
  split at h
  · rename_i c' hc; simp at h; subst h; exact Or.inl hc
  · exact Or.inr h

theorem is_function_at_paren (s : Str) (i : Nat) (name : Str) (h : isFunctionAt s i name = true) :
    i + name.length < s.length ∧ s[i + name.length]? = some '(' := by
  unfold isFunctionAt at h
  split at h
  · simp at h
  · rename_i hl
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    exact ⟨by omega, h.2⟩

/-! ## Argument splitting -/

/-- The top-level splitter yields between one and (separators + 1) arguments. -/
theorem split_aux_length (sep : Char) (s : Str) (q : Option Char) (d : Nat) (cur : Str) (acc : List Str) :
    acc.length + 1 ≤ (splitAux sep s q d cur acc).length ∧
      (splitAux sep s q d cur acc).length ≤ acc.length + 1 + s.count sep := by
  induction s generalizing q d cur acc with
  | nil => simp [splitAux]
  | cons c cs ih =>
    have hle : cs.count sep ≤ (c :: cs).count sep := List.count_le_count_cons
    cases q with
    | some q =>
      simp only [splitAux]
      have := ih (if c = q then none else some q) d (cur ++ [c]) acc; omega
    | none =>
      simp only [splitAux]
      repeat' split
      all_goals first
        | (have := ih none d [] (acc ++ [trim cur])
           rename_i hc
           obtain ⟨rfl, _⟩ := hc
           simp only [List.length_append, List.length_singleton, List.count_cons_self] at this ⊢
           omega)
        | exact ⟨(ih _ _ _ acc).1, Nat.le_trans (ih _ _ _ acc).2 (by omega)⟩

theorem split_top_level_length (s : Str) (sep : Char) :
    1 ≤ (splitTopLevel s sep).length ∧ (splitTopLevel s sep).length ≤ 1 + s.count sep := by
  have := split_aux_length sep s none 0 [] []
  simpa [splitTopLevel] using this

/-- A top-level solidus is a `/` in the text. -/
theorem solidus_aux_mem (s : Str) (q : Option Char) (d : Nat) (h : solidusAux s q d = true) : '/' ∈ s := by
  induction s generalizing q d with
  | nil => simp [solidusAux] at h
  | cons c cs ih =>
    cases q with
    | some q => exact List.mem_cons_of_mem _ (ih _ _ (by simpa [solidusAux] using h))
    | none =>
      simp only [solidusAux] at h
      repeat' split at h
      all_goals first
        | (rename_i hc; obtain ⟨rfl, _⟩ := hc; exact List.mem_cons_self)
        | exact List.mem_cons_of_mem _ (ih _ _ h)

theorem contains_solidus_mem (s : Str) (h : containsSolidus s = true) : '/' ∈ s := solidus_aux_mem s none 0 h

theorem nonempty_append (xs ys : List Str) (h1 : ∀ t ∈ xs, t ≠ []) (h2 : ∀ t ∈ ys, t ≠ []) :
    ∀ t ∈ xs ++ ys, t ≠ [] := by
  intro t ht
  rcases List.mem_append.mp ht with ht | ht
  · exact h1 t ht
  · exact h2 t ht

theorem nonempty_single (x : Str) (h : ¬ x.isEmpty = true) : ∀ t ∈ [x], t ≠ [] := by
  intro t ht; simp at ht; subst ht; simpa using h

/-- Space tokens are never empty. -/
theorem space_aux_nonempty (s : Str) (d : Nat) (cur : Str) (acc : List Str) (hacc : ∀ t ∈ acc, t ≠ []) :
    ∀ t ∈ spaceAux s d cur acc, t ≠ [] := by
  induction s generalizing d cur acc with
  | nil =>
    simp only [spaceAux]
    split
    · exact hacc
    · rename_i hc; exact nonempty_append _ _ hacc (nonempty_single _ hc)
  | cons c cs ih =>
    intro t ht
    simp only [spaceAux] at ht
    repeat' split at ht
    all_goals first
      | exact ih _ _ _ hacc t ht
      | (rename_i hc; exact ih _ _ _ (nonempty_append _ _ hacc (nonempty_single _ hc)) t ht)
      | (rename_i hc; exact ih _ _ _ (nonempty_append _ _ (nonempty_append _ _ hacc (nonempty_single _ hc))
          (nonempty_single _ (by decide))) t ht)
      | exact ih _ _ _ (nonempty_append _ _ hacc (nonempty_single _ (by decide))) t ht
      | (rename_i hc _ _; exact ih _ _ _ (nonempty_append _ _ hacc (nonempty_single _ hc)) t ht)

theorem space_tokens_nonempty (s : Str) : ∀ t ∈ spaceTokens s, t ≠ [] :=
  space_aux_nonempty s 0 [] [] (by simp)

/-- Split colour components always have exactly three channels. -/
theorem split_components_three (s : Str) (a : Bool) (cs : List Str) (al : Option Str)
    (h : splitComponents s a = some (cs, al)) : cs.length = 3 := by
  unfold splitComponents at h
  dsimp only at h
  split at h
  · split at h
    · simp at h
    · rename_i _ h2
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, _⟩ := h
      simp at h2
      simp only [List.length_take]
      have := h2.1.2
      by_cases h3 : (splitTopLevel s ',').length = 3 <;> simp_all <;> omega
  · split at h
    · split at h
      · rename_i _ h2
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        obtain ⟨rfl, _⟩ := h
        simp only [Bool.and_eq_true, decide_eq_true_eq] at h2
        simp only [List.length_take]
        omega
      · simp at h
    · split at h
      · rename_i _ h2
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        obtain ⟨rfl, _⟩ := h
        exact h2
      · simp at h

/-! ## Colour values -/

theorem color_function_three {C : Type} (c : Option (List Str × Option Str)) (p : Str → Option Rat)
    (a : Option Str → Option Rat) (m : Rat → Rat → Rat → Rat → C) (x : C) (h : colorFunction c p a m = some x) :
    ∃ c1 c2 c3 al, c = some ([c1, c2, c3], al) := by
  unfold colorFunction at h
  split at h
  · rename_i c1 c2 c3 al; exact ⟨c1, c2, c3, al, rfl⟩
  · simp at h

theorem hsl_grey (h l : Rat) : hsl h 0 l = (l, l, l) := by
  simp [hsl]

theorem format_hex_length (r g b a : Nat) : (formatHex r g b a).length = if a = 255 then 7 else 9 := by
  unfold formatHex; split <;> simp [hex2]

theorem system_color_named (n sv : Bool) (name : Str) (h : isSystemColor n sv name = true) : n = true := by
  simp only [isSystemColor, Bool.and_eq_true] at h
  exact h.1

theorem system_color_svg (sv : Bool) (name : Str) (h : sv = true) : isSystemColor true sv name = true := by
  simp [isSystemColor, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPaintServerFactory"
  let f := "src/Svg.Custom/Painting/SvgPaintServerFactory.cs"
  let r := ["types.BasicDataTypes"]
  [ ⟨``is_function_at_paren, .impl, s, f, "L282-L292", r, "A function name is followed by its parenthesis."⟩,
    ⟨``color_function_three, .impl, s, f, "L352-L372", r, "Colour functions need exactly three components."⟩,
    ⟨``function_content_nonempty, .impl, s, f, "L418-L437", r, "Function content is never empty."⟩,
    ⟨``function_content_alias_source, .impl, s, f, "L439-L443", r, "Alias content comes from the name or the alias."⟩,
    ⟨``function_end_sound, .impl, s, f, "L445-L501", r, "The function end is a closing parenthesis inside the text."⟩,
    ⟨``find_end_aux_sound, .impl, s, f, "L445-L501", r, "The end scan returns the index of a closing parenthesis."⟩,
    ⟨``split_components_three, .impl, s, f, "L503-L557", r, "Split colour components always have three channels."⟩,
    ⟨``split_top_level_length, .impl, s, f, "L566-L612", r, "Top-level splitting yields between one and separators + 1 arguments."⟩,
    ⟨``split_aux_length, .impl, s, f, "L566-L612", r, "The splitter adds one argument per top-level separator at most."⟩,
    ⟨``space_tokens_nonempty, .impl, s, f, "L614-L659", r, "Space tokens are never empty."⟩,
    ⟨``space_aux_nonempty, .impl, s, f, "L614-L659", r, "The space tokenizer never emits an empty token."⟩,
    ⟨``contains_solidus_mem, .impl, s, f, "L661-L703", r, "A top-level solidus is a slash in the text."⟩,
    ⟨``solidus_aux_mem, .impl, s, f, "L661-L703", r, "The solidus scan only fires on a slash."⟩,
    ⟨``hsl_grey, .impl, s, f, "L805-L829", r, "Zero saturation is grey."⟩,
    ⟨``system_color_named, .impl, s, f, "L944-L973", r, "System colours are named colours."⟩,
    ⟨``system_color_svg, .impl, s, f, "L944-L973", r, "SVG system colours are system colours."⟩,
    ⟨``format_hex_length, .impl, s, f, "L975-L984", r, "Hex output has 7 or 9 characters."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorSyntaxGeneral
