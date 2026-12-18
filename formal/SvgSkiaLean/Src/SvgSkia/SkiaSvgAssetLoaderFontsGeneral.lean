import SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontFaces
import SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontLoading
import SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderDocumentFonts

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs — general laws of document font loading

  Quantified companions of the `@font-face` models:
  * declaration and source-list scanners never yield blank parts (so no property reads a blank value), and source lists have at most one
    part more than there are commas;
  * `font-stretch` keywords map into 1..9 and `font-style` keywords into 0..2;
  * hex digits decode below 16 and hex bytes below 256; percent-decoding never lengthens the payload
    and leaves `%`-free payloads unchanged;
  * readable ranges lie inside the buffer, checked `uint` conversions either keep the value or fail,
    and the SFNT entry selector is ⌊log₂ n⌋;
  * typefaces need every stage, only `url()` sources are kept, and packaged fonts resolve under
    `resources/` with the requested file name.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontsGeneral

open SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontFaces
open SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontLoading
open SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderDocumentFonts

/-! ## Scanners -/

theorem trimmed_part_nonempty (cur : List Char) :
    ∀ p ∈ (let t := trimC cur; if t.isEmpty then [] else [t]), p ≠ [] := by
  intro p hp
  simp only at hp
  split at hp
  · simp at hp
  · rename_i hne
    simp at hp; subst hp; simpa using hne

/-- Every source in a `src` list is non-blank. -/
theorem comma_list_nonempty (s : List Char) (q : Option Char) (d : Nat) (cur : List Char) :
    ∀ p ∈ commaList s q d cur, p ≠ [] := by
  induction s generalizing q d cur with
  | nil => exact trimmed_part_nonempty cur
  | cons c cs ih =>
    intro p hp
    cases q with
    | some q => exact ih _ _ _ p (by simpa [commaList] using hp)
    | none =>
      simp only [commaList] at hp
      split at hp
      · exact ih _ _ _ p hp
      · split at hp
        · exact ih _ _ _ p hp
        · split at hp
          · exact ih _ _ _ p hp
          · split at hp
            · rcases List.mem_append.mp hp with hp | hp
              · exact trimmed_part_nonempty cur p hp
              · exact ih _ _ _ p hp
            · exact ih _ _ _ p hp

/-- A `src` list never has more sources than commas plus one. -/
theorem comma_list_length_le (s : List Char) (q : Option Char) (d : Nat) (cur : List Char) :
    (commaList s q d cur).length ≤ s.count ',' + 1 := by
  induction s generalizing q d cur with
  | nil =>
    simp only [commaList]
    split <;> simp
  | cons c cs ih =>
    have hle : cs.count ',' ≤ (c :: cs).count ',' := List.count_le_count_cons
    cases q with
    | some q =>
      simp only [commaList]
      have := ih (if c = q then none else some q) d (cur ++ [c]); omega
    | none =>
      simp only [commaList]
      split
      · have := ih (some c) d (cur ++ [c]); omega
      · split
        · have := ih none (d + 1) (cur ++ [c]); omega
        · split
          · have := ih none (d - 1) (cur ++ [c]); omega
          · split
            · rename_i hc
              obtain ⟨rfl, _⟩ := hc
              have := ih none d []
              simp only [List.length_append, List.count_cons_self]
              split <;> simp <;> omega
            · have := ih none d (cur ++ [c]); omega

theorem nonblank_of (n v : List Char) (h : ¬((trimC n).isEmpty || (trimC v).isEmpty) = true) :
    (trimC n, trimC v).1 ≠ [] ∧ (trimC n, trimC v).2 ≠ [] := by
  simp only [Bool.or_eq_true, not_or, List.isEmpty_iff] at h
  exact h

/-- `ParseCssDeclarations` never yields a blank name or value. -/
theorem decls_nonblank (s : List Char) : ∀ q d name val, ∀ p ∈ decls s q d name val, p.1 ≠ [] ∧ p.2 ≠ [] := by
  induction s with
  | nil =>
    intro q d name val p hp
    simp only [decls] at hp
    split at hp
    · split at hp
      · simp at hp
      · rename_i hne
        simp only [List.mem_singleton] at hp
        subst hp
        exact nonblank_of _ _ hne
    · simp at hp
  | cons c cs ih =>
    intro q d name val p hp
    cases q with
    | some q =>
      simp only [decls] at hp
      split at hp <;> exact ih _ _ _ _ p hp
    | none =>
      simp only [decls] at hp
      repeat' split at hp
      all_goals first
        | exact ih _ _ _ _ p hp
        | (simp only [List.mem_append, List.mem_singleton] at hp
           rcases hp with hp | hp
           · subst hp; exact nonblank_of _ _ ‹_›
           · exact ih _ _ _ _ p hp)
        | (simp only [List.nil_append] at hp; exact ih _ _ _ _ p hp)

/-- The value a rule reads for a property is never blank. -/
theorem lookup_last_nonblank (k s : List Char) (v : List Char) (h : lookupLast k (decls s none 0 [] none) = some v) :
    v ≠ [] := by
  simp only [lookupLast, Option.map_eq_some_iff] at h
  obtain ⟨p, hp, rfl⟩ := h
  have hm := List.mem_reverse.mp (List.mem_of_find?_eq_some hp)
  exact (decls_nonblank s none 0 [] none p hm).2

/-! ## Font styles -/

theorem width_range (kw : String) : 1 ≤ width kw ∧ width kw ≤ 9 := by
  unfold width; split <;> decide

theorem width_normal_default (kw : String)
    (h : kw ∉ ["ultra-condensed", "extra-condensed", "condensed", "semi-condensed", "semi-expanded", "expanded",
      "extra-expanded", "ultra-expanded"]) : width kw = 5 := by
  unfold width; split <;> simp_all

theorem slant_range (kw : String) : slant kw ≤ 2 := by
  unfold slant; split <;> decide

/-! ## Hex and percent decoding -/

theorem hex_value_lt (c : Char) (v : Nat) (h : hexValue c = some v) : v < 16 := by
  unfold hexValue at h
  split at h
  · rename_i hc
    have h9 : c.toNat ≤ 57 := Char.le_def.mp hc.2
    simp only [Option.some.injEq] at h; subst h
    show c.toNat - 48 < 16
    omega
  · split at h
    · rename_i _ hc
      have h1 : 65 ≤ c.toNat := Char.le_def.mp hc.1
      have h2 : c.toNat ≤ 70 := Char.le_def.mp hc.2
      simp only [Option.some.injEq] at h; subst h
      show c.toNat - 65 + 10 < 16
      omega
    · split at h
      · rename_i _ _ hc
        have h1 : 97 ≤ c.toNat := Char.le_def.mp hc.1
        have h2 : c.toNat ≤ 102 := Char.le_def.mp hc.2
        simp only [Option.some.injEq] at h; subst h
        show c.toNat - 97 + 10 < 16
        omega
      · simp at h

theorem hex_byte_lt (a b : Char) (v : Nat) (h : hexByte a b = some v) : v < 256 := by
  simp only [hexByte, Option.bind_eq_bind, Option.bind_eq_some_iff, Option.pure_def, Option.some.injEq] at h
  obtain ⟨x, hx, y, hy, rfl⟩ := h
  have := hex_value_lt _ _ hx
  have := hex_value_lt _ _ hy
  omega

/-- Percent-decoding never lengthens the payload. -/
theorem percent_decode_length_le (s : List Char) : (percentDecode s).length ≤ s.length := by
  fun_induction percentDecode s <;> simp_all <;> omega

/-- A payload without `%` decodes to its character codes. -/
theorem percent_decode_plain (s : List Char) (h : '%' ∉ s) : percentDecode s = s.map Char.toNat := by
  fun_induction percentDecode s <;> simp_all

/-! ## Ranges and conversions -/

theorem can_read_iff (l o c : Int) : canRead l o c = true ↔ 0 ≤ o ∧ 0 ≤ c ∧ o + c ≤ l := by
  simp [canRead]; omega

theorem checked_to_int_cases (v : Nat) : (v ≤ 2147483647 ∧ checkedToInt v = v) ∨ (2147483647 < v ∧ checkedToInt v = -1) := by
  unfold checkedToInt; split <;> omega

theorem es_loop_lower (n : Nat) (fuel e : Nat) (h : 2 ^ e ≤ n) : 2 ^ esLoop n fuel e (2 ^ e) ≤ n := by
  induction fuel generalizing e with
  | zero => simpa [esLoop] using h
  | succ k ih =>
    simp only [esLoop]
    split
    · rename_i hp
      have := ih (e + 1) (by rw [Nat.pow_succ]; exact hp)
      rwa [Nat.pow_succ] at this
    · exact h

theorem es_loop_upper (n : Nat) (fuel e : Nat) (h : n < 2 ^ (e + fuel + 1)) : n < 2 ^ (esLoop n fuel e (2 ^ e) + 1) := by
  induction fuel generalizing e with
  | zero => simpa [esLoop] using h
  | succ k ih =>
    simp only [esLoop]
    split
    · have := ih (e + 1) (by rw [show e + 1 + k + 1 = e + (k + 1) + 1 by omega]; exact h)
      rwa [Nat.pow_succ] at this
    · rename_i hp
      rw [Nat.pow_succ]; omega

/-- `GetEntrySelector(n)` is ⌊log₂ n⌋ for every positive table count. -/
theorem entry_selector_log2 (n : Nat) (h : 1 ≤ n) :
    2 ^ entrySelector n ≤ n ∧ n < 2 ^ (entrySelector n + 1) := by
  have hl := es_loop_lower n n 0 (by simpa using h)
  have hu := es_loop_upper n n 0 (by
    have := Nat.lt_two_pow_self (n := n)
    rw [show 0 + n + 1 = n + 1 by omega, Nat.pow_succ]; omega)
  exact ⟨by simpa [entrySelector] using hl, by simpa [entrySelector] using hu⟩

/-! ## Faces and sources -/

theorem create_typeface_iff (a b c d : Bool) :
    createTypeface a b c d = true ↔ a = true ∧ b = true ∧ c = true ∧ d = true := by
  simp [createTypeface, and_assoc]

theorem read_bytes_plain (len : Nat) (conv : Option Nat) (h : 0 < len) : readBytes false len conv = some len := by
  simp [readBytes, h]

theorem read_bytes_empty_none (conv : Option Nat) : readBytes false 0 conv = none := by
  simp [readBytes]

theorem add_face_iff (a c : Bool) : addFace a c = true ↔ a = true ∧ c = true := by
  simp [addFace]

theorem keep_source_iff (s : Src) : keepSource s = true ↔ ∃ f, s = .url f := by
  cases s <;> simp [keepSource]

theorem disposed_le (ps : Option (List Bool)) : disposed ps ≤ (ps.getD []).length := by
  simp only [disposed]; exact List.countP_le_length

/-- Packaged fonts resolve to `<suite>/resources/<file>`. -/
theorem packaged_path_shape_general (f : String) (d : List String) (p : List String) (h : packagedPath f d = some p) :
    p.getLast? = some f ∧ "resources" ∈ p := by
  unfold packagedPath at h
  split at h
  · simp at h
  · split at h
    · split at h
      · simp at h
      · simp only [Option.some.injEq] at h
        subst h
        simp
    · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs"
  let ff := ["fonts.FontFaceElement"]
  [ ⟨``disposed_le, .impl, s, f, "L180-L194", [], "Disposal touches at most the listed providers."⟩,
    ⟨``add_face_iff, .impl, s, f, "L239-L250", ff, "A face is added exactly when allowed and created."⟩,
    ⟨``keep_source_iff, .impl, s, f, "L339-L364", ff, "Only url() sources are kept."⟩,
    ⟨``comma_list_nonempty, .impl, s, f, "L366-L429", ff, "Font source lists never contain blank parts."⟩,
    ⟨``comma_list_length_le, .impl, s, f, "L366-L429", ff, "Source lists have at most one part more than commas."⟩,
    ⟨``decls_nonblank, .impl, s, f, "L431-L509", ff, "Declarations never have a blank name or value."⟩,
    ⟨``lookup_last_nonblank, .impl, s, f, "L431-L509", ff, "A property's declared value is never blank."⟩,
    ⟨``create_typeface_iff, .impl, s, f, "L511-L550", ff, "A typeface needs format, stream, bytes and a live face."⟩,
    ⟨``read_bytes_plain, .impl, s, f, "L552-L564", [], "Non-empty plain font data is read as is."⟩,
    ⟨``read_bytes_empty_none, .impl, s, f, "L552-L564", [], "Empty plain font data is rejected."⟩,
    ⟨``percent_decode_length_le, .impl, s, f, "L781-L803", [], "Percent-decoding never lengthens a payload."⟩,
    ⟨``percent_decode_plain, .impl, s, f, "L781-L803", [], "Payloads without % decode to their character codes."⟩,
    ⟨``hex_byte_lt, .impl, s, f, "L816-L828", [], "Hex bytes decode below 256."⟩,
    ⟨``hex_value_lt, .impl, s, f, "L830-L848", [], "Hex digits decode below 16."⟩,
    ⟨``packaged_path_shape_general, .impl, s, f, "L850-L875", [], "Packaged fonts resolve under resources with the same file name."⟩,
    ⟨``can_read_iff, .impl, s, f, "L877-L883", [], "Readable ranges lie inside the buffer."⟩,
    ⟨``checked_to_int_cases, .impl, s, f, "L890-L893", [], "Checked conversions keep the value or fail with -1."⟩,
    ⟨``entry_selector_log2, .impl, s, f, "L895-L906", [], "The SFNT entry selector is floor(log2 n)."⟩,
    ⟨``width_range, .impl, s, f, "L980-L994", ["property.font-stretch"], "font-stretch maps into 1..9."⟩,
    ⟨``width_normal_default, .impl, s, f, "L980-L994", ["property.font-stretch"], "Unknown font-stretch values are normal."⟩,
    ⟨``slant_range, .impl, s, f, "L996-L1004", ["property.font-style"], "font-style maps into 0..2."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontsGeneral
