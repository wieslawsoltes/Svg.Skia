import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.cs — quantified laws

  altGlyph layout preconditions and `SvgFontRequest` normalisation (families, language,
  direction, style, variant and weight).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererDepth

/-- `TryCreateAltGlyphLayout` before layout: the resolved glyph entries must be non-empty and
    all come from the first entry's font; the glyph array is their glyphs in order. -/
def altGlyphInputs {E G : Type} [DecidableEq E] (isAltGlyph : Bool) (entries : Option (List (E × G))) :
    Option (E × List G) :=
  if !isAltGlyph then none else
  match entries with
  | some ((e, g) :: rest) => if rest.all (fun p => p.1 == e) then some (e, g :: rest.map (·.2)) else none
  | _ => none

def tryCreateAltGlyphLayout {E G : Type} [DecidableEq E] (placements : E → List G → Nat)
    (isAltGlyph : Bool) (entries : Option (List (E × G))) : Bool :=
  match altGlyphInputs isAltGlyph entries with
  | some (e, gs) => decide (0 < placements e gs)
  | none => false

theorem alt_glyph_layout_single_font {E G : Type} [DecidableEq E] (placements : E → List G → Nat)
    (isAltGlyph : Bool) (entries : Option (List (E × G))) :
    tryCreateAltGlyphLayout placements isAltGlyph entries = true ↔
      isAltGlyph = true ∧ ∃ e l, entries = some l ∧ l ≠ [] ∧ (∀ p ∈ l, p.1 = e) ∧
        0 < placements e (l.map (·.2)) := by
  unfold tryCreateAltGlyphLayout altGlyphInputs
  cases isAltGlyph with
  | false => simp
  | true =>
    simp only [Bool.not_true, Bool.false_eq_true, ↓reduceIte, true_and]
    rcases entries with _ | _ | ⟨⟨e, g⟩, rest⟩
    · simp
    · simp
    · by_cases h : rest.all (fun p => p.1 == e) = true
      · simp only [h, ↓reduceIte, decide_eq_true_eq]
        simp only [List.all_eq_true, beq_iff_eq] at h
        constructor
        · intro hp
          exact ⟨e, _, rfl, by simp, by simpa using h, by simpa using hp⟩
        · rintro ⟨e', l, hl, _, hall, hp⟩
          simp only [Option.some.injEq] at hl
          subst hl
          have : e' = e := (hall (e, g) (by simp)).symm
          subst this
          simpa using hp
      · simp only [h, Bool.false_eq_true, ↓reduceIte]
        simp only [List.all_eq_true, beq_iff_eq, Classical.not_forall] at h
        obtain ⟨p, hp, hne⟩ := h
        simp only [false_iff, not_exists, not_and]
        intro e' l hl _ hall
        simp only [Option.some.injEq] at hl
        subst hl
        have h1 := hall (e, g) (by simp)
        have h2 := hall p (by simp [hp])
        exact absurd (h2.trans h1.symm) hne

/-- Split on commas (`StringSplitOptions` filtering is done afterwards). -/
def splitComma : List Char → List Char → List (List Char)
  | [], cur => [cur]
  | c :: cs, cur => if c = ',' then cur :: splitComma cs [] else splitComma cs (cur ++ [c])

theorem split_comma_no_comma (s cur : List Char) (hc : ',' ∉ cur) :
    ∀ p ∈ splitComma s cur, ',' ∉ p := by
  induction s generalizing cur with
  | nil => simpa [splitComma] using hc
  | cons c cs ih =>
    unfold splitComma
    split
    · intro p hp
      rcases List.mem_cons.mp hp with rfl | hp
      · exact hc
      · exact ih [] (by simp) p hp
    · rename_i h
      exact ih _ (by simp [hc, Ne.symm h])

def isQuoteOrSpace (c : Char) : Bool := c.isWhitespace || c == '"' || c == '\''

def trimFamily (l : List Char) : List Char :=
  ((l.dropWhile isQuoteOrSpace).reverse.dropWhile isQuoteOrSpace).reverse

theorem trim_family_subset (l : List Char) (c : Char) (h : c ∈ trimFamily l) : c ∈ l := by
  unfold trimFamily at h
  rw [List.mem_reverse] at h
  have h1 := (List.dropWhile_suffix isQuoteOrSpace).subset h
  rw [List.mem_reverse] at h1
  exact (List.dropWhile_suffix isQuoteOrSpace).subset h1

/-- `SplitFamilies`: comma-separated, trimmed, without blank entries (null ↦ empty). -/
def splitFamilies (s : Option (List Char)) : List (List Char) :=
  ((splitComma (s.getD []) []).map trimFamily).filter (fun f => !f.all Char.isWhitespace)

theorem split_families_clean (s : Option (List Char)) :
    ∀ f ∈ splitFamilies s, f.all Char.isWhitespace = false ∧ ',' ∉ f := by
  intro f hf
  simp only [splitFamilies, List.mem_filter, List.mem_map, Bool.not_eq_true'] at hf
  obtain ⟨⟨p, hp, rfl⟩, hb⟩ := hf
  exact ⟨hb, fun hc => split_comma_no_comma _ [] (by simp) p hp (trim_family_subset p ',' hc)⟩

/-- `TryGetLanguage`: `xml:lang`, `lang`, the namespaced custom attribute, then any `*:lang`. -/
def tryGetLanguage (blank : String → Bool) (endsWithLang : String → Bool) (nsKey : String)
    (xmlLang lang : Option String) (custom : List (String × String)) : Option String :=
  match xmlLang.filter (!blank ·) with
  | some v => some v
  | none =>
    match lang.filter (!blank ·) with
    | some v => some v
    | none =>
      match (custom.lookup nsKey).filter (!blank ·) with
      | some v => some v
      | none => (custom.find? (fun p => endsWithLang p.1 && !blank p.2)).map (·.2)

theorem try_get_language_priority (blank ends : String → Bool) (nsKey : String)
    (xmlLang lang : Option String) (custom : List (String × String)) :
    (∀ l, tryGetLanguage blank ends nsKey xmlLang lang custom = some l → blank l = false) ∧
    (∀ x, xmlLang = some x → blank x = false → tryGetLanguage blank ends nsKey xmlLang lang custom = some x) := by
  constructor
  · intro l h
    unfold tryGetLanguage at h
    split at h
    · rename_i v hv
      simp only [Option.some.injEq] at h; subst h
      simpa using (Option.filter_eq_some_iff.mp hv).2
    · split at h
      · rename_i v hv
        simp only [Option.some.injEq] at h; subst h
        simpa using (Option.filter_eq_some_iff.mp hv).2
      · split at h
        · rename_i v hv
          simp only [Option.some.injEq] at h; subst h
          simpa using (Option.filter_eq_some_iff.mp hv).2
        · simp only [Option.map_eq_some_iff] at h
          obtain ⟨p, hp, rfl⟩ := h
          have := List.find?_some hp
          simp only [Bool.and_eq_true, Bool.not_eq_true'] at this
          exact this.2
  · rintro x rfl hx
    simp [tryGetLanguage, Option.filter, hx]

inductive Direction | ltr | rtl
  deriving DecidableEq

/-- `GetDirection`: only a `direction` attribute equal to `rtl` (any case) gives RTL. -/
def getDirection (attr : Option String) : Direction :=
  match attr with
  | some d => if d.toLower = "rtl" then .rtl else .ltr
  | none => .ltr

theorem get_direction_rtl_iff (attr : Option String) :
    getDirection attr = .rtl ↔ ∃ d, attr = some d ∧ d.toLower = "rtl" := by
  cases attr with
  | none => simp [getDirection]
  | some d => by_cases h : d.toLower = "rtl" <;> simp [getDirection, h]

inductive FontStyle | inherit | normal | oblique | italic
  deriving DecidableEq

def normalizeFontStyle : FontStyle → FontStyle
  | .italic => .italic
  | .oblique => .oblique
  | _ => .normal

theorem normalize_font_style_idempotent (s : FontStyle) :
    normalizeFontStyle (normalizeFontStyle s) = normalizeFontStyle s ∧
    normalizeFontStyle s ≠ .inherit ∧
    (normalizeFontStyle s = s ↔ s ≠ .inherit) := by
  cases s <;> simp [normalizeFontStyle]

inductive FontVariant | inherit | normal | smallCaps
  deriving DecidableEq

def normalizeFontVariant (v : FontVariant) : FontVariant :=
  if v = .smallCaps then .smallCaps else .normal

theorem normalize_font_variant_two_values (v : FontVariant) :
    (normalizeFontVariant v = .smallCaps ↔ v = .smallCaps) ∧
    (normalizeFontVariant v = .normal ↔ v ≠ .smallCaps) := by
  cases v <;> simp [normalizeFontVariant]

/-- `NormalizeFontWeight` over the `SvgFontWeight` flag set (`W100 = 1 << 8` … `W900 = 1 << 16`,
    `Normal = 1`, `Bold = 2`). -/
def normalizeFontWeight (w : Nat) : Nat :=
  if w.testBit 16 then 900 else if w.testBit 15 then 800
  else if w.testBit 14 ∨ w = 2 then 700 else if w.testBit 13 then 600
  else if w.testBit 12 then 500 else if w.testBit 11 ∨ w = 1 then 400
  else if w.testBit 10 then 300 else if w.testBit 9 then 200
  else if w.testBit 8 then 100 else 400

/-- The weight is a CSS numeric weight 100…900, and the heaviest flag present wins: it is at
    least the weight of every set `W*` flag. -/
theorem normalize_font_weight_heaviest (w : Nat) :
    normalizeFontWeight w % 100 = 0 ∧ 100 ≤ normalizeFontWeight w ∧ normalizeFontWeight w ≤ 900 ∧
    ∀ k, 8 ≤ k → k ≤ 16 → w.testBit k = true → (k - 7) * 100 ≤ normalizeFontWeight w := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · unfold normalizeFontWeight; repeat' split
    all_goals rfl
  · unfold normalizeFontWeight; repeat' split
    all_goals decide
  · unfold normalizeFontWeight; repeat' split
    all_goals decide
  · intro k h1 h2 hk
    have : k = 8 ∨ k = 9 ∨ k = 10 ∨ k = 11 ∨ k = 12 ∨ k = 13 ∨ k = 14 ∨ k = 15 ∨ k = 16 := by omega
    unfold normalizeFontWeight
    rcases this with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
      (repeat' split) <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.cs"
  [ ⟨``alt_glyph_layout_single_font, .impl, s, f, "L168-L202", [], "altGlyph layout succeeds only for non-empty glyph runs from a single SVG font with placements."⟩,
    ⟨``split_families_clean, .impl, s, f, "L401-L408", [], "Split font families are never blank and never contain commas."⟩,
    ⟨``try_get_language_priority, .impl, s, f, "L423-L452", [], "A resolved language is never blank, and a non-blank xml:lang always wins."⟩,
    ⟨``get_direction_rtl_iff, .impl, s, f, "L459-L468", [], "Font requests are RTL exactly when direction is rtl (case-insensitively)."⟩,
    ⟨``normalize_font_style_idempotent, .impl, s, f, "L470-L478", [], "Font style normalisation is idempotent and maps only inherit to normal."⟩,
    ⟨``normalize_font_variant_two_values, .impl, s, f, "L480-L485", [], "Font variant normalisation keeps small-caps and maps everything else to normal."⟩,
    ⟨``normalize_font_weight_heaviest, .impl, s, f, "L487-L528", [], "Normalised weights are 100…900 and at least the heaviest set weight flag."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererDepth
