import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.Part01.cs — CSS value validators

  Validators deciding whether a cascaded declaration is valid (invalid declarations are ignored,
  CSS 2.1 §4.2): lengths (any / non-negative / positive), `shape-image-threshold` ∈ [0, 1], path
  data, `url()`/`none`, the `filter` function list (Filter Effects 1 §10: `blur` takes a
  non-negative length, factor functions non-negative numbers/percentages, `hue-rotate` an
  `<angle>`, `drop-shadow` two or three lengths — only the offsets may be negative — and at most
  one colour), colours (`#rgba`/`#rrggbbaa`, `rgb()`/`hsl()` with comma or space+slash syntax) and
  the quote-aware function/argument splitters.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleValidators

/-! ## Lengths and numbers (parse result abstracted as `Option Int`) -/

def validUnit (parsed : Option Int) : Bool := parsed.isSome
def validNonNegative (parsed : Option Int) : Bool := parsed.any (0 ≤ ·)
def validPositive (parsed : Option Int) : Bool := parsed.any (0 < ·)

theorem unparsable_length_invalid : validUnit none = false := rfl
theorem negative_length_rejected (v : Int) (h : v < 0) : validNonNegative (some v) = false := by simp [validNonNegative]; omega
theorem zero_not_positive : validPositive (some 0) = false := by decide

/-- `IsValidShapeImageThreshold` (per mille). -/
def validThreshold (parsed : Option Int) : Bool := parsed.any fun v => 0 ≤ v && v ≤ 1000

theorem threshold_bounds : validThreshold (some 0) ∧ validThreshold (some 1000) ∧ !validThreshold (some 1001) := by decide

/-- `IsValidPathData`: `none`, or a non-empty normalised string that parses to ≥ 1 segment. -/
def validPathData (isNone : Bool) (normalizedEmpty : Bool) (segments : Option Nat) : Bool :=
  isNone || (!normalizedEmpty && segments.any (0 < ·))

theorem empty_path_data_invalid (s : Option Nat) : validPathData false true s = false := by simp [validPathData]

theorem none_path_data_valid (e : Bool) (s : Option Nat) : validPathData true e s = true := by simp [validPathData]

/-- `IsValidReferenceOrNone`. -/
def validReferenceOrNone (isNone isUrl : Bool) : Bool := isNone || isUrl

theorem plain_keyword_not_reference : validReferenceOrNone false false = false := rfl

/-! ## filter -/

inductive Arg | empty | length (v : Int) (percent : Bool) | number (v : Int) | angle (ok : Bool) | other
  deriving DecidableEq, Repr

/-- `IsValidCssFilterLengthArgument`. -/
def validLength (allowEmpty allowPercent allowNegative : Bool) : Arg → Bool
  | .empty => allowEmpty
  | .length v p => (allowPercent || !p) && (allowNegative || decide (0 ≤ v))
  | _ => false

/-- `IsValidCssFilterFactorArgument`. -/
def validFactor (allowEmpty allowNegative : Bool) : Arg → Bool
  | .empty => allowEmpty
  | .number v => allowNegative || decide (0 ≤ v)
  | _ => false

inductive Fn | blur | factor | hueRotate | dropShadow | unknown
  deriving DecidableEq, Repr

/-- `IsValidCssFilterFunction` for single-argument functions. -/
def validFunction (f : Fn) (a : Arg) : Bool :=
  match f with
  | .blur => validLength true false false a
  | .factor => validFactor true false a
  | .hueRotate => match a with | .empty => true | .angle ok => ok | _ => false
  | _ => false

theorem negative_blur_invalid (v : Int) (h : v < 0) : validFunction .blur (.length v false) = false := by
  simp [validFunction, validLength]; omega

theorem percentage_blur_invalid (v : Int) : validFunction .blur (.length v true) = false := by
  simp [validFunction, validLength]

theorem negative_factor_invalid (v : Int) (h : v < 0) : validFunction .factor (.number v) = false := by
  simp [validFunction, validFactor]; omega

theorem empty_arguments_default : validFunction .blur .empty ∧ validFunction .factor .empty ∧ validFunction .hueRotate .empty := by decide

theorem unknown_function_invalid (a : Arg) : validFunction .unknown a = false := rfl

/-- `IsValidFilter`: `none`, or at least one valid item. -/
def validFilter (isNone : Bool) (items : List Bool) : Bool := isNone || (!items.isEmpty && items.all id)

theorem empty_filter_invalid : validFilter false [] = false := rfl
theorem one_bad_item_invalid (a b : List Bool) : validFilter false (a ++ false :: b) = false := by simp [validFilter]

/-- `IsValidCssFilterAngleArgument`: unit suffixes are stripped longest-match first. -/
def stripAngleUnit (s : List Char) : List Char :=
  let lower := s.map Char.toLower
  let ends (u : String) := u.toList.isSuffixOf lower
  if ends "deg" then s.dropLast.dropLast.dropLast
  else if ends "grad" then s.dropLast.dropLast.dropLast.dropLast
  else if ends "rad" then s.dropLast.dropLast.dropLast
  else if ends "turn" then s.dropLast.dropLast.dropLast.dropLast
  else s

theorem grad_not_read_as_rad : stripAngleUnit "200grad".toList = "200".toList := by decide
theorem rad_stripped : stripAngleUnit "3rad".toList = "3".toList := by decide
theorem turn_stripped : stripAngleUnit "0.5TURN".toList = "0.5".toList := by decide
theorem unitless_angle_kept : stripAngleUnit "45".toList = "45".toList := by decide

/-- `IsValidCssDropShadowFilter` over classified tokens: lengths first (only the two offsets may be
    negative), at most three lengths, at most one colour, at least two lengths. -/
inductive Tok | len (v : Int) | color | bad
  deriving DecidableEq, Repr

def dropShadow (toks : List Tok) : Bool :=
  let rec go : List Tok → Nat → Nat → Bool
    | [], l, _ => decide (l ≥ 2)
    | .len v :: ts, l, c => if l < 3 && (l < 2 || decide (0 ≤ v)) then go ts (l + 1) c else false
    | .color :: ts, l, c => if c ≥ 1 then false else go ts l (c + 1)
    | .bad :: _, _, _ => false
  toks.length ≥ 2 && go toks 0 0

theorem shadow_offsets_may_be_negative : dropShadow [.len (-2), .len (-3), .color] = true := by decide
theorem shadow_blur_nonnegative : dropShadow [.len 1, .len 1, .len (-4)] = false := by decide
theorem shadow_needs_two_lengths : dropShadow [.len 1, .color] = false := by decide
theorem shadow_single_color : dropShadow [.len 1, .len 1, .color, .color] = false := by decide

/-- `IsValidCssFilterColorArgument`: blank is invalid; `currentColor` is valid. -/
def validColorArg (blank isCurrentColor parsed : Bool) : Bool := !blank && (isCurrentColor || parsed)

theorem blank_color_invalid (c p : Bool) : validColorArg true c p = false := rfl

/-! ## Colours -/

def isHex (c : Char) : Bool := c.isDigit || ('a' ≤ c && c ≤ 'f') || ('A' ≤ c && c ≤ 'F')

/-- `IsValidCssHexColorWithAlpha`: `#rgba` or `#rrggbbaa`. -/
def hexWithAlpha (s : List Char) : Bool :=
  (s.length == 5 || s.length == 9) && s.head? == some '#' && s.tail.all isHex

theorem short_alpha_hex : hexWithAlpha "#0f08".toList = true := by decide
theorem long_alpha_hex : hexWithAlpha "#00ff0080".toList = true := by decide
theorem opaque_hex_not_alpha : hexWithAlpha "#00ff00".toList = false := by decide
theorem non_hex_digit_rejected : hexWithAlpha "#0g08".toList = false := by decide

/-- `TrySplitCssColorComponents`: commas give 3 or 4 parts; spaces give 3 tokens, or 3 + `/` + alpha. -/
inductive Split | comma (parts : Nat) | space (tokens : Nat) (slashAt : Option Nat) (slashes : Nat)

def colorComponents : Split → Option (Nat × Bool)
  | .comma n => if n = 3 then some (3, false) else if n = 4 then some (3, true) else none
  | .space n none _ => if n = 3 then some (3, false) else none
  | .space n (some i) k => if i = 3 ∧ n = 5 ∧ k = 1 then some (3, true) else none

theorem rgba_commas : colorComponents (.comma 4) = some (3, true) := rfl
theorem two_commas_invalid : colorComponents (.comma 2) = none := rfl
theorem slash_alpha : colorComponents (.space 5 (some 3) 1) = some (3, true) := rfl
theorem misplaced_slash : colorComponents (.space 5 (some 2) 1) = none := rfl

/-- `IsValidCssRgbColorFunction` / `IsValidCssHslColorFunction` / functional colour arguments. -/
def validFunctionalColor (nameOk : Bool) (split : Option (Nat × Bool)) (componentsOk alphaOk : Bool) : Bool :=
  nameOk && split.any (·.1 == 3) && componentsOk && alphaOk

theorem wrong_function_name (s : Option (Nat × Bool)) (c a : Bool) : validFunctionalColor false s c a = false := rfl

theorem functional_color_either (rgb hsl : Bool) : (rgb || hsl) = false → rgb = false := by cases rgb <;> simp

/-! ## Function and argument splitting -/

/-- `TryFindCssFunctionEnd`: the index of the `)` closing the first `(`, ignoring quoted text. -/
def findEnd : List Char → Nat → Nat → Option Char → Bool → Option Nat
  | [], _, _, _, _ => none
  | c :: cs, i, depth, some q, esc =>
    if esc then findEnd cs (i + 1) depth (some q) false
    else if c = '\\' then findEnd cs (i + 1) depth (some q) true
    else if c = q then findEnd cs (i + 1) depth none false
    else findEnd cs (i + 1) depth (some q) false
  | c :: cs, i, depth, none, _ =>
    if c = '"' ∨ c = '\'' then findEnd cs (i + 1) depth (some c) false
    else if c = '(' then findEnd cs (i + 1) (depth + 1) none false
    else if c = ')' then (if depth = 1 then some i else if depth = 0 then none else findEnd cs (i + 1) (depth - 1) none false)
    else findEnd cs (i + 1) depth none false

def functionEnd (s : List Char) : Option Nat := findEnd s 0 0 none false

theorem nested_function_end : functionEnd "(a(b)c)x".toList = some 6 := by decide
theorem quoted_paren_ignored : functionEnd "(\")\")".toList = some 4 := by decide
theorem unclosed_function : functionEnd "(a".toList = none := by decide

/-- `TryGetCssFunctionContent`: the name must match and the function must span the whole value. -/
def functionContent (nameOk : Bool) (closeAt last : Nat) (contentEmpty : Bool) : Bool :=
  nameOk && closeAt == last && !contentEmpty

theorem trailing_text_rejected (n : Bool) (e : Bool) : functionContent n 5 7 e = false := by cases n <;> rfl

/-- `SplitTopLevelCssArguments`: separators inside parentheses or quotes do not split. -/
def splitTop (sep : Char) : List Char → Nat → Option Char → List Char → List (List Char)
  | [], _, _, cur => [cur]
  | c :: cs, d, some q, cur => splitTop sep cs d (if c = q then none else some q) (cur ++ [c])
  | c :: cs, d, none, cur =>
    if c = '"' ∨ c = '\'' then splitTop sep cs d (some c) (cur ++ [c])
    else if c = '(' then splitTop sep cs (d + 1) none (cur ++ [c])
    else if c = ')' ∧ d > 0 then splitTop sep cs (d - 1) none (cur ++ [c])
    else if c = sep ∧ d = 0 then cur :: splitTop sep cs d none []
    else splitTop sep cs d none (cur ++ [c])

theorem nested_commas_kept : (splitTop ',' "a,f(b,c),d".toList 0 none []).length = 3 := by decide
theorem quoted_commas_kept : (splitTop ',' "'a,b',c".toList 0 none []).length = 2 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.Part01.cs"
  [ ⟨``unparsable_length_invalid, .impl, s, f, "L13-L24", ["types.BasicDataTypes"], "Unparsable lengths are invalid."⟩,
    ⟨``negative_length_rejected, .impl, s, f, "L26-L37", ["types.BasicDataTypes"], "Non-negative length properties reject negatives."⟩,
    ⟨``threshold_bounds, .impl, s, f, "L39-L44", [], "shape-image-threshold must lie in [0, 1]."⟩,
    ⟨``zero_not_positive, .impl, s, f, "L46-L57", [], "Positive length properties reject 0."⟩,
    ⟨``empty_path_data_invalid, .impl, s, f, "L64-L85", ["paths.PathDataBNF"], "Empty CSS path data is invalid."⟩,
    ⟨``none_path_data_valid, .impl, s, f, "L64-L85", [], "d:none is valid."⟩,
    ⟨``plain_keyword_not_reference, .impl, s, f, "L87-L90", ["types.BasicDataTypes"], "Keywords other than none are not references."⟩,
    ⟨``empty_filter_invalid, .impl, s, f, "L92-L173", ["property.filter"], "An empty filter list is invalid."⟩,
    ⟨``one_bad_item_invalid, .impl, s, f, "L92-L173", ["property.filter"], "One invalid filter item invalidates the list."⟩,
    ⟨``unknown_function_invalid, .impl, s, f, "L175-L199", ["property.filter"], "Unknown filter functions are invalid."⟩,
    ⟨``empty_arguments_default, .impl, s, f, "L175-L199", [], "Filter functions accept omitted arguments."⟩,
    ⟨``negative_blur_invalid, .impl, s, f, "L201-L225", [], "blur() rejects negative lengths."⟩,
    ⟨``percentage_blur_invalid, .impl, s, f, "L201-L225", [], "blur() rejects percentages."⟩,
    ⟨``negative_factor_invalid, .impl, s, f, "L227-L249", [], "Factor filter functions reject negatives."⟩,
    ⟨``grad_not_read_as_rad, .impl, s, f, "L251-L284", ["types.BasicDataTypes"], "grad is recognised before rad (#658)."⟩,
    ⟨``rad_stripped, .impl, s, f, "L251-L284", ["types.BasicDataTypes"], "rad angles are accepted."⟩,
    ⟨``turn_stripped, .impl, s, f, "L251-L284", [], "turn angles are accepted case-insensitively."⟩,
    ⟨``unitless_angle_kept, .impl, s, f, "L251-L284", [], "Unitless angles are numbers."⟩,
    ⟨``shadow_offsets_may_be_negative, .impl, s, f, "L286-L319", [], "drop-shadow offsets may be negative."⟩,
    ⟨``shadow_blur_nonnegative, .impl, s, f, "L286-L319", [], "drop-shadow blur must be non-negative."⟩,
    ⟨``shadow_needs_two_lengths, .impl, s, f, "L286-L319", [], "drop-shadow needs two offsets."⟩,
    ⟨``shadow_single_color, .impl, s, f, "L286-L319", [], "drop-shadow takes at most one colour."⟩,
    ⟨``blank_color_invalid, .impl, s, f, "L321-L340", [], "Blank colour arguments are invalid."⟩,
    ⟨``short_alpha_hex, .impl, s, f, "L342-L363", [], "#rgba is a valid colour."⟩,
    ⟨``long_alpha_hex, .impl, s, f, "L342-L363", [], "#rrggbbaa is a valid colour."⟩,
    ⟨``opaque_hex_not_alpha, .impl, s, f, "L342-L363", [], "#rrggbb is not the alpha form."⟩,
    ⟨``non_hex_digit_rejected, .impl, s, f, "L342-L363", [], "Non-hex digits are rejected."⟩,
    ⟨``functional_color_either, .impl, s, f, "L365-L369", [], "Functional colours are rgb() or hsl()."⟩,
    ⟨``wrong_function_name, .impl, s, f, "L371-L384", ["types.BasicDataTypes"], "Only rgb/rgba name rgb colours."⟩,
    ⟨``rgba_commas, .impl, s, f, "L386-L399", ["types.BasicDataTypes"], "Four comma-separated parts carry alpha."⟩,
    ⟨``trailing_text_rejected, .impl, s, f, "L401-L421", [], "Text after the closing parenthesis is rejected."⟩,
    ⟨``nested_function_end, .impl, s, f, "L423-L479", [], "Nested parentheses are matched."⟩,
    ⟨``quoted_paren_ignored, .impl, s, f, "L423-L479", [], "Parentheses inside quotes are ignored."⟩,
    ⟨``unclosed_function, .impl, s, f, "L423-L479", [], "Unclosed functions are rejected."⟩,
    ⟨``two_commas_invalid, .impl, s, f, "L481-L522", [], "Two comma-separated parts are invalid."⟩,
    ⟨``slash_alpha, .impl, s, f, "L481-L522", [], "Space syntax takes alpha after a slash."⟩,
    ⟨``misplaced_slash, .impl, s, f, "L481-L522", [], "The slash must follow the third component."⟩,
    ⟨``nested_commas_kept, .impl, s, f, "L531-L577", [], "Commas inside functions do not split."⟩,
    ⟨``quoted_commas_kept, .impl, s, f, "L531-L577", [], "Commas inside quotes do not split."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleValidators
