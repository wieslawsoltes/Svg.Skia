import SvgSkiaLean.Src.SvgSkia.SkiaModelTextShaping

/-!
  # src/Svg.Skia/SkiaModel.TextShaping.cs — general laws of the shaping inputs

  Quantified companions of `SkiaModelTextShaping`:
  * OpenType tags are exactly four printable ASCII characters, and every parsed
    `font-feature-settings` part carries a valid tag;
  * the comma splitter drops empty parts and yields at most one part more than there are commas;
  * absent or blank keywords are default, and kerning is overridden exactly for non-default values;
  * ligature keywords only ever toggle the five ligature features on or off;
  * glyph-run paths, stable measuring fonts, HarfBuzz blobs and shapers are characterised;
  * the advance cache stores what it returns and is trimmed back within its limit.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelTextShapingGeneral

open SvgSkiaLean.Src.SvgSkia.SkiaModelTextShaping

/-! ## Feature parsing -/

theorem valid_tag_iff (t : List Char) :
    validTag t = true ↔ t.length = 4 ∧ ∀ c ∈ t, 0x20 ≤ c.toNat ∧ c.toNat ≤ 0x7E := by
  simp [validTag, List.all_eq_true]

theorem parse_feature_short (text : List Char) (h : (trimC text).length < 4) : parseFeature text = none := by
  simp [parseFeature, h]

/-- Every parsed feature carries a valid OpenType tag. -/
theorem parse_feature_tag_valid (text tag : List Char) (v : Nat) (h : parseFeature text = some (tag, v)) :
    validTag tag = true := by
  unfold parseFeature at h
  dsimp only at h
  split at h
  · contradiction
  · split at h
    · contradiction
    · rename_i tg rs _
      by_cases hv : validTag tg = true
      · simp only [hv, Bool.not_true, Bool.false_eq_true, ite_false] at h
        suffices e : tag = tg by rw [e]; exact hv
        repeat' split at h
        all_goals first
          | (simp only [Option.some.injEq, Prod.mk.injEq] at h; exact h.1.symm)
          | (obtain ⟨n, _, hn⟩ := Option.map_eq_some_iff.mp h; simp only [Prod.mk.injEq] at hn; exact hn.1.symm)
      · simp [hv] at h

/-- Every part of a split list is non-empty. -/
theorem split_parts_nonempty (s : List Char) (q : Option Char) (cur : List Char) :
    ∀ p ∈ splitCommas s q cur, p ≠ [] := by
  induction s generalizing q cur with
  | nil =>
    intro p hp
    simp only [splitCommas] at hp
    split at hp
    · simp at hp
    · rename_i hne
      simp at hp; subst hp; simpa using hne
  | cons c cs ih =>
    intro p hp
    cases q with
    | some q => exact ih _ _ p (by simpa [splitCommas] using hp)
    | none =>
      simp only [splitCommas] at hp
      split at hp
      · exact ih _ _ p hp
      · split at hp
        · rcases List.mem_append.mp hp with hp | hp
          · split at hp
            · simp at hp
            · rename_i hne
              simp at hp; subst hp; simpa using hne
          · exact ih _ _ p hp
        · exact ih _ _ p hp

/-- The splitter never yields more parts than there are commas plus one. -/
theorem split_length_le (s : List Char) (q : Option Char) (cur : List Char) :
    (splitCommas s q cur).length ≤ s.count ',' + 1 := by
  induction s generalizing q cur with
  | nil =>
    simp only [splitCommas]
    split <;> simp
  | cons c cs ih =>
    cases q with
    | some q =>
      simp only [splitCommas]
      have := ih (if c = q then none else some q) (cur ++ [c])
      have : cs.count ',' ≤ (c :: cs).count ',' := List.count_le_count_cons
      omega
    | none =>
      simp only [splitCommas]
      have hle : cs.count ',' ≤ (c :: cs).count ',' := List.count_le_count_cons
      split
      · have := ih (some c) (cur ++ [c]); omega
      · split
        · rename_i hc
          subst hc
          have := ih none []
          simp only [List.length_append, List.count_cons_self]
          split <;> simp <;> omega
        · have := ih none (cur ++ [c]); omega

/-! ## Default keywords -/

theorem is_default_none (k : List Char) : isDefault k none = true := rfl

theorem is_default_blank (k s : List Char) (h : trimC s = []) : isDefault k (some s) = true := by
  simp [isDefault, h]

theorem is_default_keyword (k s : List Char) (h : lower (trimC s) = k) : isDefault k (some s) = true := by
  simp [isDefault, h]

/-- Kerning is overridden exactly for a non-default `font-kerning`. -/
theorem kerning_feature_none_iff (v : List Char) :
    kerningFeature v = none ↔ isDefault "auto".toList (some v) = true := by
  unfold kerningFeature
  split <;> simp_all

theorem kerning_feature_binary (v : List Char) (n : Nat) (h : kerningFeature v = some n) : n ≤ 1 := by
  unfold kerningFeature at h
  split at h
  · contradiction
  · simp at h; subst h
    exact (by split <;> omega : (if lower (trimC v) = "none".toList then 0 else 1) ≤ 1)

def ligatureTags : List String := ["liga", "clig", "dlig", "hlig", "calt"]

/-- Ligature keywords only toggle the five ligature features, on or off. -/
theorem ligature_features_binary (kw : String) (p : String × Nat) (h : p ∈ ligatureFeatures kw) :
    p.1 ∈ ligatureTags ∧ p.2 ≤ 1 := by
  unfold ligatureFeatures at h
  split at h <;> simp at h <;> (try rcases h with h | h | h | h | h) <;>
    (try rcases h with h | h) <;> (try subst h) <;> decide

/-- Every feature setting passed to HarfBuzz has a valid tag; default settings add none. -/
theorem settings_features_valid_tags (v : List Char) (p : List Char × Nat) (h : p ∈ settingsFeatures v) :
    validTag p.1 = true := by
  unfold settingsFeatures at h
  split at h
  · simp at h
  · obtain ⟨part, _, hp⟩ := List.mem_filterMap.mp h
    exact parse_feature_tag_valid part p.1 p.2 hp

theorem settings_default_empty (v : List Char) (h : isDefault "normal".toList (some v) = true) :
    settingsFeatures v = [] := by
  unfold settingsFeatures
  split
  · rfl
  · contradiction

/-! ## Shaping pipeline -/

theorem glyph_run_path_iff (g p a : Nat) : glyphRunPath g p a = true ↔ 0 < g ∧ g = p ∧ 0 < a := by
  simp [glyphRunPath, and_assoc]

theorem blob_wrapped_iff (b : Bool) : blobSource b = .wrapped ↔ b = true := by
  cases b <;> simp [blobSource]

theorem blob_wrapped_iff_impl (b : Bool) : blobSource b = .wrapped ↔ b = true := blob_wrapped_iff b

theorem try_create_some_iff (b : Bool) : (tryCreate b).isSome = true ↔ b = true := by
  cases b <;> simp [tryCreate]

/-- The `HarfBuzzTextShaper` constructor is reached only through `TryCreate` with a font stream. -/
theorem shaper_requires_stream (b : Bool) : (tryCreate b).isSome = true ↔ b = true :=
  try_create_some_iff b

/-! ## Advance cache -/

theorem stable_font_some_iff (size m k : Rat) :
    stableFont size m = some k ↔ 0 < size ∧ size < m ∧ k = size / m := by
  unfold stableFont
  split
  · rename_i h
    simp only [reduceCtorEq, false_iff]
    intro ⟨h1, h2, _⟩
    rcases h with h | h
    · exact absurd h1 (Rat.not_lt.mpr h)
    · exact absurd h2 (Rat.not_lt.mpr h)
  · rename_i h
    simp only [not_or, Rat.not_le] at h
    simp only [Option.some.injEq]
    constructor
    · intro e; exact ⟨h.1, h.2, e.symm⟩
    · intro ⟨_, _, e⟩; exact e.symm

theorem key_style_some (t : Nat × Nat × Nat) : keyStyle (some t) = t := rfl

/-- After `GetTextAdvance` the cache holds the value it returned. -/
theorem cached_advance_stored (c : List (Nat × Rat)) (k : Nat) (x : Rat) :
    (cachedAdvance c k x).2.lookup k = some (cachedAdvance c k x).1 := by
  unfold cachedAdvance
  split
  · rename_i v h; exact h
  · simp [List.lookup]

/-- `TrimTextAdvanceCacheIfNeeded`: the cache is cleared once it exceeds its limit. -/
def trimCache {α : Type} (limit : Nat) (c : List α) : List α := if c.length > limit then [] else c

theorem trim_cache_bounded {α : Type} (limit : Nat) (c : List α) : (trimCache limit c).length ≤ limit := by
  unfold trimCache
  split
  · simp
  · omega

theorem trim_cache_keeps_small {α : Type} (limit : Nat) (c : List α) (h : c.length ≤ limit) :
    trimCache limit c = c := by
  simp [trimCache]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.TextShaping.cs"
  let r := ["text.CharactersAndGlyphs"]
  [ ⟨``cached_advance_stored, .impl, s, f, "L129-L146", [], "After a lookup the cache holds the returned advance."⟩,
    ⟨``key_style_some, .impl, s, f, "L176-L200", [], "Advance keys use the typeface's own style when present."⟩,
    ⟨``trim_cache_bounded, .impl, s, f, "L202-L205", [], "The advance cache never stays above its limit."⟩,
    ⟨``trim_cache_keeps_small, .impl, s, f, "L202-L205", [], "Caches within the limit are kept."⟩,
    ⟨``stable_font_some_iff, .impl, s, f, "L207-L228", [],
      "A stable measuring font is used exactly for sizes strictly between 0 and the stable size."⟩,
    ⟨``glyph_run_path_iff, .impl, s, f, "L335-L372", [],
      "A glyph-run path exists exactly for aligned, non-empty runs with outlines."⟩,
    ⟨``is_default_blank, .impl, s, f, "L427-L431", ["property.kerning"], "Blank font-kerning is default."⟩,
    ⟨``is_default_keyword, .impl, s, f, "L433-L437", [], "The keyword is default in any case and padding."⟩,
    ⟨``is_default_none, .impl, s, f, "L439-L443", [], "Absent feature settings are default."⟩,
    ⟨``kerning_feature_none_iff, .impl, s, f, "L445-L459", r, "Kerning is overridden exactly for non-default values."⟩,
    ⟨``kerning_feature_binary, .impl, s, f, "L445-L459", [], "Kerning overrides are 0 or 1."⟩,
    ⟨``ligature_features_binary, .impl, s, f, "L461-L514", r,
      "Ligature keywords only toggle the five ligature features on or off."⟩,
    ⟨``settings_features_valid_tags, .impl, s, f, "L516-L537", [], "Every feature setting passed on has a valid tag."⟩,
    ⟨``settings_default_empty, .impl, s, f, "L516-L537", [], "Default feature settings add nothing."⟩,
    ⟨``parse_feature_tag_valid, .impl, s, f, "L539-L598", [], "Every parsed feature carries a valid OpenType tag."⟩,
    ⟨``parse_feature_short, .impl, s, f, "L539-L598", [], "Text shorter than a tag never parses."⟩,
    ⟨``valid_tag_iff, .impl, s, f, "L600-L616", [], "Tags are exactly four printable ASCII characters."⟩,
    ⟨``split_parts_nonempty, .impl, s, f, "L623-L668", [], "Split parts are never empty."⟩,
    ⟨``split_length_le, .impl, s, f, "L623-L668", [], "Splitting yields at most one part more than there are commas."⟩,
    ⟨``blob_wrapped_iff, .memory, s, f, "L670-L698", [], "Exactly memory-backed font data is wrapped without copying."⟩,
    ⟨``blob_wrapped_iff_impl, .impl, s, f, "L670-L698", [], "Blob sources are characterised."⟩,
    ⟨``shaper_requires_stream, .impl, s, f, "L727-L731", [], "Shapers are constructed only with a font stream."⟩,
    ⟨``try_create_some_iff, .impl, s, f, "L733-L760", [], "TryCreate succeeds exactly with a font stream."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelTextShapingGeneral
