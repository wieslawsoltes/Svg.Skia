import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle*.cs, SvgCssCompatibilityProcessor*.cs — predicates

  Small validation and classification helpers of the CSS compatibility layer: `auto`/`none`
  alternatives, quoted strings, `isolation` serialisation, paint-order completion
  (`AddMissing`), selector/identifier characters, reference-valued properties, media-query
  dimension matching (`MatchesExactDimension`, `MatchesMinimumDimension`), ASCII letter matching,
  `data:` detection and path comparison.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssProcessorPredicates

/-- `IsValidSvgUnitOrAuto` / `IsValidReferenceOrNone`: a keyword or a valid value. -/
def keywordOr (isKeyword isValid : Bool) : Bool := isKeyword || isValid

theorem keyword_or_spec (k v : Bool) : keywordOr k v = true ↔ k = true ∨ v = true := by simp [keywordOr]

/-- `IsQuotedString` on characters. -/
def isQuoted (s : List Char) : Bool :=
  decide (2 ≤ s.length) && ((s.head? == some '\'' && s.getLast? == some '\'') || (s.head? == some '"' && s.getLast? == some '"'))

theorem quoted_wraps (q : Char) (body : List Char) (hq : q = '\'' ∨ q = '"') : isQuoted (q :: body ++ [q]) = true := by
  have hl : (q :: (body ++ [q])).getLast? = some q := by
    rw [← List.cons_append, List.getLast?_append]; simp
  rcases hq with rfl | rfl <;> simp only [isQuoted, List.cons_append] <;> simp [hl]

theorem short_not_quoted (c : Char) : isQuoted [] = false ∧ isQuoted [c] = false := by simp [isQuoted]

/-- `ToCssText(SvgIsolation)`. -/
inductive Isolation | auto | isolate
  deriving DecidableEq, Repr

def isolationText : Isolation → String | .isolate => "isolate" | .auto => "auto"

theorem isolation_text_injective (a b : Isolation) (h : isolationText a = isolationText b) : a = b := by
  cases a <;> cases b <;> simp_all [isolationText]

/-- `AddMissing` (paint-order completion). -/
def addMissing (order : List String) (phase : String) : List String :=
  if order.contains phase then order else order ++ [phase]

theorem add_missing_nodup (order : List String) (p : String) (h : order.Nodup) : (addMissing order p).Nodup := by
  unfold addMissing
  by_cases hc : order.contains p
  · simp only [hc, ↓reduceIte]; exact h
  · simp only [hc, Bool.false_eq_true, ite_false]
    rw [List.nodup_append]; refine ⟨h, by simp, ?_⟩
    intro a ha b hb; simp at hb; subst hb; intro e; subst e; simp_all

theorem add_missing_contains (order : List String) (p : String) : p ∈ addMissing order p := by
  unfold addMissing; by_cases hc : order.contains p <;> simp_all

/-- `IsReferenceStyleProperty` on the lower-cased name. -/
def referenceProperties : List String := ["clip-path", "filter", "marker", "marker-end", "marker-mid", "marker-start", "mask"]

def isReferenceProperty (lowered : String) : Bool := referenceProperties.contains lowered

theorem reference_properties_iff (n : String) : isReferenceProperty n = true ↔ n ∈ referenceProperties := by
  simp [isReferenceProperty]

theorem fill_is_not_reference_property : isReferenceProperty "fill" = false := by decide

/-- `MatchesExactDimension` / `MatchesMinimumDimension` (tolerance 0.001). -/
def matchesExact (requested current : Rat) : Bool := decide (requested - current < 1 / 1000 ∧ current - requested < 1 / 1000)
def matchesMin (requested current : Rat) : Bool := decide (requested ≤ current + 1 / 1000)

theorem matches_exact_symmetric (a b : Rat) : matchesExact a b = matchesExact b a := by
  simp only [matchesExact]; congr 1; exact propext ⟨fun h => ⟨h.2, h.1⟩, fun h => ⟨h.2, h.1⟩⟩

theorem matches_min_monotone (r c c' : Rat) (hc : c ≤ c') (h : matchesMin r c = true) : matchesMin r c' = true := by
  simp [matchesMin] at h ⊢; grind

/-- `IsAsciiLetter`: either case of the expected lower-case letter. -/
def isAsciiLetter (c lower : Char) (upper : Char) : Bool := c == lower || c == upper

theorem ascii_letter_both_cases : isAsciiLetter 'm' 'm' 'M' = true ∧ isAsciiLetter 'M' 'm' 'M' = true ∧
    isAsciiLetter 'n' 'm' 'M' = false := by decide

/-- `IsSimpleSelectorIdentifierCharacter` / `IsCssIdentifierCharacter`. -/
def isIdentChar (isLetterOrDigit : Char → Bool) (c : Char) : Bool := isLetterOrDigit c || c == '_' || c == '-'

theorem ident_char_punctuation (f : Char → Bool) : isIdentChar f '_' = true ∧ isIdentChar f '-' = true := by
  simp [isIdentChar]

/-- `IsDataUri` / `GetPathComparison`. -/
def isDataUri (absolute : Bool) (schemeLower : String) : Bool := absolute && schemeLower == "data"

theorem relative_not_data (s : String) : isDataUri false s = false := rfl

inductive Comparison | ordinal | ordinalIgnoreCase
  deriving DecidableEq, Repr

def pathComparison (separator : Char) : Comparison := if separator = '\\' then .ordinalIgnoreCase else .ordinal

theorem windows_paths_ignore_case : pathComparison '\\' = .ordinalIgnoreCase ∧ pathComparison '/' = .ordinal := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``keyword_or_spec, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.Part01.cs", "L59-L62",
      ["types.BasicDataTypes"], "IsValidSvgUnitOrAuto accepts auto or a valid unit."⟩,
    ⟨``quoted_wraps, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.Part02.cs", "L331-L336",
      [], "IsQuotedString recognises text wrapped in matching quotes."⟩,
    ⟨``short_not_quoted, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.Part02.cs", "L331-L336",
      [], "Strings shorter than two characters are never quoted."⟩,
    ⟨``isolation_text_injective, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.Part03.cs", "L289-L292",
      [], "ToCssText(isolation) is injective."⟩,
    ⟨``add_missing_nodup, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.Part03.cs", "L317-L323",
      [], "AddMissing keeps the paint-order phase list duplicate free."⟩,
    ⟨``add_missing_contains, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.Part03.cs", "L317-L323",
      [], "AddMissing ensures the phase is present."⟩,
    ⟨``ident_char_punctuation, .impl, "Svg.Custom/SvgCssCompatibilityProcessor", "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs", "L176-L180",
      ["styling.StylingWithCSS"], "Selector identifier characters include _ and -."⟩,
    ⟨``reference_properties_iff, .impl, "Svg.Custom/SvgCssCompatibilityProcessor", "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs", "L318-L327",
      ["linking.processingIRI"], "IsReferenceStyleProperty holds exactly for the url()-valued properties."⟩,
    ⟨``matches_exact_symmetric, .impl, "Svg.Custom/SvgCssCompatibilityProcessor", "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs", "L342-L346",
      [], "MatchesExactDimension is symmetric (0.001 tolerance)."⟩,
    ⟨``matches_min_monotone, .impl, "Svg.Custom/SvgCssCompatibilityProcessor", "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs", "L348-L352",
      [], "MatchesMinimumDimension is monotone in the current size."⟩,
    ⟨``ascii_letter_both_cases, .impl, "Svg.Custom/SvgCssCompatibilityProcessor", "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part04.cs", "L301-L304",
      [], "IsAsciiLetter accepts both cases of the letter."⟩,
    ⟨``relative_not_data, .impl, "Svg.Custom/SvgCssCompatibilityProcessor", "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part05.cs", "L122-L126",
      [], "IsDataUri is false for relative URIs."⟩,
    ⟨``windows_paths_ignore_case, .impl, "Svg.Custom/SvgCssCompatibilityProcessor", "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part05.cs", "L177-L182",
      [], "GetPathComparison ignores case on Windows-style separators only."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssProcessorPredicates
