import SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiClassLookup

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs — general laws of the bidi helpers

  Quantified companions of `SvgTextBidiClassLookup` (UAX #9):
  * the paired-bracket tables (all 60 pairs of `BidiBrackets.txt` used by N0) are mutually
    inverse: every bracket's pair maps back to it with the opposite orientation;
  * `GetBidiClass` maps every digit to EN, the Hebrew block to R, the Arabic letter blocks to AL,
    and the explicit formatting characters to their own classes; category fallbacks never yield R or AL;
  * searches and embedding levels are in `SvgTextBidiResolverSearchGeneral`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiClassLookup

/-! ## Paired brackets -/

/-- The opening table of `TryGetPairedBracket` (opening, closing). -/
def openPairs : List (Nat × Nat) :=
  [(0x0028, 0x0029), (0x005B, 0x005D), (0x007B, 0x007D), (0x0F3A, 0x0F3B), (0x0F3C, 0x0F3D), (0x169B, 0x169C),
   (0x2045, 0x2046), (0x207D, 0x207E), (0x208D, 0x208E), (0x2308, 0x2309), (0x230A, 0x230B), (0x2329, 0x232A),
   (0x2768, 0x2769), (0x276A, 0x276B), (0x276C, 0x276D), (0x276E, 0x276F), (0x2770, 0x2771), (0x2772, 0x2773),
   (0x2774, 0x2775), (0x27C5, 0x27C6), (0x27E6, 0x27E7), (0x27E8, 0x27E9), (0x27EA, 0x27EB), (0x27EC, 0x27ED),
   (0x27EE, 0x27EF), (0x2983, 0x2984), (0x2985, 0x2986), (0x2987, 0x2988), (0x2989, 0x298A), (0x298B, 0x298C),
   (0x298D, 0x2990), (0x298F, 0x298E), (0x2991, 0x2992), (0x2993, 0x2994), (0x2995, 0x2996), (0x2997, 0x2998),
   (0x29D8, 0x29D9), (0x29DA, 0x29DB), (0x29FC, 0x29FD), (0x2E22, 0x2E23), (0x2E24, 0x2E25), (0x2E26, 0x2E27),
   (0x2E28, 0x2E29), (0x3008, 0x3009), (0x300A, 0x300B), (0x300C, 0x300D), (0x300E, 0x300F), (0x3010, 0x3011),
   (0x3014, 0x3015), (0x3016, 0x3017), (0x3018, 0x3019), (0x301A, 0x301B), (0xFE59, 0xFE5A), (0xFE5B, 0xFE5C),
   (0xFE5D, 0xFE5E), (0xFF08, 0xFF09), (0xFF3B, 0xFF3D), (0xFF5B, 0xFF5D), (0xFF5F, 0xFF60), (0xFF62, 0xFF63)]

/-- The closing table of `TryGetPairedBracket` (closing, opening). -/
def closePairs : List (Nat × Nat) :=
  [(0x0029, 0x0028), (0x005D, 0x005B), (0x007D, 0x007B), (0x0F3B, 0x0F3A), (0x0F3D, 0x0F3C), (0x169C, 0x169B),
   (0x2046, 0x2045), (0x207E, 0x207D), (0x208E, 0x208D), (0x2309, 0x2308), (0x230B, 0x230A), (0x232A, 0x2329),
   (0x2769, 0x2768), (0x276B, 0x276A), (0x276D, 0x276C), (0x276F, 0x276E), (0x2771, 0x2770), (0x2773, 0x2772),
   (0x2775, 0x2774), (0x27C6, 0x27C5), (0x27E7, 0x27E6), (0x27E9, 0x27E8), (0x27EB, 0x27EA), (0x27ED, 0x27EC),
   (0x27EF, 0x27EE), (0x2984, 0x2983), (0x2986, 0x2985), (0x2988, 0x2987), (0x298A, 0x2989), (0x298C, 0x298B),
   (0x298E, 0x298F), (0x2990, 0x298D), (0x2992, 0x2991), (0x2994, 0x2993), (0x2996, 0x2995), (0x2998, 0x2997),
   (0x29D9, 0x29D8), (0x29DB, 0x29DA), (0x29FD, 0x29FC), (0x2E23, 0x2E22), (0x2E25, 0x2E24), (0x2E27, 0x2E26),
   (0x2E29, 0x2E28), (0x3009, 0x3008), (0x300B, 0x300A), (0x300D, 0x300C), (0x300F, 0x300E), (0x3011, 0x3010),
   (0x3015, 0x3014), (0x3017, 0x3016), (0x3019, 0x3018), (0x301B, 0x301A), (0xFE5A, 0xFE59), (0xFE5C, 0xFE5B),
   (0xFE5E, 0xFE5D), (0xFF09, 0xFF08), (0xFF3D, 0xFF3B), (0xFF5D, 0xFF5B), (0xFF60, 0xFF5F), (0xFF63, 0xFF62)]

/-- `TryGetPairedBracket`: (pair, isOpening). -/
def tryPaired (s : Nat) : Option (Nat × Bool) :=
  match openPairs.lookup s with
  | some p => some (p, true)
  | none => (closePairs.lookup s).map (·, false)

theorem lookup_mem {α β : Type} [BEq α] [LawfulBEq α] (l : List (α × β)) (a : α) (b : β)
    (h : l.lookup a = some b) : (a, b) ∈ l := by
  induction l with
  | nil => simp at h
  | cons x rest ih =>
    obtain ⟨k, v⟩ := x
    simp only [List.lookup] at h
    split at h
    · rename_i hk
      simp at h hk
      subst hk; subst h
      exact List.mem_cons_self
    · exact List.mem_cons_of_mem _ (ih h)

theorem open_pairs_close_back : ∀ x ∈ openPairs, tryPaired x.2 = some (x.1, false) := by
  decide +kernel

theorem close_pairs_open_back : ∀ x ∈ closePairs, tryPaired x.2 = some (x.1, true) := by
  decide +kernel

/-- The bracket tables are mutually inverse: a bracket's pair maps back to it, with the opposite orientation. -/
theorem paired_bracket_involution (s p : Nat) (b : Bool) (h : tryPaired s = some (p, b)) :
    tryPaired p = some (s, !b) := by
  unfold tryPaired at h
  split at h
  · rename_i q hq
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    exact open_pairs_close_back (s, q) (lookup_mem _ _ _ hq)
  · cases hc : closePairs.lookup s with
    | none => simp [hc] at h
    | some q =>
      simp only [hc, Option.map_some, Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl⟩ := h
      exact close_pairs_open_back (s, q) (lookup_mem _ _ _ hc)

/-- The tables agree with the earlier four-bracket model. -/
theorem paired_bracket_extends (s c : Nat) (h : pairedBracket s = some c) : tryPaired s = some (c, true) := by
  unfold pairedBracket at h
  split at h <;> simp at h <;> subst h <;> decide

/-! ## Bidi classes -/

/-- One row of the class table. -/
def pick (c : Prop) [Decidable c] (x r : BC) : BC := if c then x else r

theorem pick_pos {c : Prop} [Decidable c] {x r : BC} (h : c) : pick c x r = x := by simp [pick, h]
theorem pick_neg {c : Prop} [Decidable c] {x r : BC} (h : ¬c) : pick c x r = r := by simp [pick, h]

/-- `GetBidiClass`, in full; `fallback` is `GetBidiClassFromUnicodeCategory`. -/
def bidiClassFull (fallback : BC) (s : Nat) : BC :=
  pick (s = 0x0A ∨ s = 0x0D ∨ s = 0x85 ∨ s = 0x2029) .B <|
  pick (s = 0x09 ∨ s = 0x0B ∨ s = 0x1F) .S <|
  pick (s = 0x20 ∨ s = 0xA0 ∨ s = 0x1680 ∨ s = 0x202F ∨ s = 0x205F ∨ s = 0x3000) .WS <|
  pick (0x2000 ≤ s ∧ s ≤ 0x200A) .WS <|
  pick (s = 0x061C) .AL <|
  pick (s = 0x200E) .L <|
  pick (s = 0x200F) .R <|
  pick (s = 0x202A) .LRE <|
  pick (s = 0x202B) .RLE <|
  pick (s = 0x202C) .PDF <|
  pick (s = 0x202D) .LRO <|
  pick (s = 0x202E) .RLO <|
  pick (s = 0x2066) .LRI <|
  pick (s = 0x2067) .RLI <|
  pick (s = 0x2068) .FSI <|
  pick (s = 0x2069) .PDI <|
  pick (0x30 ≤ s ∧ s ≤ 0x39) .EN <|
  pick (0x0660 ≤ s ∧ s ≤ 0x0669) .AN <|
  pick (0x06F0 ≤ s ∧ s ≤ 0x06F9) .AN <|
  pick (s = 0x2B ∨ s = 0x2D) .ES <|
  pick (s = 0x2C ∨ s = 0x2E ∨ s = 0x2F ∨ s = 0x3A) .CS <|
  pick (s = 0x24 ∨ s = 0x25 ∨ s = 0x23 ∨ (0xA2 ≤ s ∧ s ≤ 0xA5)) .ET <|
  pick (0x0590 ≤ s ∧ s ≤ 0x05FF) .R <|
  pick (0x0600 ≤ s ∧ s ≤ 0x08FF) .AL <|
  pick (0xFB1D ≤ s ∧ s ≤ 0xFDFF) .AL <|
  pick (0xFE70 ≤ s ∧ s ≤ 0xFEFF) .AL <|
  pick (0x10800 ≤ s ∧ s ≤ 0x10FFF) .R <|
  pick (0x1E800 ≤ s ∧ s ≤ 0x1EEFF) .AL <|
  fallback

theorem digits_european (fb : BC) (s : Nat) (h1 : 0x30 ≤ s) (h2 : s ≤ 0x39) : bidiClassFull fb s = .EN := by
  simp (disch := omega) only [bidiClassFull, pick_pos, pick_neg]

theorem hebrew_block_rtl (fb : BC) (s : Nat) (h1 : 0x0590 ≤ s) (h2 : s ≤ 0x05FF) : bidiClassFull fb s = .R := by
  simp (disch := omega) only [bidiClassFull, pick_pos, pick_neg]

/-- Arabic letters are AL: the Arabic block apart from the two digit ranges. -/
theorem arabic_letters (fb : BC) (s : Nat) (h1 : 0x0600 ≤ s) (h2 : s ≤ 0x08FF) (h3 : ¬ (0x0660 ≤ s ∧ s ≤ 0x0669))
    (h4 : ¬ (0x06F0 ≤ s ∧ s ≤ 0x06F9)) : bidiClassFull fb s = .AL := by
  by_cases h5 : s = 0x061C
  · subst h5; simp (disch := omega) only [bidiClassFull, pick_pos, pick_neg]
    exact pick_pos trivial
  · simp (disch := omega) only [bidiClassFull, pick_pos, pick_neg]

theorem arabic_digits (fb : BC) (s : Nat) (h1 : 0x0660 ≤ s) (h2 : s ≤ 0x0669) : bidiClassFull fb s = .AN := by
  simp (disch := omega) only [bidiClassFull, pick_pos, pick_neg]

theorem extended_arabic_digits (fb : BC) (s : Nat) (h1 : 0x06F0 ≤ s) (h2 : s ≤ 0x06F9) : bidiClassFull fb s = .AN := by
  simp (disch := omega) only [bidiClassFull, pick_pos, pick_neg]

/-- Outside the explicit table every scalar takes its category class. -/
theorem table_fallback (fb : BC) (s : Nat) (h1 : 0x3000 < s) (h2 : s < 0xFB1D) : bidiClassFull fb s = fb := by
  simp (disch := omega) only [bidiClassFull, pick_neg]

/-- The explicit formatting characters map to their own classes. -/
theorem explicit_controls (fb : BC) :
    bidiClassFull fb 0x202A = .LRE ∧ bidiClassFull fb 0x202B = .RLE ∧ bidiClassFull fb 0x202C = .PDF ∧
    bidiClassFull fb 0x202D = .LRO ∧ bidiClassFull fb 0x202E = .RLO ∧ bidiClassFull fb 0x2066 = .LRI ∧
    bidiClassFull fb 0x2067 = .RLI ∧ bidiClassFull fb 0x2068 = .FSI ∧ bidiClassFull fb 0x2069 = .PDI := by
  simp [bidiClassFull, pick]

/-- Category fallbacks never produce right-to-left classes: RTL comes only from the table. -/
theorem category_never_rtl (c : Cat) : fromCategory c ≠ .R ∧ fromCategory c ≠ .AL := by
  cases c <;> simp [fromCategory]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs"
  let bidi := ["text.RelationshipWithBiDirectionality"]
  [ ⟨``paired_bracket_involution, .impl, s, f, "L227-L367", bidi,
      "The paired-bracket tables are mutually inverse with opposite orientation."⟩,
    ⟨``paired_bracket_extends, .impl, s, f, "L227-L367", bidi, "The full tables agree with the basic bracket pairs."⟩,
    ⟨``digits_european, .impl, s, f, "L369-L403", bidi, "ASCII digits are European numbers."⟩,
    ⟨``hebrew_block_rtl, .impl, s, f, "L369-L403", bidi, "The Hebrew block is R."⟩,
    ⟨``arabic_letters, .impl, s, f, "L369-L403", bidi, "Arabic letters are AL."⟩,
    ⟨``arabic_digits, .impl, s, f, "L369-L403", bidi, "Arabic-Indic digits are AN."⟩,
    ⟨``extended_arabic_digits, .impl, s, f, "L369-L403", bidi, "Extended Arabic-Indic digits are AN."⟩,
    ⟨``table_fallback, .impl, s, f, "L369-L403", bidi, "Scalars outside the table take their category class."⟩,
    ⟨``explicit_controls, .impl, s, f, "L369-L403", bidi, "Explicit formatting characters map to their own classes."⟩,
    ⟨``category_never_rtl, .impl, s, f, "L415-L432", bidi, "Category fallbacks never yield R or AL."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverGeneral
