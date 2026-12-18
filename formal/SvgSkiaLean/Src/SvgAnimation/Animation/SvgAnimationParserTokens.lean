import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationParser.cs — trimming, tokens and keyword matching

  Character-list models of `Trim`, `TrimSeparators`, `IsSeparator`, `FindSeparatorIndex`,
  `TryReadSeparatedToken`, `SplitSemicolonList`, `TryGetSemicolonSegment`, `TryGetTrimmedString`,
  `ToLowerAscii`, `EqualsAsciiIgnoreCase` and `TryStripSuffixIgnoreCase`. `char.IsWhiteSpace` is
  modelled by an arbitrary predicate `ws`, so the laws hold for any whitespace classification.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserTokens

/-- `Trim`: drop leading and trailing whitespace. -/
def trim (ws : Char → Bool) (l : List Char) : List Char := ((l.dropWhile ws).reverse.dropWhile ws).reverse

theorem drop_while_append (p : Char → Bool) :
    ∀ (pre core : List Char), (∀ c ∈ pre, p c = true) → (∀ x, core.head? = some x → p x = false) →
      (pre ++ core).dropWhile p = core
  | [], [], _, _ => rfl
  | [], x :: xs, _, hc => by simp [hc x rfl]
  | y :: ys, core, hp, hc => by
    simp only [List.cons_append, List.dropWhile, hp y (by simp)]
    exact drop_while_append p ys core (fun c h => hp c (by simp [h])) hc

/-- `Trim` returns exactly the core between leading and trailing whitespace runs, when the core
    starts and ends with non-whitespace. -/
theorem trim_characterisation (ws : Char → Bool) (pre core post : List Char)
    (hpre : ∀ c ∈ pre, ws c = true) (hpost : ∀ c ∈ post, ws c = true)
    (hfirst : ∀ x, core.head? = some x → ws x = false)
    (hlast : ∀ x, core.getLast? = some x → ws x = false) (hne : core ≠ []) :
    trim ws (pre ++ core ++ post) = core := by
  unfold trim
  rw [List.append_assoc, drop_while_append ws pre (core ++ post) hpre]
  · rw [List.reverse_append, drop_while_append ws post.reverse core.reverse (by simpa using hpost)]
    · simp
    · intro x hx; apply hlast; rw [List.head?_reverse] at hx; exact hx
  · intro x hx
    cases core with
    | nil => exact absurd rfl hne
    | cons c cs => simp at hx; subst hx; exact hfirst c rfl

/-- All-whitespace text trims to the empty text (so `TryGetTrimmedString` fails on it). -/
theorem trim_all_ws (ws : Char → Bool) (l : List Char) (h : ∀ c ∈ l, ws c = true) : trim ws l = [] := by
  unfold trim
  have : l.dropWhile ws = [] := by
    have := drop_while_append ws l [] h (by simp); simpa using this
  simp [this]


/-- `TryGetTrimmedString`: the trimmed text when it is non-empty. -/
def tryGetTrimmed (ws : Char → Bool) (l : List Char) : Option (List Char) :=
  let t := trim ws l
  if t.isEmpty then none else some t

theorem try_get_trimmed_spec (ws : Char → Bool) (l t : List Char) :
    tryGetTrimmed ws l = some t ↔ t = trim ws l ∧ t ≠ [] := by
  unfold tryGetTrimmed
  by_cases h : (trim ws l).isEmpty
  · simp [h]; intro ht; subst ht; simpa using h
  · simp [h]; constructor
    · intro e; subst e; exact ⟨rfl, by simpa using h⟩
    · intro ⟨e, _⟩; exact e.symm

/-- `IsSeparator`. -/
def isSep (seps : List Char) (c : Char) : Bool := seps.contains c

theorem is_sep_iff (seps : List Char) (c : Char) : isSep seps c = true ↔ c ∈ seps := by
  simp [isSep]

/-- `FindSeparatorIndex`: index of the first separator. -/
def findSep (seps : List Char) : List Char → Option Nat
  | [] => none
  | c :: cs => if isSep seps c then some 0 else (findSep seps cs).map (· + 1)

theorem find_sep_spec (seps : List Char) :
    ∀ (l : List Char) (i : Nat), findSep seps l = some i →
      (∃ c, l[i]? = some c ∧ isSep seps c = true) ∧ ∀ j < i, ∀ c, l[j]? = some c → isSep seps c = false
  | [], _, h => by simp [findSep] at h
  | c :: cs, i, h => by
    unfold findSep at h
    by_cases hc : isSep seps c
    · simp [hc] at h; subst h
      exact ⟨⟨c, rfl, hc⟩, fun j hj => by omega⟩
    · simp [hc] at h
      obtain ⟨k, hk, rfl⟩ := h
      obtain ⟨⟨d, hd, hds⟩, hbefore⟩ := find_sep_spec seps cs k hk
      refine ⟨⟨d, by simpa using hd, hds⟩, fun j hj e he => ?_⟩
      cases j with
      | zero => simp at he; subst he; simpa using hc
      | succ j => simp at he; exact hbefore j (by omega) e he

theorem find_sep_none (seps : List Char) :
    ∀ l : List Char, findSep seps l = none → ∀ c ∈ l, isSep seps c = false
  | [], _ => by simp
  | c :: cs, h => by
    unfold findSep at h
    by_cases hc : isSep seps c
    · simp [hc] at h
    · simp [hc] at h
      intro d hd; simp at hd
      rcases hd with rfl | hd
      · simpa using hc
      · exact find_sep_none seps cs h d hd

/-- `TrimSeparators` leaves text that does not start with a separator. -/
theorem trim_separators_head (seps : List Char) (l : List Char) (c : Char)
    (h : (l.dropWhile (isSep seps)).head? = some c) : isSep seps c = false := by
  induction l with
  | nil => simp at h
  | cons x xs ih =>
    by_cases hx : isSep seps x
    · simp [List.dropWhile, hx] at h; exact ih h
    · simp [List.dropWhile, hx] at h; subst h; simpa using hx

/-- Repeated `TryReadSeparatedToken` (`cur` = the reversed current token). -/
def tokensAux (seps : List Char) : List Char → List Char → List (List Char)
  | [], cur => if cur.isEmpty then [] else [cur.reverse]
  | c :: cs, cur =>
    if isSep seps c then (if cur.isEmpty then [] else [cur.reverse]) ++ tokensAux seps cs []
    else tokensAux seps cs (c :: cur)

def tokens (seps : List Char) (l : List Char) : List (List Char) := tokensAux seps l []

/-- Every token read is non-empty and contains no separator. -/
theorem tokens_well_formed (seps : List Char) :
    ∀ (l cur : List Char), (∀ c ∈ cur, isSep seps c = false) →
      ∀ t ∈ tokensAux seps l cur, t ≠ [] ∧ ∀ c ∈ t, isSep seps c = false
  | [], cur, hcur => by
    intro t ht
    unfold tokensAux at ht
    by_cases he : cur.isEmpty
    · simp [he] at ht
    · simp [he] at ht; subst ht
      exact ⟨by simpa using he, fun c hc => hcur c (by simpa using hc)⟩
  | c :: cs, cur, hcur => by
    intro t ht
    unfold tokensAux at ht
    by_cases hc : isSep seps c
    · simp only [hc, ite_true, List.mem_append] at ht
      rcases ht with ht | ht
      · by_cases he : cur.isEmpty
        · simp [he] at ht
        · simp [he] at ht; subst ht
          exact ⟨by simpa using he, fun d hd => hcur d (by simpa using hd)⟩
      · exact tokens_well_formed seps cs [] (by simp) t ht
    · simp only [hc] at ht
      exact tokens_well_formed seps cs (c :: cur)
        (fun d hd => by simp at hd; rcases hd with rfl | hd; simpa using hc; exact hcur d hd) t ht

/-- `SplitSemicolonList`: trimmed non-empty `;`-separated items. -/
def splitSemicolon (ws : Char → Bool) (l : List Char) : List (List Char) :=
  ((tokens [';'] l).map (trim ws)).filter (fun t => !t.isEmpty)

theorem split_semicolon_items (ws : Char → Bool) (l : List Char) :
    ∀ t ∈ splitSemicolon ws l, t ≠ [] ∧ ';' ∉ t := by
  intro t ht
  simp only [splitSemicolon, List.mem_filter, List.mem_map, Bool.not_eq_true', List.isEmpty_eq_false_iff] at ht
  obtain ⟨⟨u, hu, rfl⟩, hne⟩ := ht
  refine ⟨hne, fun hmem => ?_⟩
  have hwf := (tokens_well_formed [';'] l [] (by simp) u hu).2
  -- trim only removes characters, so `;` would already be in `u`
  have hsub : ∀ c ∈ trim ws u, c ∈ u := by
    intro c hc; unfold trim at hc
    have h1 := List.mem_reverse.mp hc
    have h2 := (List.dropWhile_sublist _).subset h1
    have h3 := List.mem_reverse.mp h2
    exact (List.dropWhile_sublist _).subset h3
  have := hwf ';' (hsub ';' hmem)
  simp [isSep] at this

/-- `TryGetSemicolonSegment`: the `i`-th trimmed non-empty item. -/
def segment (ws : Char → Bool) (l : List Char) (i : Nat) : Option (List Char) := (splitSemicolon ws l)[i]?

theorem segment_is_item (ws : Char → Bool) (l : List Char) (i : Nat) (t : List Char)
    (h : segment ws l i = some t) : t ∈ splitSemicolon ws l := by
  unfold segment at h; exact List.mem_of_getElem? h

/-- `ToLowerAscii`. -/
def lowerAscii (c : Char) : Char := if 'A' ≤ c ∧ c ≤ 'Z' then Char.ofNat (c.toNat + 32) else c

/-- `EqualsAsciiIgnoreCase`. -/
def eqIgnoreCase : List Char → List Char → Bool
  | [], [] => true
  | a :: as, b :: bs => lowerAscii a == lowerAscii b && eqIgnoreCase as bs
  | _, _ => false

theorem eq_ignore_case_iff : ∀ a b : List Char, eqIgnoreCase a b = true ↔ a.map lowerAscii = b.map lowerAscii
  | [], [] => by simp [eqIgnoreCase]
  | [], _ :: _ => by simp [eqIgnoreCase]
  | _ :: _, [] => by simp [eqIgnoreCase]
  | x :: xs, y :: ys => by simp [eqIgnoreCase, eq_ignore_case_iff xs ys]

theorem eq_ignore_case_refl (a : List Char) : eqIgnoreCase a a = true := (eq_ignore_case_iff a a).2 rfl

theorem eq_ignore_case_symm (a b : List Char) (h : eqIgnoreCase a b = true) : eqIgnoreCase b a = true :=
  (eq_ignore_case_iff b a).2 ((eq_ignore_case_iff a b).1 h).symm

theorem eq_ignore_case_length (a b : List Char) (h : eqIgnoreCase a b = true) : a.length = b.length := by
  have := congrArg List.length ((eq_ignore_case_iff a b).1 h); simpa using this

theorem lower_ascii_case_vectors :
    eqIgnoreCase "Indefinite".toList "indefinite".toList = true ∧ eqIgnoreCase "CLICK".toList "click".toList = true ∧
    eqIgnoreCase "click".toList "clack".toList = false := by decide

/-- `TryStripSuffixIgnoreCase`. -/
def stripSuffix (value suffix : List Char) : Option (List Char) :=
  if value.length < suffix.length then none
  else if eqIgnoreCase (value.drop (value.length - suffix.length)) suffix
    then some (value.take (value.length - suffix.length)) else none

theorem strip_suffix_spec (value suffix rest : List Char) (h : stripSuffix value suffix = some rest) :
    value = rest ++ value.drop (value.length - suffix.length) ∧
    eqIgnoreCase (value.drop (value.length - suffix.length)) suffix = true := by
  unfold stripSuffix at h
  split at h
  · simp at h
  · split at h
    · rename_i _ he; simp at h; subst h; exact ⟨(List.take_append_drop _ _).symm, he⟩
    · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationParser"
  let f := "src/Svg.Animation/Animation/SvgAnimationParser.cs"
  [ ⟨``trim_characterisation, .impl, s, f, "L878-L896", ["animate.TimingAttributes"],
      "Trim returns exactly the text between the leading and trailing whitespace runs."⟩,
    ⟨``trim_all_ws, .impl, s, f, "L878-L896", [], "Trimming all-whitespace text yields empty text."⟩,
    ⟨``try_get_trimmed_spec, .impl, s, f, "L33-L52", [],
      "TryGetTrimmedString succeeds exactly with the non-empty trimmed text."⟩,
    ⟨``is_sep_iff, .impl, s, f, "L911-L922", [], "IsSeparator is membership in the separator set."⟩,
    ⟨``find_sep_spec, .impl, s, f, "L865-L876", [],
      "FindSeparatorIndex returns the index of the first separator; everything before it is not one."⟩,
    ⟨``find_sep_none, .impl, s, f, "L865-L876", [], "FindSeparatorIndex returns -1 only when no separator occurs."⟩,
    ⟨``trim_separators_head, .impl, s, f, "L898-L909", [], "TrimSeparators leaves text not starting with a separator."⟩,
    ⟨``tokens_well_formed, .impl, s, f, "L843-L863", ["animate.ValueAttributes"],
      "TryReadSeparatedToken yields non-empty tokens without separators."⟩,
    ⟨``split_semicolon_items, .impl, s, f, "L54-L73", ["animate.ValueAttributes", "attribute.values"],
      "SplitSemicolonList yields non-empty trimmed items containing no semicolon."⟩,
    ⟨``segment_is_item, .impl, s, f, "L75-L103", ["animate.ValueAttributes"],
      "TryGetSemicolonSegment returns one of the split items (by index)."⟩,
    ⟨``eq_ignore_case_iff, .impl, s, f, "L943-L959", [],
      "EqualsAsciiIgnoreCase compares the ASCII-lower-cased texts."⟩,
    ⟨``eq_ignore_case_symm, .impl, s, f, "L943-L959", [], "EqualsAsciiIgnoreCase is symmetric (and reflexive)."⟩,
    ⟨``lower_ascii_case_vectors, .impl, s, f, "L961-L966", [], "ToLowerAscii lowers only A-Z."⟩,
    ⟨``strip_suffix_spec, .impl, s, f, "L924-L941", [],
      "TryStripSuffixIgnoreCase splits the text into the rest and a case-insensitive copy of the suffix."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserTokens
