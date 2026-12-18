import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleMetadataLaws
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascade
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleResolution

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.cs — general laws of validators, lookups and caches

  Quantified companions of the computed-style metadata, cascade and resolution models:
  * `text-overflow`, `inline-size`, OpenType tags and `font-variant-ligatures` validators are
    characterised; the comma splitter never yields an empty part and yields at most one part more
    than there are commas;
  * declaration and presentation lookups return stored values, and the OpenType feature properties
    are exactly `font-feature-settings`, `font-variant-ligatures` and `font-kerning`;
  * feature flags never exceed the request or the cache, and only non-enum attributes serialise
    through `ToString`;
  * snapshots and property values are memoised: after a query the cache answers with the stored value,
    and temporary-parent scopes never go below zero.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleMetadataGeneral

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleMetadataLaws
open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascade
  (declarationValue presentationValue openTypeInitial Attr usesCssText Flags inter subset ownFlags mayHave endScope)
open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleResolution (memo normalize)

/-! ## Validators -/

theorem text_overflow_iff (a b : Bool) : textOverflow a b = true ↔ a = true ∨ b = true := by
  simp [textOverflow]

theorem inline_size_iff (a b c : Bool) : inlineSize a b c = true ↔ a = true ∨ b = true ∨ c = true := by
  simp [inlineSize, or_assoc]

theorem feature_tag_iff (t : List Char) :
    featureTag t = true ↔ t.length = 4 ∧ ∀ c ∈ t, 0x20 ≤ c.toNat ∧ c.toNat ≤ 0x7E := by
  simp [featureTag, printable, List.all_eq_true]

/-- A valid ligature list that is not `normal`/`none` consists of known keywords only. -/
theorem ligatures_iff (n : Bool) (ts : List String) :
    ligatures n ts = true ↔ n = true ∨ (ts ≠ [] ∧ ∀ t ∈ ts, t ∈ ligatureKeywords) := by
  simp [ligatures, List.all_eq_true]

theorem split_commas_nonempty (s : List Char) (q : Option Char) (cur : List Char) :
    ∀ p ∈ splitCommas s q cur, p ≠ [] := by
  induction s generalizing q cur with
  | nil =>
    intro p hp
    simp only [splitCommas] at hp
    split at hp
    · simp at hp
    · rename_i h; simp at hp; subst hp; simpa using h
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
            · rename_i h; simp at hp; subst hp; simpa using h
          · exact ih _ _ p hp
        · exact ih _ _ p hp

theorem split_commas_length (s : List Char) (q : Option Char) (cur : List Char) :
    (splitCommas s q cur).length ≤ s.count ',' + 1 := by
  induction s generalizing q cur with
  | nil => simp only [splitCommas]; split <;> simp
  | cons c cs ih =>
    have hle : cs.count ',' ≤ (c :: cs).count ',' := List.count_le_count_cons
    cases q with
    | some q =>
      simp only [splitCommas]
      have := ih (if c = q then none else some q) (cur ++ [c]); omega
    | none =>
      simp only [splitCommas]
      split
      · have := ih (some c) (cur ++ [c]); omega
      · split
        · rename_i hc; subst hc
          have := ih none []
          simp only [List.length_append, List.count_cons_self]
          split <;> simp <;> omega
        · have := ih none (cur ++ [c]); omega

/-! ## Lookups -/

theorem declaration_value_some_iff (e c : Option String) (v : String) :
    declarationValue e c = some v ↔ e = some v ∨ (e = none ∧ c = some v) := by
  cases e <;> simp [declarationValue]

theorem lookup_mem {α β : Type} [BEq α] [LawfulBEq α] (l : List (α × β)) (a : α) (b : β)
    (h : l.lookup a = some b) : (a, b) ∈ l := by
  induction l with
  | nil => simp at h
  | cons x rest ih =>
    obtain ⟨k, v⟩ := x
    simp only [List.lookup] at h
    split at h
    · rename_i hk
      simp at h hk; subst hk; subst h
      exact List.mem_cons_self
    · exact List.mem_cons_of_mem _ (ih h)

/-- The presentation value is the value stored under the presentation key. -/
theorem presentation_value_sound (k : Int) (rules : List (Int × String)) (v : String)
    (h : presentationValue k rules = some v) : (k, v) ∈ rules :=
  lookup_mem rules k v h

theorem open_type_property_iff (n : String) :
    (openTypeInitial n).isSome = true ↔ n = "font-feature-settings" ∨ n = "font-variant-ligatures" ∨ n = "font-kerning" := by
  unfold openTypeInitial
  split
  · rename_i h; simp; rcases h with h | h <;> simp [h]
  · split
    · rename_i _ h; simp [h]
    · rename_i h1 h2; simp only [Option.isSome_none, Bool.false_eq_true, false_iff]
      intro h; rcases h with h | h | h
      · exact h1 (Or.inl h)
      · exact h1 (Or.inr h)
      · exact h2 h

theorem uses_css_text_false_iff (a : Attr) : usesCssText a = false ↔ a = .other := by
  cases a <;> simp [usesCssText]

/-! ## Flags -/

theorem open_type_flags_requested (r c : Flags) : subset (ownFlags r c) r := by
  intro f h; simp [ownFlags, inter] at h; exact h.1

theorem document_flags_within_cache (r cached : Flags) : subset (inter cached r) cached := by
  intro f h; simp [inter] at h; exact h.1

theorem may_have_with_document (b : Bool) : mayHave (some b) = b := rfl

/-! ## Caches -/

/-- After a query the cache answers with the value it returned. -/
theorem memo_stored {K V : Type} [DecidableEq K] (c : List (K × V)) (k : K) (f : K → V) :
    (memo c k f).2.lookup k = some (memo c k f).1 := by
  unfold memo
  cases h : c.lookup k <;> simp [h, List.lookup]

/-- A property value is resolved at most once: a stored value is returned as is. -/
theorem memo_hit {K V : Type} [DecidableEq K] (c : List (K × V)) (k : K) (f : K → V) (v : V) (h : c.lookup k = some v) :
    memo c k f = (v, c) := by
  simp [memo, h]

theorem normalize_some (s : List Char) :
    normalize (some s) = ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse := rfl

theorem end_scope_le (d : Nat) : endScope d ≤ d ∧ (0 < d → endScope d = d - 1) := by
  unfold endScope; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.cs"
  [ ⟨``memo_hit, .impl, s, f, "L42-L51", [], "Snapshots are reused once created."⟩,
    ⟨``memo_stored, .impl, s, f, "L227-L244", [], "Resolved property values are stored and answered from the cache."⟩,
    ⟨``normalize_some, .impl, s, f, "L319-L322", [], "Declared values are trimmed."⟩,
    ⟨``text_overflow_iff, .impl, s, f, "L708-L716", [], "text-overflow validity is characterised."⟩,
    ⟨``inline_size_iff, .impl, s, f, "L718-L723", [], "inline-size validity is characterised."⟩,
    ⟨``feature_tag_iff, .impl, s, f, "L818-L834", [], "OpenType tags are exactly four printable ASCII characters."⟩,
    ⟨``ligatures_iff, .impl, s, f, "L836-L867", [], "Valid ligature lists consist of known keywords."⟩,
    ⟨``split_commas_nonempty, .impl, s, f, "L869-L914", [], "Comma lists never contain empty parts."⟩,
    ⟨``split_commas_length, .impl, s, f, "L869-L914", [], "Comma lists have at most one part more than commas."⟩,
    ⟨``may_have_with_document, .impl, s, f, "L940-L947", [], "With a document the geometry CSS flag is read from it."⟩,
    ⟨``declaration_value_some_iff, .impl, s, f, "L994-L1014", ["styling.StylingWithCSS"], "Declaration lookups take the exact rule, then the case-insensitive one."⟩,
    ⟨``presentation_value_sound, .impl, s, f, "L1036-L1059", ["styling.StylingWithCSS"], "Presentation values are stored under the presentation key."⟩,
    ⟨``open_type_flags_requested, .impl, s, f, "L1274-L1302", [], "OpenType feature flags never exceed the request."⟩,
    ⟨``open_type_property_iff, .impl, s, f, "L1523-L1540", [], "The OpenType feature properties are exactly the three font properties."⟩,
    ⟨``uses_css_text_false_iff, .impl, s, f, "L1616-L1631", [], "Only non-enum attributes serialise through ToString."⟩,
    ⟨``document_flags_within_cache, .impl, s, f, "L1671-L1693", [], "Document flags never exceed the cached subtree flags."⟩,
    ⟨``end_scope_le, .impl, s, f, "L1701-L1709", [], "Ending a scope never goes below zero."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleMetadataGeneral
