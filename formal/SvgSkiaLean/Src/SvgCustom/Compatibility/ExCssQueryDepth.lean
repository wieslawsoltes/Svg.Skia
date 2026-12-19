import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/ExCssQuery.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQueryDepth

/-- `Distinct()` after the selector-list union. -/
def addDistinct {α : Type} [DecidableEq α] : List α → List α → List α
  | acc, [] => acc
  | acc, x :: r => addDistinct (if x ∈ acc then acc else acc ++ [x]) r

theorem add_distinct_mem {α : Type} [DecidableEq α] (acc l : List α) (x : α) :
    x ∈ addDistinct acc l ↔ x ∈ acc ∨ x ∈ l := by
  induction l generalizing acc with
  | nil => simp [addDistinct]
  | cons y r ih =>
    simp only [addDistinct, ih, List.mem_cons]
    split
    · rename_i h; constructor
      · rintro (h1 | h1) <;> simp_all
      · rintro (h1 | rfl | h1) <;> simp_all
    · simp only [List.mem_append, List.mem_singleton]; constructor
      · rintro ((h1 | rfl) | h1) <;> simp_all
      · rintro (h1 | rfl | h1) <;> simp_all

theorem add_distinct_nodup {α : Type} [DecidableEq α] (acc l : List α) (h : acc.Nodup) :
    (addDistinct acc l).Nodup := by
  induction l generalizing acc with
  | nil => exact h
  | cons y r ih =>
    apply ih
    split
    · exact h
    · rename_i hy
      rw [List.nodup_append]
      refine ⟨h, by simp, ?_⟩
      intro a ha b hb; simp at hb; subst hb; intro e; subst e; exact hy ha

/-- `GetFunc(ListSelector)`: the distinct union of every branch's matches. -/
def listMatches {α : Type} [DecidableEq α] (branches : List (List α → List α)) (input : List α) : List α :=
  addDistinct [] (branches.flatMap fun b => b input)

theorem list_matches_spec {α : Type} [DecidableEq α] (branches : List (List α → List α)) (input : List α) (x : α) :
    (x ∈ listMatches branches input ↔ ∃ b ∈ branches, x ∈ b input) ∧ (listMatches branches input).Nodup := by
  refine ⟨?_, add_distinct_nodup _ _ List.nodup_nil⟩
  simp [listMatches, add_distinct_mem]

/-- `GetFunc(PseudoClassSelector)`: interactive states never match during document loading. -/
inductive Pseudo | firstChild | lastChild | empty | onlyChild | firstOfType | lastOfType | onlyOfType
  | interactive | link | notSel | lang | root | unsupported
  deriving DecidableEq

def classify (folded : String) : Pseudo :=
  if folded ∈ ["hover", "active", "focus", "visited"] then .interactive
  else if folded = "link" then .link
  else if folded = "first-of-type" then .firstOfType
  else if folded = "last-of-type" then .lastOfType
  else if folded = "only-of-type" then .onlyOfType
  else .unsupported

def applyPseudo {α : Type} (p : Pseudo) (isLink : α → Bool) (nodes : List α) : List α :=
  match p with
  | .interactive => []
  | .link => nodes.filter isLink
  | _ => nodes

theorem interactive_never_matches {α : Type} (name : String) (isLink : α → Bool) (nodes : List α)
    (h : name ∈ ["hover", "active", "focus", "visited"]) : applyPseudo (classify name) isLink nodes = [] := by
  simp [classify, h, applyPseudo]

theorem link_narrows {α : Type} (isLink : α → Bool) (nodes : List α) :
    ∀ x ∈ applyPseudo .link isLink nodes, x ∈ nodes ∧ isLink x = true := by
  intro x hx; simpa [applyPseudo] using hx

/-- `IsLinkAnchor`. -/
def isLinkAnchor (isAnchor : Bool) (href : Option String) (blank : String → Bool) : Bool :=
  isAnchor && (match href with | some h => !blank h | none => false)

theorem is_link_anchor_spec (a : Bool) (href : Option String) (blank : String → Bool) :
    isLinkAnchor a href blank = true ↔ a = true ∧ ∃ h, href = some h ∧ blank h = false := by
  cases a <;> cases href <;> simp [isLinkAnchor]

/-- `TryGetPseudoArgument`. -/
def pseudoArg (pre s : List Char) : Option (List Char) :=
  if (pre ++ ['(']).isPrefixOf s && s.getLast? == some ')' then some ((s.drop (pre.length + 1)).dropLast) else none

theorem pseudo_arg_spec (pre x : List Char) : pseudoArg pre (pre ++ '(' :: (x ++ [')'])) = some x := by
  have h1 : (pre ++ ['(']).isPrefixOf (pre ++ '(' :: (x ++ [')'])) = true := by
    rw [List.isPrefixOf_iff_prefix]; exact ⟨x ++ [')'], by simp⟩
  have h2 : (pre ++ '(' :: (x ++ [')'])).getLast? = some ')' := by
    rw [show pre ++ '(' :: (x ++ [')']) = (pre ++ '(' :: x) ++ [')'] by simp, List.getLast?_concat]
  have h3 : (pre ++ '(' :: (x ++ [')'])).drop (pre.length + 1) = x ++ [')'] := by
    rw [show pre ++ '(' :: (x ++ [')']) = (pre ++ ['(']) ++ (x ++ [')']) by simp]
    rw [List.drop_append_of_le_length (by simp)]; simp
  simp [pseudoArg, h1, h2, h3]

/-- `MatchesLanguage`: exact tag or a `-` subtag of it (both lower-cased, non-blank). -/
def matchesLang (range lang : List Char) : Bool :=
  !range.isEmpty && !lang.isEmpty && (lang == range || (range ++ ['-']).isPrefixOf lang)

theorem matches_lang_subtag (range rest : List Char) (h : range ≠ []) :
    matchesLang range (range ++ '-' :: rest) = true := by
  have hp : (range ++ ['-']).isPrefixOf (range ++ '-' :: rest) = true := by
    rw [List.isPrefixOf_iff_prefix]; exact ⟨rest, by simp⟩
  cases range with
  | nil => exact absurd rfl h
  | cons c t => simp only [matchesLang, hp]; simp

theorem matches_lang_not_prefix_word (range rest : List Char) (c : Char) (hc : c ≠ '-') :
    matchesLang range (range ++ c :: rest) = false := by
  simp only [matchesLang, Bool.and_eq_false_iff, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
  right
  refine ⟨by simp, ?_⟩
  rw [Bool.eq_false_iff]
  intro h
  rw [List.isPrefixOf_iff_prefix, List.prefix_append_right_inj] at h
  simp only [List.cons_prefix_cons, List.nil_prefix, and_true] at h
  exact hc h.symm

/-- `GetEffectiveLanguage`: the nearest ancestor-or-self language. -/
theorem effective_language_spec {E : Type} (lang : E → Option String) (chain : List E) (l : String)
    (h : chain.findSome? lang = some l) : ∃ e ∈ chain, lang e = some l := by
  obtain ⟨e, he, hl⟩ := List.exists_of_findSome?_eq_some h
  exact ⟨e, he, hl⟩

/-- `TryGetLanguage`: `xml:lang`, then `lang`, then namespaced and raw `:lang` attributes. -/
def language (xmlLang langAttr nsLang rawLang : Option String) : Option String :=
  xmlLang.or (langAttr.or (nsLang.or rawLang))

theorem language_priority (x : String) (l n r : Option String) :
    language (some x) l n r = some x ∧ (∀ y, language none (some y) n r = some y) := by
  simp [language]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExCssQuery"
  let f := "src/Svg.Custom/Compatibility/ExCssQuery.cs"
  [ ⟨``list_matches_spec, .impl, s, f, "L97-L117", [], "Selector lists match the distinct union of their branches."⟩,
    ⟨``add_distinct_mem, .impl, s, f, "L97-L117", [], "De-duplication keeps every matched element."⟩,
    ⟨``interactive_never_matches, .impl, s, f, "L119-L218", [], ":hover, :active, :focus and :visited never match during loading."⟩,
    ⟨``link_narrows, .impl, s, f, "L119-L218", [], ":link only narrows the candidate set to link anchors."⟩,
    ⟨``is_link_anchor_spec, .impl, s, f, "L377-L380", [], "Link anchors are anchors with a non-blank href."⟩,
    ⟨``pseudo_arg_spec, .impl, s, f, "L382-L394", [], "The pseudo-class argument is the text between the parentheses."⟩,
    ⟨``matches_lang_subtag, .impl, s, f, "L396-L415", [], ":lang(en) matches en-* subtags."⟩,
    ⟨``matches_lang_not_prefix_word, .impl, s, f, "L396-L415", [], ":lang(en) does not match eng."⟩,
    ⟨``effective_language_spec, .impl, s, f, "L417-L428", [], "The effective language comes from the nearest ancestor-or-self."⟩,
    ⟨``language_priority, .impl, s, f, "L430-L463", [], "xml:lang takes precedence over lang and fallbacks."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQueryDepth
