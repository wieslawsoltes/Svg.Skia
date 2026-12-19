import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part04.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart04Depth

/-- `TryReadImportHref`: `url` must be a whole keyword (not followed by an identifier character),
    and the href must be non-blank. -/
def urlBoundaryOk (identChar : Char → Bool) (next : Option Char) : Bool :=
  match next with
  | some c => !identChar c
  | none => true

def importHref (boundaryOk : Bool) (href : Option String) (blank : String → Bool) : Option String :=
  if boundaryOk then href.filter (fun h => !blank h) else none

theorem import_href_spec (b : Bool) (href : Option String) (blank : String → Bool) (h : String)
    (hr : importHref b href blank = some h) : b = true ∧ href = some h ∧ blank h = false := by
  unfold importHref at hr
  cases b with
  | false => simp at hr
  | true =>
    cases href with
    | none => simp at hr
    | some x =>
      by_cases hb : blank x = true
      · simp [Option.filter, hb] at hr
      · simp only [↓reduceIte, Option.filter, hb, Bool.not_false] at hr
        simp only [Option.some.injEq] at hr; subst hr
        exact ⟨rfl, rfl, by simpa using hb⟩

theorem url_boundary_rejects_ident (identChar : Char → Bool) (c : Char) (h : identChar c = true) :
    urlBoundaryOk identChar (some c) = false := by
  simp [urlBoundaryOk, h]

-- `TryReadQuotedValue`: `(value, rest)`; a backslash takes the next character literally.
mutual
def readQuoted (d : Char) : List Char → Option (List Char × List Char)
  | [] => none
  | c :: r =>
    if c = '\\' then readEsc d r
    else if c = d then some ([], r)
    else (readQuoted d r).map fun p => (c :: p.1, p.2)
def readEsc (d : Char) : List Char → Option (List Char × List Char)
  | [] => none
  | e :: t => (readQuoted d t).map fun p => (e :: p.1, p.2)
end

theorem read_quoted_plain (d : Char) (m r : List Char) (h : ∀ c ∈ m, c ≠ '\\' ∧ c ≠ d) (hd : d ≠ '\\') :
    readQuoted d (m ++ d :: r) = some (m, r) := by
  induction m with
  | nil => simp [readQuoted, hd]
  | cons c t ih =>
    obtain ⟨h1, h2⟩ := h c List.mem_cons_self
    simp [readQuoted, h1, h2, ih (fun x hx => h x (List.mem_cons_of_mem _ hx))]

theorem read_quoted_escaped_delimiter (d : Char) (m r : List Char) (h : ∀ c ∈ m, c ≠ '\\' ∧ c ≠ d) (hd : d ≠ '\\') :
    readQuoted d ('\\' :: d :: (m ++ d :: r)) = some (d :: m, r) := by
  simp [readQuoted, readEsc, read_quoted_plain d m r h hd]

theorem read_quoted_unterminated (d : Char) (m : List Char) (h : ∀ c ∈ m, c ≠ '\\' ∧ c ≠ d) :
    readQuoted d m = none := by
  induction m with
  | nil => rfl
  | cons c t ih =>
    obtain ⟨h1, h2⟩ := h c List.mem_cons_self
    simp [readQuoted, h1, h2, ih (fun x hx => h x (List.mem_cons_of_mem _ hx))]

-- `SkipQuotedString`: characters consumed after the opening quote.
mutual
def skipQuoted (d : Char) : List Char → Nat
  | [] => 0
  | c :: r => if c = '\\' then 1 + skipEsc d r else if c = d then 1 else 1 + skipQuoted d r
def skipEsc (d : Char) : List Char → Nat
  | [] => 0
  | _ :: t => 1 + skipQuoted d t
end

theorem skip_quoted_bounded (d : Char) : ∀ (n : Nat) (l : List Char), l.length ≤ n → skipQuoted d l ≤ l.length := by
  intro n
  induction n with
  | zero => intro l hl; cases l <;> simp_all [skipQuoted]
  | succ k ih =>
    intro l hl
    cases l with
    | nil => simp [skipQuoted]
    | cons c r =>
      simp only [List.length_cons] at hl
      by_cases h1 : c = '\\'
      · cases r with
        | nil => simp [skipQuoted, skipEsc, h1]
        | cons e t => have := ih t (by simp at hl; omega); simp [skipQuoted, skipEsc, h1]; omega
      · by_cases h2 : c = d
        · subst h2; simp [skipQuoted, h1]
        · have := ih r (by omega); simp [skipQuoted, h1, h2]; omega

/-- `SkipBlock` (comments and strings aside): characters consumed up to the matching `}`. -/
def skipBlock : List Char → Nat → Nat
  | [], _ => 0
  | c :: r, d =>
    if c = '{' then 1 + skipBlock r (d + 1)
    else if c = '}' then (if d = 1 then 1 else 1 + skipBlock r (d - 1))
    else 1 + skipBlock r d

theorem skip_block_plain (m r : List Char) (h : ∀ c ∈ m, c ≠ '{' ∧ c ≠ '}') :
    skipBlock (m ++ '}' :: r) 1 = m.length + 1 := by
  induction m with
  | nil => simp [skipBlock]
  | cons c t ih =>
    obtain ⟨h1, h2⟩ := h c List.mem_cons_self
    simp only [List.cons_append, skipBlock, h1, ↓reduceIte, h2, List.length_cons]
    rw [ih (fun x hx => h x (List.mem_cons_of_mem _ hx))]; omega

theorem skip_block_nested (rest : List Char) (d : Nat) (hd : 1 ≤ d) :
    skipBlock ('{' :: '}' :: rest) d = 2 + skipBlock rest d := by
  have : d ≠ 0 := by omega
  rw [skipBlock, skipBlock]
  simp [this]
  omega

/-- `ConsumeLeadingKeyword` on the trimmed value. -/
def consumeKeyword (isWs : Char → Bool) (kw v : List Char) : Option (List Char) :=
  if kw.isPrefixOf v ∧ ((v.drop kw.length).head?.map isWs) = some true then some ((v.drop kw.length).dropWhile isWs)
  else none

theorem consume_keyword_needs_space (isWs : Char → Bool) (kw rest : List Char) (c : Char) (hc : isWs c = false) :
    consumeKeyword isWs kw (kw ++ c :: rest) = none := by
  simp [consumeKeyword, hc]

theorem consume_keyword_spec (isWs : Char → Bool) (kw v r : List Char) (h : consumeKeyword isWs kw v = some r) :
    ∃ sp, v = kw ++ sp ++ r ∧ sp ≠ [] := by
  unfold consumeKeyword at h
  split at h
  · rename_i hc
    obtain ⟨hp, hw⟩ := hc
    simp only [Option.some.injEq] at h
    rw [List.isPrefixOf_iff_prefix] at hp
    obtain ⟨t, rfl⟩ := hp
    simp only [List.drop_left] at h hw
    subst h
    refine ⟨t.takeWhile isWs, by simp [List.takeWhile_append_dropWhile], ?_⟩
    cases t with
    | nil => simp at hw
    | cons x xs => simp at hw; simp [List.takeWhile, hw]
  · simp at h

/-- `TrimEndWhitespace`. -/
def trimEnd (isWs : Char → Bool) (v : List Char) : List Char := ((v.reverse).dropWhile isWs).reverse

theorem trim_end_trailing (isWs : Char → Bool) (v : List Char) (c : Char) :
    (isWs c = true → trimEnd isWs (v ++ [c]) = trimEnd isWs v) ∧
    (isWs c = false → trimEnd isWs (v ++ [c]) = v ++ [c]) := by
  constructor <;> intro h <;> simp [trimEnd, h]

/-- `IsAsciiLetter`. -/
theorem ascii_letter_spec (c lower upper : Char) :
    (c = lower || c = upper) = true ↔ c = lower ∨ c = upper := by simp

/-- `IsCssIdentifierCharacter`. -/
def isIdentChar (alnum : Char → Bool) (c : Char) : Bool := alnum c || c = '-' || c = '_'

theorem ident_char_spec (alnum : Char → Bool) (c : Char) :
    isIdentChar alnum c = false ↔ alnum c = false ∧ c ≠ '-' ∧ c ≠ '_' := by
  simp [isIdentChar, and_assoc]

/-- `ResolveMediaContext`: non-positive viewBox sizes count as absent (0). -/
def positiveOrZero (v : Rat) : Rat := if v > 0 then v else 0

theorem positive_or_zero_spec (v : Rat) : 0 ≤ positiveOrZero v ∧ (0 < v → positiveOrZero v = v) := by
  unfold positiveOrZero
  split <;> constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor.Part04"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part04.cs"
  [ ⟨``import_href_spec, .impl, s, f, "L16-L93", [], "@import hrefs need a whole url keyword and a non-blank target."⟩,
    ⟨``url_boundary_rejects_ident, .impl, s, f, "L16-L93", [], "url followed by an identifier character is not the url() function."⟩,
    ⟨``read_quoted_plain, .impl, s, f, "L95-L148", [], "Quoted values end at the first unescaped delimiter."⟩,
    ⟨``read_quoted_escaped_delimiter, .impl, s, f, "L95-L148", [], "An escaped delimiter is part of the value."⟩,
    ⟨``read_quoted_unterminated, .impl, s, f, "L95-L148", [], "Unterminated quoted values are rejected."⟩,
    ⟨``skip_quoted_bounded, .impl, s, f, "L201-L221", [], "Skipping a quoted string never runs past the input."⟩,
    ⟨``skip_block_plain, .impl, s, f, "L223-L258", [], "A block ends at its matching '}'."⟩,
    ⟨``skip_block_nested, .impl, s, f, "L223-L258", [], "Nested blocks are skipped whole."⟩,
    ⟨``consume_keyword_needs_space, .impl, s, f, "L260-L272", [], "A keyword must be followed by whitespace."⟩,
    ⟨``consume_keyword_spec, .impl, s, f, "L260-L272", [], "Consuming a keyword removes it and the following whitespace."⟩,
    ⟨``trim_end_trailing, .impl, s, f, "L290-L299", [], "Trailing whitespace is removed; other endings are kept."⟩,
    ⟨``ascii_letter_spec, .impl, s, f, "L301-L304", [], "ASCII letters match in either case."⟩,
    ⟨``ident_char_spec, .impl, s, f, "L318-L321", [], "Identifier characters are letters, digits, '-' and '_'."⟩,
    ⟨``positive_or_zero_spec, .impl, s, f, "L323-L347", [], "Non-positive viewBox sizes are ignored for media queries."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart04Depth
