import SvgSkiaLean.Src.SvgSceneGraph.SvgFontEntryLayout

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs — SVG font glyph selection, general theorems

  `SvgFontEntryLayout.lean` models SVG font glyph selection with worked examples. These theorems
  hold for every input:

  * `IsStyleCompatible`: every style accepts itself, and only `italic` also accepts another style
    (`oblique`); the style distance is zero exactly for the same style;
  * `TryGetJoiningNeighbor` skips exactly the transparent marks: it never returns a transparent
    class, and returns the first non-transparent class after any run of marks;
  * a non-joining letter is always isolated, whatever its neighbours;
  * `LanguageMatches` accepts the language itself and every `-` subtag of it;
  * `SvgGlyphCandidateBucket`: the best candidate is one of the candidates and no candidate is
    longer; the chosen glyph, if any, is one of the candidates.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontEntryLayoutGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgFontEntryLayout

theorem style_compatible_refl (s : Style) : styleCompatible s s = true := by cases s <;> rfl

/-- Only `italic` accepts another style, and only `oblique`. -/
theorem style_compatible_other (r f : Style) (h : r ≠ f) (hc : styleCompatible r f = true) :
    r = .italic ∧ f = .oblique := by
  cases r <;> cases f <;> simp_all [styleCompatible]

theorem style_distance_zero_iff (r f : Style) : styleDistance r f = 0 ↔ r = f := by
  unfold styleDistance; split <;> (try split) <;> simp_all

/-- The joining neighbour is never transparent. -/
theorem neighbor_not_transparent (l : List Joining) (j : Joining) (h : neighbor l = some j) : j ≠ .transparent := by
  induction l with
  | nil => simp [neighbor] at h
  | cons x xs ih =>
    cases x <;> simp [neighbor] at h <;> first | exact ih h | (subst h; decide)

/-- Any run of transparent marks is skipped. -/
theorem neighbor_skips_marks (n : Nat) (j : Joining) (rest : List Joining) (hj : j ≠ .transparent) :
    neighbor (List.replicate n .transparent ++ j :: rest) = some j := by
  induction n with
  | zero => cases j <;> simp_all [neighbor]
  | succ k ih => simp [List.replicate_succ, neighbor, ih]

/-- A non-joining letter is always isolated. -/
theorem non_joining_isolated (p n : Option Joining) : arabicForm p .nonJoining n = .isolated := by
  simp [arabicForm, joinsToPrevious, joinsToNext]

theorem language_matches_self (l : List Char) : languageMatches l l = true := by simp [languageMatches]

/-- Every `-` subtag of a language matches it. -/
theorem language_matches_subtag (g rest : List Char) : languageMatches (g ++ '-' :: rest) g = true := by
  unfold languageMatches
  have h1 : (g ++ '-' :: rest).length > g.length := by simp
  have h2 : g.isPrefixOf (g ++ '-' :: rest) = true := List.isPrefixOf_iff_prefix.mpr (List.prefix_append _ _)
  have h3 : (g ++ '-' :: rest).getD g.length ' ' = '-' := by simp
  simp [h2]

/-- Folding `better` keeps a longest candidate seen so far. -/
theorem fold_better_spec (cs : List Cand) (acc : Option Cand) (c : Cand) (h : cs.foldl better acc = some c) :
    (c ∈ cs ∨ acc = some c) ∧ (∀ d ∈ cs, d.len ≤ c.len) ∧ (∀ a, acc = some a → a.len ≤ c.len) := by
  induction cs generalizing acc with
  | nil => simp at h; subst h; simp
  | cons x xs ih =>
    simp only [List.foldl_cons] at h
    obtain ⟨hm, hl, ha⟩ := ih (better acc x) h
    have hb : ∀ a, better acc x = some a → x.len ≤ a.len ∧ (a = x ∨ acc = some a) ∧ ∀ b, acc = some b → b.len ≤ a.len := by
      intro a ha'
      cases acc with
      | none => simp [better] at ha'; subst ha'; simp
      | some y =>
        simp only [better] at ha'
        split at ha'
        · simp at ha'; subst ha'; refine ⟨Nat.le_refl _, Or.inl rfl, ?_⟩; intro b hb; simp at hb; subst hb; omega
        · simp at ha'; subst ha'; refine ⟨by omega, Or.inr rfl, ?_⟩; intro b hb; simp at hb; subst hb; exact Nat.le_refl _
    refine ⟨?_, ?_, ?_⟩
    · rcases hm with hm | hm
      · exact Or.inl (List.mem_cons_of_mem _ hm)
      · obtain ⟨_, hx, _⟩ := hb c hm
        rcases hx with hx | hx
        · subst hx; exact Or.inl List.mem_cons_self
        · exact Or.inr hx
    · intro d hd
      rcases List.mem_cons.mp hd with rfl | hd
      · cases hbx : better acc d with
        | none => cases acc <;> simp [better] at hbx <;> split at hbx <;> simp at hbx
        | some a => exact Nat.le_trans (hb a hbx).1 (ha a hbx)
      · exact hl d hd
    · intro a hac
      cases hbx : better acc x with
      | none => cases acc <;> simp [better] at hbx <;> split at hbx <;> simp at hbx
      | some b => exact Nat.le_trans ((hb b hbx).2.2 a hac) (ha b hbx)

/-- `TryGetBest`: the best candidate is one of them and no candidate is longer. -/
theorem best_of_bucket (cs : List Cand) (c : Cand) (h : cs.foldl better none = some c) :
    c ∈ cs ∧ ∀ d ∈ cs, d.len ≤ c.len := by
  obtain ⟨hm, hl, _⟩ := fold_better_spec cs none c h
  exact ⟨hm.resolve_right (by simp), hl⟩

theorem fold_better_mem (cs : List Cand) (c : Cand) (h : cs.foldl better none = some c) : c ∈ cs :=
  (best_of_bucket cs c h).1

/-- The chosen glyph, if any, is one of the candidates. -/
theorem best_mem (cs : List Cand) (r : Form) (c : Cand) (h : best cs r = some c) : c ∈ cs := by
  unfold best at h
  simp only at h
  split at h
  · have h' := h
    simp only [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.or_eq_some_iff] at h'
    rcases h' with hm | ⟨_, hg⟩
    · exact (List.mem_filter.mp (fold_better_mem _ c hm)).1
    · exact (List.mem_filter.mp (fold_better_mem _ c hg)).1
  · exact fold_better_mem cs c h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs"
  let r := ["fonts.FontElement"]
  [ ⟨``style_compatible_refl, .impl, s, f, "L83-L92", r, "Every font style accepts itself."⟩,
    ⟨``style_compatible_other, .impl, s, f, "L83-L92", r, "Only italic accepts another style, oblique."⟩,
    ⟨``style_distance_zero_iff, .impl, s, f, "L94-L106", r, "The style distance is zero exactly for the same style."⟩,
    ⟨``best_mem, .impl, s, f, "L642-L707", r, "The chosen glyph is one of the candidates."⟩,
    ⟨``non_joining_isolated, .impl, s, f, "L709-L735", r, "A non-joining letter is always isolated."⟩,
    ⟨``neighbor_not_transparent, .impl, s, f, "L737-L750", r, "The joining neighbour is never a transparent mark."⟩,
    ⟨``neighbor_skips_marks, .impl, s, f, "L737-L750", r, "Runs of transparent marks are skipped."⟩,
    ⟨``language_matches_self, .impl, s, f, "L758-L766", ["attribute.lang"], "A language matches itself."⟩,
    ⟨``language_matches_subtag, .impl, s, f, "L758-L766", ["attribute.lang"], "Every subtag of a language matches it."⟩,
    ⟨``fold_better_spec, .impl, s, f, "L839-L854", r, "Adding candidates keeps a longest one."⟩,
    ⟨``best_of_bucket, .impl, s, f, "L856-L862", r, "The best candidate is a longest candidate."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontEntryLayoutGeneral
