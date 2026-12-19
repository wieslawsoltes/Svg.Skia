import SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementSelectorOps
import SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOps

/-!
  # src/Svg.Custom/Compatibility/ExSvgElementOps.cs — general laws of the CSS selector adapter

  Quantified companions of `ExSvgElementSelectorOps` (CSS Selectors 3, SVG 1.1 §6.4):
  * `MatchesNthPosition` matches a position exactly when it equals `a·k + b` for some `k ≥ 0`
    (sound and complete for every step, offset and position);
  * `[a=v]` and `[a!=v]` need the attribute and are mutually exclusive; `~=` is whole-word membership;
  * `|=`, `^=`, `$=` and `*=` are characterised and never match a missing attribute;
  * `GetByTypes` selects a sub-sequence of the siblings, in order;
  * `:nth-of-type` and `:nth-last-of-type` never match a parentless element;
  * descendant enumeration is bounded by its budget and following siblings are a suffix.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOpsGeneral

open SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementSelectorOps

/-! ## `MatchesNthPosition` -/

/-- Soundness: a match is always of the form `a·k + b` with `k ≥ 0`. -/
theorem matches_nth_sound (p a b : Int) (h : matchesNth p a b = true) : ∃ k : Nat, p = a * k + b := by
  unfold matchesNth at h
  split at h
  · rename_i ha
    subst ha
    exact ⟨0, by simpa using h⟩
  · rename_i ha
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨hs, hm⟩ := h
    obtain ⟨q, hq⟩ := Int.dvd_of_emod_eq_zero hm
    have hq0 : 0 ≤ q := by
      split at hs
      · rename_i hpos
        have hd : 0 ≤ p - b := of_decide_eq_true hs
        rcases Int.lt_or_le q 0 with hneg | hge
        · have : a * q < 0 := Int.mul_neg_of_pos_of_neg hpos hneg
          omega
        · exact hge
      · rename_i hpos
        have hd : p - b ≤ 0 := of_decide_eq_true hs
        rcases Int.lt_or_le q 0 with hneg | hge
        · have : 0 < a * q := Int.mul_pos_of_neg_of_neg (by omega) hneg
          omega
        · exact hge
    refine ⟨q.toNat, ?_⟩
    rw [Int.toNat_of_nonneg hq0]
    omega

/-- Completeness: every position `a·k + b` with `k ≥ 0` matches. -/
theorem matches_nth_complete (a b : Int) (k : Nat) : matchesNth (a * k + b) a b = true := by
  unfold matchesNth
  split
  · rename_i ha; subst ha; simp
  · rename_i ha
    have hd : a * (k : Int) + b - b = a * k := by omega
    simp only [hd, Bool.and_eq_true, beq_iff_eq, Int.mul_emod_right, and_true]
    split
    · exact decide_eq_true (Int.mul_nonneg (by omega) (by omega))
    · exact decide_eq_true (Int.mul_nonpos_of_nonpos_of_nonneg (by omega) (by omega))

theorem matches_nth_iff (p a b : Int) : matchesNth p a b = true ↔ ∃ k : Nat, p = a * k + b :=
  ⟨matches_nth_sound p a b, fun ⟨k, hk⟩ => hk ▸ matches_nth_complete a b k⟩

/-! ## Attribute selectors -/

theorem exact_iff (attr : Option Str) (v : Str) : exact attr v = true ↔ attr = some v := by
  simp [exact]

theorem not_match_iff (attr : Option Str) (v : Str) :
    notMatch attr v = true ↔ ∃ a, attr = some a ∧ a ≠ v := by
  cases attr <;> simp [notMatch]

theorem exact_not_match_exclusive (attr : Option Str) (v : Str) :
    ¬ (exact attr v = true ∧ notMatch attr v = true) := by
  rw [exact_iff, not_match_iff]
  rintro ⟨rfl, a, ha, hne⟩
  cases ha; exact hne rfl

theorem includes_iff (val : List String) (w : String) :
    SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOps.includes val w = true ↔ w ∈ val := by
  simp [SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOps.includes]

theorem dash_matches_iff (a v : Str) :
    dashMatches a v = true ↔ a = v ∨ (v.length < a.length ∧ a[v.length]? = some '-' ∧ a.take v.length = v) := by
  simp [dashMatches, and_assoc]

/-- A dash match always has the selector value as a prefix. -/
theorem dash_matches_prefix (a v : Str) (h : dashMatches a v = true) : List.IsPrefix v a := by
  rcases (dash_matches_iff a v).mp h with h | ⟨_, _, ht⟩
  · subst h; exact List.prefix_refl _
  · rw [← ht]; exact List.take_prefix _ _

theorem attr_op_missing (op : Op) (v : Str) : attrOp op none v = false := by
  unfold attrOp; split <;> rfl

theorem attr_prefix_iff (a v : Str) :
    attrOp .prefixOp (some a) v = true ↔ v ≠ [] ∧ a.take v.length = v := by
  unfold attrOp
  cases v <;> simp

theorem attr_suffix_iff (a v : Str) :
    attrOp .suffix (some a) v = true ↔ v ≠ [] ∧ a.drop (a.length - v.length) = v := by
  unfold attrOp
  cases v <;> simp

/-- `*=` matches whenever the value occurs at some offset; in particular every non-empty prefix. -/
theorem attr_substring_of_prefix (a v : Str) (hv : v ≠ []) (h : a.take v.length = v) :
    attrOp .substring (some a) v = true := by
  unfold attrOp
  cases v with
  | nil => exact absurd rfl hv
  | cons c cs =>
    simp only [List.isEmpty_cons, Bool.false_eq_true, ite_false, isInfix, List.any_eq_true, List.mem_range, beq_iff_eq]
    exact ⟨0, by omega, by simpa using h⟩

theorem attr_dash_iff (a v : Str) :
    attrOp .dash (some a) v = true ↔ v ≠ [] ∧ dashMatches a v = true := by
  unfold attrOp
  cases v <;> simp

/-! ## Structural selectors -/

/-- `GetByTypes` selects a sub-sequence of the siblings, in document order. -/
theorem by_types_aux_sublist (s o : Int) (items seen : List (Nat × Nat)) :
    List.Sublist (byTypesAux s o items seen) (items.map (·.1)) := by
  induction items generalizing seen with
  | nil => exact List.nil_sublist _
  | cons x rest ih =>
    obtain ⟨e, t⟩ := x
    simp only [byTypesAux, List.map_cons]
    split
    · exact (ih _).cons_cons e
    · exact (ih _).cons e

theorem by_types_sublist (items : List (Nat × Nat)) (s o : Int) : List.Sublist (byTypes items s o) (items.map (·.1)) :=
  by_types_aux_sublist s o items []

theorem nth_type_parentless (e : Nat) (s o : Int) (fromEnd : Bool) : nthType e none s o fromEnd = false := rfl

theorem nth_type_iff (e : Nat) (sib : List (Nat × Nat)) (s o : Int) :
    nthType e (some sib) s o false = true ↔ e ∈ byTypes sib s o := by
  simp [nthType]

theorem nth_last_type_iff (e : Nat) (sib : List (Nat × Nat)) (s o : Int) :
    nthType e (some sib) s o true = true ↔ e ∈ byTypes sib.reverse s o := by
  simp [nthType]

/-- `:nth-of-type` only ever selects one of the element's siblings. -/
theorem nth_type_member (e : Nat) (sib : List (Nat × Nat)) (s o : Int) (fromEnd : Bool)
    (h : nthType e (some sib) s o fromEnd = true) : e ∈ sib.map (·.1) := by
  cases fromEnd
  · exact (by_types_sublist sib s o).subset ((nth_type_iff e sib s o).mp h)
  · have := (by_types_sublist sib.reverse s o).subset ((nth_last_type_iff e sib s o).mp h)
    simpa using this

theorem first_child_iff (e : Nat) (sib : List Nat) : firstChild e (some sib) = true ↔ sib.head? = some e := by
  simp [firstChild]

theorem first_child_parentless (e : Nat) : firstChild e none = true := rfl

/-- Descendant enumeration never yields more elements than its budget. -/
theorem descendants_bounded (fuel : Nat) (ts : List Tree) : (descendants fuel ts).length ≤ fuel := by
  induction fuel generalizing ts with
  | zero => simp [descendants]
  | succ n ih =>
    cases ts with
    | nil => simp [descendants]
    | cons t rest =>
      obtain ⟨i, cs⟩ := t
      simp only [descendants, List.length_cons]
      have := ih (cs ++ rest)
      omega

theorem descendants_bounded_impl (fuel : Nat) (ts : List Tree) : (descendants fuel ts).length ≤ fuel :=
  descendants_bounded fuel ts

/-- Following siblings are a suffix of the sibling list. -/
theorem after_self_suffix (e : Nat) (sib : List Nat) : List.IsSuffix (afterSelf e (some sib)) sib := by
  simp only [afterSelf]
  exact List.drop_suffix _ _

theorem after_self_parentless (e : Nat) : afterSelf e none = [] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExSvgElementOps"
  let f := "src/Svg.Custom/Compatibility/ExSvgElementOps.cs"
  let r := ["styling.StylingWithCSS"]
  [ ⟨``exact_iff, .impl, s, f, "L51-L54", r, "[a=v] matches exactly elements whose attribute equals v."⟩,
    ⟨``not_match_iff, .impl, s, f, "L56-L59", r, "[a!=v] needs the attribute with another value."⟩,
    ⟨``exact_not_match_exclusive, .impl, s, f, "L56-L59", r, "[a=v] and [a!=v] never both match."⟩,
    ⟨``nth_type_iff, .impl, s, f, "L61-L64", r, ":nth-of-type is membership in GetByTypes over the siblings."⟩,
    ⟨``nth_type_parentless, .impl, s, f, "L61-L64", r, ":nth-of-type never matches a parentless element."⟩,
    ⟨``nth_last_type_iff, .impl, s, f, "L66-L69", r, ":nth-last-of-type uses the reversed siblings."⟩,
    ⟨``includes_iff, .impl, s, f, "L71-L75", r, "[a~=v] is whole-word membership."⟩,
    ⟨``attr_prefix_iff, .impl, s, f, "L84-L89", r, "[a^=v] is characterised; empty values never match."⟩,
    ⟨``attr_suffix_iff, .impl, s, f, "L91-L96", r, "[a$=v] is characterised; empty values never match."⟩,
    ⟨``attr_substring_of_prefix, .impl, s, f, "L98-L103", r, "[a*=v] matches every non-empty prefix value."⟩,
    ⟨``attr_op_missing, .impl, s, f, "L98-L103", r, "Substring-style selectors never match a missing attribute."⟩,
    ⟨``first_child_iff, .impl, s, f, "L105-L108", r, ":first-child matches exactly the first sibling."⟩,
    ⟨``first_child_parentless, .impl, s, f, "L105-L108", r, "Parentless elements are first children."⟩,
    ⟨``dash_matches_iff, .impl, s, f, "L179-L185", r, "|= matches the value or the value followed by a dash."⟩,
    ⟨``dash_matches_prefix, .impl, s, f, "L179-L185", r, "A |= match always has the value as a prefix."⟩,
    ⟨``attr_dash_iff, .impl, s, f, "L179-L185", r, "[a|=v] never matches an empty value."⟩,
    ⟨``by_types_sublist, .impl, s, f, "L187-L209", r, "GetByTypes selects siblings in order."⟩,
    ⟨``nth_type_member, .impl, s, f, "L187-L209", r, ":nth-of-type only selects siblings."⟩,
    ⟨``matches_nth_iff, .impl, s, f, "L211-L220", r,
      "MatchesNthPosition holds exactly for positions a*k+b with k >= 0, for every a and b."⟩,
    ⟨``matches_nth_sound, .impl, s, f, "L211-L220", r, "Every nth match is of the form a*k+b."⟩,
    ⟨``descendants_bounded, .memory, s, f, "L222-L241", [], "Descendant enumeration is bounded by its budget."⟩,
    ⟨``descendants_bounded_impl, .impl, s, f, "L222-L241", r, "Descendant enumeration terminates within its budget."⟩,
    ⟨``after_self_suffix, .impl, s, f, "L243-L248", r, "Following siblings are a suffix of the siblings."⟩,
    ⟨``after_self_parentless, .impl, s, f, "L243-L248", r, "Parentless elements have no following siblings."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOpsGeneral
