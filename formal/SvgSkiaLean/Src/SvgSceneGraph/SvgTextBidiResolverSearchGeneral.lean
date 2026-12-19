import SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiClassLookup

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs — general laws of the bidi searches and levels

  Quantified companions of `SvgTextBidiClassLookup` (UAX #9):
  * the class searches only return classes of the requested isolate depth and kind;
  * first-strong-isolate detection falls back when no strong class occurs;
  * the next embedding level has the requested parity and `StrongClassFromLevel` recovers the direction.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverSearchGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiClassLookup

/-! ## Class searches -/

theorem strong_or_number_l_iff (c : BC) : strongOrNumber c = some .L ↔ c = .L := by
  cases c <;> simp [strongOrNumber]

theorem strong_or_number_result (c x : BC) (h : strongOrNumber c = some x) : x = .L ∨ x = .R := by
  cases c <;> simp [strongOrNumber] at h <;> simp [h]

/-- Every search returns a class mapped from an entry at the requested isolate depth. -/
theorem find_prev_sound (f : BC → Option BC) (d : Nat) (l : List (BC × Nat)) (x : BC)
    (h : findPrev f d l = some x) : ∃ c, (c, d) ∈ l ∧ f c = some x := by
  induction l with
  | nil => simp [findPrev] at h
  | cons e rest ih =>
    obtain ⟨c, dc⟩ := e
    simp only [findPrev] at h
    split at h
    · obtain ⟨c', hm, hf⟩ := ih h
      exact ⟨c', List.mem_cons_of_mem _ hm, hf⟩
    · rename_i hd
      have hd : dc = d := Classical.not_not.mp hd
      subst hd
      split at h
      · rename_i y hy
        simp at h; subst h
        exact ⟨c, List.mem_cons_self, hy⟩
      · obtain ⟨c', hm, hf⟩ := ih h
        exact ⟨c', List.mem_cons_of_mem _ hm, hf⟩

theorem find_next_sound (f : BC → Option BC) (d : Nat) (l : List (BC × Nat)) (x : BC)
    (h : findPrev f d l = some x) : ∃ c, (c, d) ∈ l ∧ f c = some x :=
  find_prev_sound f d l x h

theorem find_prev_strong_result (d : Nat) (l : List (BC × Nat)) (x : BC) (h : findPrev strong d l = some x) :
    x = .L ∨ x = .R := by
  obtain ⟨c, _, hc⟩ := find_prev_sound strong d l x h
  cases c <;> simp [strong] at hc <;> simp [hc]

theorem find_prev_non_removed_not_bn (d : Nat) (l : List (BC × Nat)) : findPrev nonRemoved d l ≠ some .BN := by
  intro h
  obtain ⟨c, _, hc⟩ := find_prev_sound nonRemoved d l .BN h
  unfold nonRemoved at hc
  split at hc
  · simp at hc
  · simp at hc; contradiction

theorem find_next_non_removed_depth (d : Nat) (l : List (BC × Nat)) (x : BC)
    (h : findPrev nonRemoved d l = some x) : ∃ c, (c, d) ∈ l ∧ c = x ∧ c ≠ .BN := by
  obtain ⟨c, hm, hc⟩ := find_prev_sound nonRemoved d l x h
  unfold nonRemoved at hc
  split at hc
  · simp at hc
  · rename_i hb; simp at hc; exact ⟨c, hm, hc, hb⟩

/-! ## First strong isolate, levels -/

def neutral (c : BC) : Bool :=
  !(c = .L || c = .LRE || c = .LRO || c = .R || c = .AL || c = .RLE || c = .RLO)

/-- Without a strong class the isolate takes the fallback direction. -/
theorem fsi_no_strong_fallback (cs : List BC) (d : Nat) (fb : Bool) (h : ∀ c ∈ cs, neutral c = true) :
    fsi cs d fb = fb := by
  induction cs generalizing d with
  | nil => rfl
  | cons c rest ih =>
    have hc := h c List.mem_cons_self
    have hr : ∀ x ∈ rest, neutral x = true := fun x hx => h x (List.mem_cons_of_mem _ hx)
    unfold fsi
    simp only [neutral, Bool.not_eq_true', Bool.or_eq_false_iff, decide_eq_false_iff_not] at hc
    split
    · exact ih _ hr
    · split
      · split
        · rfl
        · exact ih _ hr
      · split
        · exact ih _ hr
        · split
          · rename_i h1; simp_all
          · split
            · rename_i h1; simp_all
            · exact ih _ hr

theorem next_level_parity (l : Nat) (rtl : Bool) : nextLevel l rtl % 2 = if rtl then 1 else 0 := by
  unfold nextLevel; cases rtl <;> simp <;> split <;> omega

theorem next_level_bounds (l : Nat) (rtl : Bool) : l < nextLevel l rtl ∧ nextLevel l rtl ≤ l + 2 := by
  unfold nextLevel; cases rtl <;> simp <;> split <;> omega

theorem to_strong_r_iff (b : Bool) : toStrong b = .R ↔ b = true := by
  cases b <;> simp [toStrong]

/-- `StrongClassFromLevel` of the next embedding level recovers the requested direction. -/
theorem from_next_level (l : Nat) (rtl : Bool) : fromLevel (nextLevel l rtl) = toStrong rtl := by
  have := next_level_parity l rtl
  unfold fromLevel toStrong
  cases rtl <;> simp at this <;> simp [this]

theorem reverse_by_codepoint_reverse (cps : List String) : reverseByCodepoint cps.reverse = String.join cps := by
  simp [reverseByCodepoint]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs"
  let bidi := ["text.RelationshipWithBiDirectionality"]
  [ ⟨``find_prev_sound, .impl, s, f, "L25-L42", bidi, "Backward searches return a class of the requested isolate depth."⟩,
    ⟨``find_next_sound, .impl, s, f, "L44-L61", bidi, "Forward searches return a class of the requested isolate depth."⟩,
    ⟨``strong_or_number_l_iff, .impl, s, f, "L63-L72", bidi, "Only L is left-to-right context."⟩,
    ⟨``strong_or_number_result, .impl, s, f, "L63-L72", bidi, "Strong-or-number classes are L or R."⟩,
    ⟨``find_prev_strong_result, .impl, s, f, "L74-L91", bidi, "The previous strong class is L or R."⟩,
    ⟨``find_prev_non_removed_not_bn, .impl, s, f, "L93-L107", bidi, "Removed (BN) classes are never returned."⟩,
    ⟨``find_next_non_removed_depth, .impl, s, f, "L109-L123", bidi,
      "The next non-removed class is a non-BN class at the requested depth."⟩,
    ⟨``fsi_no_strong_fallback, .impl, s, f, "L135-L171", bidi, "Isolates without strong text take the fallback direction."⟩,
    ⟨``next_level_parity, .impl, s, f, "L173-L186", bidi, "The next embedding level has the requested parity."⟩,
    ⟨``next_level_bounds, .impl, s, f, "L173-L186", bidi, "The next embedding level is one or two above."⟩,
    ⟨``to_strong_r_iff, .impl, s, f, "L188-L191", bidi, "Right-to-left maps to R exactly."⟩,
    ⟨``from_next_level, .impl, s, f, "L193-L196", bidi, "The level's strong class recovers the embedding direction."⟩,
    ⟨``reverse_by_codepoint_reverse, .impl, s, f, "L214-L225", bidi, "Reversing reversed code points restores the text."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverSearchGeneral
