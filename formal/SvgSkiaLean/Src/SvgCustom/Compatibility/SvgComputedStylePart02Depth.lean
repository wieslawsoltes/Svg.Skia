import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgComputedStyle.Part02.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStylePart02Depth

/-- Top-level token split shared by `SplitCssColorSpaceTokens` (`slash = true`, `/` is its own
    token) and `SplitCssFilterArgs` (`slash = false`). -/
def nextDepth (c : Char) (d : Nat) : Nat := if c = '(' then d + 1 else if c = ')' ∧ d > 0 then d - 1 else d

def tokens (isWs : Char → Bool) (slash : Bool) : List Char → List Char → Nat → List (List Char)
  | [], cur, _ => if cur = [] then [] else [cur]
  | c :: r, cur, d =>
    if (isWs c = true ∨ (slash = true ∧ c = '/')) ∧ nextDepth c d = 0 then
      (if cur = [] then [] else [cur]) ++ (if slash = true ∧ c = '/' then [['/']] else []) ++
        tokens isWs slash r [] (nextDepth c d)
    else tokens isWs slash r (cur ++ [c]) (nextDepth c d)

theorem tokens_nonempty (isWs : Char → Bool) (slash : Bool) (l cur : List Char) (d : Nat) :
    ∀ t ∈ tokens isWs slash l cur d, t ≠ [] := by
  induction l generalizing cur d with
  | nil => intro t ht; simp only [tokens] at ht; split at ht <;> simp_all
  | cons c r ih =>
    intro t ht
    simp only [tokens] at ht
    split at ht
    · simp only [List.mem_append] at ht
      rcases ht with (ht | ht) | ht
      · split at ht <;> simp_all
      · split at ht <;> simp_all
      · exact ih _ _ t ht
    · exact ih _ _ t ht

/-- `SplitCssColorSpaceTokens`: every token is non-empty. -/
theorem color_space_tokens_nonempty (isWs : Char → Bool) (l : List Char) :
    ∀ t ∈ tokens isWs true l [] 0, t ≠ [] := tokens_nonempty isWs true l [] 0

/-- A run without whitespace, slashes or parentheses is one token. -/
theorem tokens_plain (isWs : Char → Bool) (slash : Bool) (m cur : List Char)
    (h : ∀ c ∈ m, isWs c = false ∧ c ≠ '/' ∧ c ≠ '(' ∧ c ≠ ')') (hne : cur ++ m ≠ []) :
    tokens isWs slash m cur 0 = [cur ++ m] := by
  induction m generalizing cur with
  | nil => simp at hne; simp [tokens, hne]
  | cons c t ih =>
    obtain ⟨h1, h2, h3, h4⟩ := h c List.mem_cons_self
    simp only [tokens, nextDepth, h3, ↓reduceIte, h4, false_and, h1, Bool.false_eq_true, h2, and_false, or_self]
    rw [ih (cur ++ [c]) (fun x hx => h x (List.mem_cons_of_mem _ hx)) (by simp)]
    simp

/-- `SplitCssFilterArgs`: every argument token is non-empty. -/
theorem filter_args_nonempty (isWs : Char → Bool) (l : List Char) :
    ∀ t ∈ tokens isWs false l [] 0, t ≠ [] := tokens_nonempty isWs false l [] 0

/-- `TryConsumeCssUrl` scan: position just after the first unquoted `)`. -/
def consumeUrl : List Char → Option Char → Nat → Option Nat
  | [], _, _ => none
  | c :: r, some q, i => consumeUrl r (if c = q then none else some q) (i + 1)
  | c :: r, none, i =>
    if c = '"' ∨ c = '\'' then consumeUrl r (some c) (i + 1)
    else if c = ')' then some (i + 1)
    else consumeUrl r none (i + 1)

/-- A consumed url() always advances the index (callers make progress). -/
theorem consume_url_advances (l : List Char) (q : Option Char) (i j : Nat) (h : consumeUrl l q i = some j) : i < j := by
  induction l generalizing q i with
  | nil => simp [consumeUrl] at h
  | cons c r ih =>
    cases q with
    | some q' => have := ih _ _ h; omega
    | none =>
      simp only [consumeUrl] at h
      split at h
      · have := ih _ _ h; omega
      · split at h
        · simp at h; omega
        · have := ih _ _ h; omega

/-- `IsValidUrlReference` on the inner text: quotes are removed and the rest must be non-empty. -/
def unquote : List Char → List Char
  | q :: r => if (q = '"' ∨ q = '\'') ∧ r.getLast? = some q then r.dropLast else q :: r
  | [] => []

def validUrl (prefixOk suffixOk : Bool) (inner : List Char) (uriOk : List Char → Bool) : Bool :=
  prefixOk && suffixOk && !(unquote inner).isEmpty && uriOk (unquote inner)

theorem valid_url_empty_quotes (q : Char) (hq : q = '"' ∨ q = '\'') (uriOk : List Char → Bool) :
    validUrl true true [q, q] uriOk = false := by
  have hu : unquote [q, q] = [] := by
    have hc : (q = '"' ∨ q = '\'') ∧ [q].getLast? = some q := ⟨hq, rfl⟩
    simp only [unquote, hc, and_self, ↓reduceIte]
    rfl
  simp [validUrl, hu]

theorem valid_url_needs_prefix (s : Bool) (inner : List Char) (uriOk : List Char → Bool) :
    validUrl false s inner uriOk = false := by
  simp [validUrl]

/-- `IsCssIdentifier` on lower-cased values. -/
theorem css_identifier_spec (v : String) (expected : List String) :
    expected.any (· == v) = true ↔ v ∈ expected := by
  simp only [List.any_eq_true, beq_iff_eq]
  constructor
  · rintro ⟨x, hx, rfl⟩; exact hx
  · intro h; exact ⟨v, h, rfl⟩

/-- `IsFinite`. -/
inductive F | finite (r : Rat) | nan | inf

def isFinite : F → Bool
  | .finite _ => true
  | _ => false

theorem is_finite_spec (x : F) : isFinite x = false ↔ x = .nan ∨ x = .inf := by
  cases x <;> simp [isFinite]

/-- `IsCssWideKeyword` on the trimmed, lower-cased value. -/
def isWide (v : String) : Bool := v ∈ ["initial", "inherit", "unset", "revert", "revert-layer"]

theorem is_wide_spec (v : String) :
    isWide v = true ↔ v = "initial" ∨ v = "inherit" ∨ v = "unset" ∨ v = "revert" ∨ v = "revert-layer" := by
  simp [isWide]

/-- `IsKnownLengthFunction` on the lower-cased value. -/
def isLengthFunction (v : List Char) : Bool :=
  "calc(".toList.isPrefixOf v || "min(".toList.isPrefixOf v || "max(".toList.isPrefixOf v || "clamp(".toList.isPrefixOf v

/-- Values without `(` are never length functions. -/
theorem length_function_needs_paren (v : List Char) (h : '(' ∉ v) : isLengthFunction v = false := by
  have key : ∀ p : List Char, '(' ∈ p → p.isPrefixOf v = false := by
    intro p hp
    rw [Bool.eq_false_iff]
    intro hpre
    rw [List.isPrefixOf_iff_prefix] at hpre
    exact h (hpre.subset hp)
  simp only [isLengthFunction, Bool.or_eq_false_iff]
  refine ⟨⟨⟨key _ (by decide), key _ (by decide)⟩, key _ (by decide)⟩, key _ (by decide)⟩

/-- `ContainsCssWhitespace`. -/
theorem contains_whitespace_spec (isWs : Char → Bool) (v : List Char) :
    v.any isWs = true ↔ ∃ c ∈ v, isWs c = true := by
  simp

/-- `TryParseWhiteSpace`: shorthand split, then longhand combination. -/
theorem parse_white_space_spec {L W : Type} (split : String → Option L) (combine : L → Option W) (v : String) (w : W) :
    (split v).bind combine = some w ↔ ∃ l, split v = some l ∧ combine l = some w := by
  cases split v <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle.Part02"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.Part02.cs"
  [ ⟨``color_space_tokens_nonempty, .impl, s, f, "L13-L58", [], "Colour component tokens are never empty."⟩,
    ⟨``tokens_plain, .impl, s, f, "L13-L58", [], "A run without separators is a single token."⟩,
    ⟨``filter_args_nonempty, .impl, s, f, "L102-L143", [], "Filter argument tokens are never empty."⟩,
    ⟨``consume_url_advances, .impl, s, f, "L145-L198", [], "Consuming url() always advances the scan index."⟩,
    ⟨``valid_url_empty_quotes, .impl, s, f, "L248-L263", [], "url(\"\") is not a valid reference."⟩,
    ⟨``valid_url_needs_prefix, .impl, s, f, "L248-L263", [], "References must start with url(."⟩,
    ⟨``css_identifier_spec, .impl, s, f, "L292-L303", [], "An identifier matches exactly when it is one of the expected keywords."⟩,
    ⟨``is_finite_spec, .impl, s, f, "L305-L306", [], "NaN and infinities are not finite."⟩,
    ⟨``is_wide_spec, .impl, s, f, "L313-L321", [], "Exactly the five CSS-wide keywords are recognised."⟩,
    ⟨``length_function_needs_paren, .impl, s, f, "L323-L329", [], "Values without '(' are never length functions."⟩,
    ⟨``contains_whitespace_spec, .impl, s, f, "L338-L349", [], "Whitespace detection finds any whitespace character."⟩,
    ⟨``parse_white_space_spec, .impl, s, f, "L432-L441", [], "white-space parses exactly when its longhands parse and combine."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStylePart02Depth
