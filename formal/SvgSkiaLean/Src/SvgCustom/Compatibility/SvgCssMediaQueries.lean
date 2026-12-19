import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs — media queries

  Media Queries 3 subset evaluated against the static media context:
  * a media list matches when it is empty or any comma-separated query matches (commas inside
    parentheses, strings and comments do not separate);
  * `only` is ignored, `not` negates; the type must be absent, `all` or `screen`;
  * features after a media type need `and`; a dangling `and` or junk invalidates the query;
  * `width`/`height` match within 0.001px, `min-*`/`max-*` with the same tolerance,
    `orientation: landscape` when width ≥ height; lengths are `0` or `<number>px`.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssMediaQueries

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

structure Ctx where
  w : Rat
  h : Rat

/-! ## Lengths and features -/

/-- `TryParsePixelLength` (number parsing abstracted as `parse`). -/
def parsePx (parse : List Char → Option Rat) (v : List Char) : Option Rat :=
  let t := trim v
  if t = ['0'] then some 0
  else match t.reverse with
    | x :: p :: rest => if (x = 'x' ∨ x = 'X') ∧ (p = 'p' ∨ p = 'P') then parse (trim rest.reverse) else none
    | _ => none

theorem unitless_zero_allowed (parse : List Char → Option Rat) : parsePx parse " 0 ".toList = some 0 := by
  unfold parsePx; rfl
theorem px_suffix_case_insensitive (parse : List Char → Option Rat) :
    parsePx parse "10PX".toList = parse "10".toList := by
  unfold parsePx; rfl
theorem em_length_rejected (parse : List Char → Option Rat) : parsePx parse "10em".toList = none := by
  unfold parsePx; rfl

def tol : Rat := 1 / 1000

def matchesMax (req cur : Option Rat) : Bool :=
  match req, cur with
  | some r, some c => decide (c - tol ≤ r)
  | _, _ => false

theorem max_within_tolerance : matchesMax (some 100) (some (100 + 1 / 2000)) = true := by decide +kernel
theorem max_exceeded : matchesMax (some 100) (some 101) = false := by decide +kernel
theorem max_unparsable (c : Option Rat) : matchesMax none c = false := by cases c <;> rfl

inductive Orientation | landscape | portrait | other
  deriving DecidableEq

/-- `MatchesOrientation`. -/
def matchesOrientation (c : Ctx) : Orientation → Bool
  | .landscape => decide (c.w ≥ c.h)
  | .portrait => decide (c.h > c.w)
  | .other => false

theorem square_is_landscape (x : Rat) : matchesOrientation ⟨x, x⟩ .landscape = true := by
  simp [matchesOrientation]
theorem orientations_exclusive (c : Ctx) :
    ¬ (matchesOrientation c .landscape = true ∧ matchesOrientation c .portrait = true) := by
  simp [matchesOrientation]; intro h; exact Rat.not_lt.mpr h

inductive FName | width | minWidth | maxWidth | height | minHeight | maxHeight | orientation | unknown
  deriving DecidableEq

inductive FValue | px (v : Rat) | orient (o : Orientation) | bad
  deriving DecidableEq

def exact (r c : Rat) : Bool := decide (r - c < tol ∧ c - r < tol)
def atLeast (r c : Rat) : Bool := decide (r ≤ c + tol)
def atMost (r c : Rat) : Bool := decide (c - tol ≤ r)

/-- `EvaluateMediaFeature`. -/
def evalFeature (c : Ctx) : FName → FValue → Bool
  | .width, .px r => exact r c.w
  | .minWidth, .px r => atLeast r c.w
  | .maxWidth, .px r => atMost r c.w
  | .height, .px r => exact r c.h
  | .minHeight, .px r => atLeast r c.h
  | .maxHeight, .px r => atMost r c.h
  | .orientation, .orient o => matchesOrientation c o
  | _, _ => false

def screen : Ctx := ⟨480, 360⟩

theorem harness_min_width : evalFeature screen .minWidth (.px 400) = true := by decide +kernel
theorem harness_max_width : evalFeature screen .maxWidth (.px 400) = false := by decide +kernel
theorem harness_exact_height : evalFeature screen .height (.px 360) = true := by decide +kernel
theorem harness_landscape : evalFeature screen .orientation (.orient .landscape) = true := by decide +kernel
theorem unknown_feature_false (c : Ctx) (v : FValue) : evalFeature c .unknown v = false := by cases v <;> rfl
theorem bad_value_false (c : Ctx) (n : FName) : evalFeature c n .bad = false := by cases n <;> rfl

/-! ## Queries -/

inductive Tok | feat (n : FName) (v : FValue) | andKw | junk
  deriving DecidableEq

/-- `TryParseMediaQuery` after the media type: `some matches` or `none` when invalid. -/
def parseFeatures (c : Ctx) (typed : Bool) : Bool → List Tok → Option Bool
  | exp, [] => if exp then none else some true
  | exp, .feat n v :: rest =>
    if typed && !exp then none else (parseFeatures c typed false rest).map (evalFeature c n v && ·)
  | _, .andKw :: rest => parseFeatures c typed true rest
  | _, .junk :: _ => none

/-- `TryConsumeMediaAnd`: `and` must be followed by white space, `(` or the end. -/
def consumeAnd (l : List Char) : Option (List Char) :=
  match l with
  | a :: n :: d :: rest =>
    if a.toLower = 'a' ∧ n.toLower = 'n' ∧ d.toLower = 'd' then
      match rest with
      | [] => some []
      | x :: _ => if x.isWhitespace ∨ x = '(' then some rest else none
    else none
  | _ => none

theorem and_before_paren : consumeAnd "and(width:1px)".toList = some "(width:1px)".toList := by decide
theorem android_not_and : consumeAnd "android".toList = none := by decide

/-- `TryReadMediaFeature` after `(`: trimmed feature text and the rest; none when unclosed. -/
def readFeature : Nat → Nat → List Char → List Char → Option (List Char × List Char)
  | 0, _, _, _ => none
  | _ + 1, _, _, [] => none
  | n + 1, d, acc, c :: cs =>
    match trySkipComment (c :: cs) with
    | some r => readFeature n d acc r
    | none =>
      if c = '\'' ∨ c = '"' then
        let tail := skipQuotedTail c cs
        readFeature n d (acc ++ (c :: cs).take (cs.length + 1 - tail.length)) tail
      else if c = '(' then readFeature n (d + 1) (acc ++ [c]) cs
      else if c = ')' then (if d = 0 then some (trim acc, cs) else readFeature n (d - 1) (acc ++ [c]) cs)
      else readFeature n d (acc ++ [c]) cs

theorem feature_read : readFeature 40 0 [] " min-width: 10px ) and".toList = some ("min-width: 10px".toList, " and".toList) := by
  decide
theorem nested_parens_in_feature : readFeature 40 0 [] "a (b)) x".toList = some ("a (b)".toList, " x".toList) := by decide
theorem paren_in_string_ignored : readFeature 40 0 [] "a ')') x".toList = some ("a ')'".toList, " x".toList) := by decide
theorem unclosed_feature_invalid : readFeature 40 0 [] "width: 1px".toList = none := by decide

inductive MediaType | none | all | screen | other
  deriving DecidableEq

/-- `MatchesCurrentMedia`. -/
def matchesQuery (c : Ctx) (negated : Bool) (ty : MediaType) (toks : List Tok) : Bool :=
  match parseFeatures c (ty ≠ .none) false toks with
  | none => false
  | some m =>
    let r := (ty = .none ∨ ty = .all ∨ ty = .screen) && m
    if negated then !r else r

theorem screen_matches : matchesQuery screen false .screen [] = true := by decide
theorem print_does_not_match : matchesQuery screen false .other [] = false := by decide
theorem not_print_matches : matchesQuery screen true .other [] = true := by decide
theorem type_needs_and :
    matchesQuery screen false .screen [.feat .minWidth (.px 1)] = false := by decide +kernel
theorem type_and_feature :
    matchesQuery screen false .screen [.andKw, .feat .minWidth (.px 1)] = true := by decide +kernel
theorem dangling_and_invalid : matchesQuery screen false .all [.andKw] = false := by decide
theorem invalid_query_not_negated (c : Ctx) (ty : MediaType) :
    matchesQuery c true ty [.junk] = false := by simp [matchesQuery, parseFeatures]

/-- `ShouldApplyMediaForCurrentContext` over already-split queries. -/
def shouldApply (blank : Bool) (queryMatches : List Bool) : Bool := blank || queryMatches.any id

theorem blank_media_applies (qs : List Bool) : shouldApply true qs = true := by simp [shouldApply]
theorem any_query_suffices (qs : List Bool) (h : true ∈ qs) : shouldApply false qs = true := by
  simp [shouldApply, h]

/-- Top-level comma splitting with parenthesis depth. -/
def splitCommas : Nat → Nat → List Char → List Char → List (List Char)
  | 0, _, cur, _ => [cur]
  | _ + 1, _, cur, [] => [cur]
  | n + 1, d, cur, c :: cs =>
    if c = ',' ∧ d = 0 then cur :: splitCommas n d [] cs
    else if c = '(' then splitCommas n (d + 1) (cur ++ [c]) cs
    else if c = ')' ∧ d > 0 then splitCommas n (d - 1) (cur ++ [c]) cs
    else splitCommas n d (cur ++ [c]) cs

theorem comma_list_split : (splitCommas 40 0 [] "print, screen".toList).length = 2 := by decide
theorem comma_in_parens_kept : (splitCommas 40 0 [] "(a,b) and (c)".toList).length = 1 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs"
  [ ⟨``blank_media_applies, .impl, s, f, "L74-L128", ["attribute.media"], "An empty media list always applies."⟩,
    ⟨``any_query_suffices, .impl, s, f, "L74-L128", [], "A media list applies when any query matches."⟩,
    ⟨``comma_list_split, .impl, s, f, "L74-L128", [], "Top-level commas separate queries."⟩,
    ⟨``comma_in_parens_kept, .impl, s, f, "L74-L128", [], "Commas inside parentheses do not separate queries."⟩,
    ⟨``screen_matches, .impl, s, f, "L130-L159", ["attribute.media"], "screen matches the static context."⟩,
    ⟨``print_does_not_match, .impl, s, f, "L130-L159", [], "Other media types do not match."⟩,
    ⟨``not_print_matches, .impl, s, f, "L130-L159", [], "not negates the query."⟩,
    ⟨``invalid_query_not_negated, .impl, s, f, "L130-L159", [], "Invalid queries never match, even negated."⟩,
    ⟨``type_needs_and, .impl, s, f, "L161-L216", [], "Features after a media type need and."⟩,
    ⟨``type_and_feature, .impl, s, f, "L161-L216", [], "screen and (min-width) is evaluated."⟩,
    ⟨``dangling_and_invalid, .impl, s, f, "L161-L216", [], "A dangling and invalidates the query."⟩,
    ⟨``and_before_paren, .impl, s, f, "L218-L233", [], "and may be followed directly by a feature."⟩,
    ⟨``android_not_and, .impl, s, f, "L218-L233", [], "and must end at a boundary."⟩,
    ⟨``feature_read, .impl, s, f, "L235-L287", [], "A parenthesised feature is read and trimmed."⟩,
    ⟨``nested_parens_in_feature, .impl, s, f, "L235-L287", [], "Nested parentheses stay inside the feature."⟩,
    ⟨``paren_in_string_ignored, .impl, s, f, "L235-L287", [], "Parentheses in strings do not close the feature."⟩,
    ⟨``unclosed_feature_invalid, .impl, s, f, "L235-L287", [], "An unclosed feature is invalid."⟩,
    ⟨``harness_min_width, .impl, s, f, "L289-L340", [], "min-width:400px matches 480px."⟩,
    ⟨``harness_max_width, .impl, s, f, "L289-L340", [], "max-width:400px does not match 480px."⟩,
    ⟨``harness_exact_height, .impl, s, f, "L289-L340", [], "height:360px matches the harness."⟩,
    ⟨``harness_landscape, .impl, s, f, "L289-L340", [], "The harness screen is landscape."⟩,
    ⟨``unknown_feature_false, .impl, s, f, "L289-L340", [], "Unknown features never match."⟩,
    ⟨``bad_value_false, .impl, s, f, "L289-L340", [], "Malformed feature values never match."⟩,
    ⟨``max_within_tolerance, .impl, s, f, "L354-L358", [], "max-* allows a 0.001px tolerance."⟩,
    ⟨``max_exceeded, .impl, s, f, "L354-L358", [], "max-* rejects larger sizes."⟩,
    ⟨``max_unparsable, .impl, s, f, "L354-L358", [], "Unparsable lengths never match."⟩,
    ⟨``square_is_landscape, .impl, s, f, "L360-L374", [], "A square viewport is landscape."⟩,
    ⟨``orientations_exclusive, .impl, s, f, "L360-L374", [], "Landscape and portrait are exclusive."⟩,
    ⟨``unitless_zero_allowed, .impl, s, f, "L376-L395", ["types.BasicDataTypes"], "A unitless 0 is a length."⟩,
    ⟨``px_suffix_case_insensitive, .impl, s, f, "L376-L395", [], "The px suffix is case-insensitive."⟩,
    ⟨``em_length_rejected, .impl, s, f, "L376-L395", [], "Only px lengths are accepted."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssMediaQueries
