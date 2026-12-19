import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.Part02.cs — tokens, references, paint-order, white-space

  * Space/slash colour tokens and filter arguments split only at top level (not inside functions).
  * `rgb()` components may be numbers or percentages; `hsl()` saturation/lightness must be
    percentages; alpha is optional.
  * `url()` consumption and references (CSS Values 3 `<url>`, quoted or unquoted, non-empty);
    marker references also accept bare IRIs without white space.
  * `paint-order` (SVG 2 §13.6): `normal`, or up to three distinct keywords, with missing keywords
    appended in the default order fill, stroke, markers.
  * `white-space` longhands (CSS Text 4): `collapse`/`preserve`/`preserve-breaks`/`break-spaces` ×
    `wrap`/`nowrap` map to the classic values; `white-space-trim` other than `none` is unsupported.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleTokens

/-! ## Splitting -/

/-- `SplitCssColorSpaceTokens` / `SplitCssFilterArgs` (whitespace and, for colours, `/`). -/
def splitTokens (slash : Bool) : List Char → Nat → List Char → List (List Char)
  | [], _, cur => if cur.isEmpty then [] else [cur]
  | c :: cs, d, cur =>
    let d' := if c = '(' then d + 1 else if c = ')' ∧ d > 0 then d - 1 else d
    if (c.isWhitespace || (slash && c = '/')) && d' = 0 then
      (if cur.isEmpty then [] else [cur]) ++ (if c = '/' then [['/']] else []) ++ splitTokens slash cs d' []
    else splitTokens slash cs d' (cur ++ [c])

theorem space_color_tokens : (splitTokens true "10 20 30 / 0.5".toList 0 []).length = 5 := by decide
theorem nested_function_one_token : (splitTokens false "2px calc(1px + 2px) red".toList 0 []).length = 3 := by decide
theorem extra_spaces_ignored : (splitTokens false "  a   b ".toList 0 []).length = 2 := by decide

/-! ## Colour components (parsed numbers abstracted) -/

def validRgbComponent (parsed : Option Int) : Bool := parsed.isSome
def validPercentage (hasPercent : Bool) (parsed : Option Int) : Bool := hasPercent && parsed.isSome
def validAlpha (blank : Bool) (parsed : Option Int) : Bool := blank || parsed.isSome

theorem rgb_component_any_number (v : Int) : validRgbComponent (some v) = true := rfl
theorem hsl_needs_percent (v : Int) : validPercentage false (some v) = false := rfl
theorem alpha_optional (p : Option Int) : validAlpha true p = true := rfl
theorem unparsable_alpha_invalid : validAlpha false none = false := rfl

/-! ## URLs and references -/

def isQuoted (s : List Char) : Bool :=
  s.length ≥ 2 && ((s.head? == some '\'' && s.getLast? == some '\'') || (s.head? == some '"' && s.getLast? == some '"'))

/-- `IsValidUrlReference` / `TryConsumeCssUrl` on the inner text: unquote, non-empty. -/
def urlInner (inner : List Char) : Option (List Char) :=
  let v := if isQuoted inner then (inner.drop 1).dropLast else inner
  if v.isEmpty then none else some v

theorem empty_url_invalid : urlInner [] = none := rfl
theorem empty_quoted_url_invalid : urlInner "''".toList = none := by decide
theorem quoted_url_unwrapped : urlInner "\"#a\"".toList = some "#a".toList := by decide

theorem quoted_detection : isQuoted "'x'".toList = true ∧ isQuoted "'x\"".toList = false := by decide

/-- `IsValidMarkerReference`: `none`, a valid `url()`, or a bare IRI without white space; a
    malformed `url(` is never re-read as a bare IRI. -/
def validMarker (isNone validUrl startsUrl hasWhitespace iriOk : Bool) : Bool :=
  isNone || validUrl || (!startsUrl && !hasWhitespace && iriOk)

theorem broken_url_not_bare_iri (w i : Bool) : validMarker false false true w i = false := rfl
theorem bare_iri_marker : validMarker false false false false true = true := rfl
theorem spaced_iri_rejected (i : Bool) : validMarker false false false true i = false := by cases i <;> rfl

/-! ## Keywords -/

/-- `IsCssIdentifier` compares case-insensitively. -/
def ident (v : List Char) (expected : List (List Char)) : Bool :=
  expected.any fun e => e.map Char.toLower == v.map Char.toLower

theorem identifier_case_insensitive : ident "NONE".toList ["none".toList] = true := by decide

/-- `IsCssWideKeyword`. -/
def cssWide (v : List Char) : Bool :=
  ident v ["initial".toList, "inherit".toList, "unset".toList, "revert".toList, "revert-layer".toList]

theorem revert_is_css_wide : cssWide "Revert".toList = true := by decide
theorem auto_not_css_wide : cssWide "auto".toList = false := by decide

/-- `IsKnownLengthFunction`: `calc`/`min`/`max`/`clamp` are accepted without evaluation. -/
def knownLengthFunction (s : List Char) : Bool :=
  ["calc(", "min(", "max(", "clamp("].any fun p => p.toList.isPrefixOf (s.map Char.toLower)

theorem calc_known : knownLengthFunction "CALC(1px + 2px)".toList = true := by decide
theorem var_not_length_function : knownLengthFunction "var(--x)".toList = false := by decide

/-- `ContainsCssWhitespace`. -/
def hasWhitespace (s : List Char) : Bool := s.any Char.isWhitespace

theorem tab_is_whitespace : hasWhitespace "a\tb".toList = true := by decide

/-- `IsFinite` (abstracted: parsed numbers are finite unless NaN/∞, modelled as `none`). -/
def finite (v : Option Int) : Bool := v.isSome

theorem infinite_rejected : finite none = false := rfl

/-- `NormalizeCssPathData`: `path("…")` / `path(…)` unwrap to the path string. -/
def normalizePath (isPathFn : Bool) (inner : List Char) (trimmed : List Char) : List Char :=
  if !isPathFn then trimmed else if isQuoted inner then (inner.drop 1).dropLast else inner

theorem plain_path_kept (i t : List Char) : normalizePath false i t = t := rfl
theorem quoted_path_unwrapped : normalizePath true "'M0 0'".toList [] = "M0 0".toList := by decide

/-! ## paint-order -/

inductive Phase | fill | stroke | markers
  deriving DecidableEq, Repr

/-- `TryParsePaintOrder`: up to three distinct phases, completed in the default order. -/
def paintOrder (tokens : List Phase) : Option (List Phase) :=
  if tokens.isEmpty || tokens.length > 3 || !tokens.Nodup then none
  else some (tokens ++ [Phase.fill, .stroke, .markers].filter (· ∉ tokens))

theorem stroke_first_completion : paintOrder [.stroke] = some [.stroke, .fill, .markers] := by decide
theorem markers_first_completion : paintOrder [.markers] = some [.markers, .fill, .stroke] := by decide
theorem duplicate_phase_invalid : paintOrder [.fill, .fill] = none := by decide
theorem empty_paint_order_invalid : paintOrder [] = none := rfl

theorem paint_order_complete (ts : List Phase) (r : List Phase) (h : paintOrder ts = some r) :
    Phase.fill ∈ r ∧ Phase.stroke ∈ r ∧ Phase.markers ∈ r := by
  unfold paintOrder at h; split at h
  · simp at h
  · simp at h; subst h
    refine ⟨?_, ?_, ?_⟩
    · by_cases hp : Phase.fill ∈ ts <;> simp [hp]
    · by_cases hp : Phase.stroke ∈ ts <;> simp [hp]
    · by_cases hp : Phase.markers ∈ ts <;> simp [hp]

/-! ## white-space -/

inductive Collapse | collapse | discard | preserve | preserveBreaks | preserveSpaces | breakSpaces
  deriving DecidableEq, Repr

inductive WS | normal | nowrap | pre | preWrap | preLine | breakSpaces
  deriving DecidableEq, Repr

/-- `TryParseWhiteSpaceLonghands` (trim must be `none`). -/
def whiteSpace (c : Collapse) (wrap : Bool) (trimNone : Bool) : Option WS :=
  if !trimNone then none
  else match c, wrap with
    | .collapse, true => some .normal
    | .collapse, false => some .nowrap
    | .preserve, true => some .preWrap
    | .preserve, false => some .pre
    | .preserveBreaks, true => some .preLine
    | .breakSpaces, true => some .breakSpaces
    | _, _ => none

theorem classic_white_space_values :
    whiteSpace .collapse true true = some .normal ∧ whiteSpace .collapse false true = some .nowrap ∧
    whiteSpace .preserve false true = some .pre ∧ whiteSpace .preserve true true = some .preWrap ∧
    whiteSpace .preserveBreaks true true = some .preLine := by decide

theorem trim_unsupported (c : Collapse) (w : Bool) : whiteSpace c w false = none := rfl

theorem discard_unsupported (w : Bool) : whiteSpace .discard w true = none := by cases w <;> rfl

/-- `TryParseWhiteSpace`: the shorthand must expand before the longhands are mapped. -/
def parseWhiteSpace (expanded : Option (Collapse × Bool × Bool)) : Option WS :=
  expanded.bind fun (c, w, t) => whiteSpace c w t

theorem unexpandable_shorthand : parseWhiteSpace none = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.Part02.cs"
  [ ⟨``space_color_tokens, .impl, s, f, "L13-L58", ["types.BasicDataTypes"], "Space syntax colours split into components, slash and alpha."⟩,
    ⟨``rgb_component_any_number, .impl, s, f, "L60-L70", [], "rgb() components accept numbers."⟩,
    ⟨``hsl_needs_percent, .impl, s, f, "L72-L83", [], "hsl() saturation/lightness need percentages."⟩,
    ⟨``alpha_optional, .impl, s, f, "L85-L100", [], "Alpha is optional."⟩,
    ⟨``unparsable_alpha_invalid, .impl, s, f, "L85-L100", [], "Unparsable alpha is invalid."⟩,
    ⟨``nested_function_one_token, .impl, s, f, "L102-L143", [], "Functions inside filter arguments stay one token."⟩,
    ⟨``extra_spaces_ignored, .impl, s, f, "L102-L143", [], "Repeated white space does not create empty tokens."⟩,
    ⟨``empty_url_invalid, .impl, s, f, "L145-L198", ["types.BasicDataTypes"], "url() needs a non-empty IRI."⟩,
    ⟨``empty_quoted_url_invalid, .impl, s, f, "L145-L198", [], "url('') is invalid."⟩,
    ⟨``broken_url_not_bare_iri, .impl, s, f, "L227-L246", ["property.marker-start"], "A malformed url( is not a bare marker IRI."⟩,
    ⟨``bare_iri_marker, .impl, s, f, "L227-L246", [], "Bare IRIs are accepted as marker references."⟩,
    ⟨``spaced_iri_rejected, .impl, s, f, "L227-L246", [], "Bare IRIs with white space are rejected."⟩,
    ⟨``quoted_url_unwrapped, .impl, s, f, "L248-L263", [], "Quoted url() arguments are unwrapped."⟩,
    ⟨``identifier_case_insensitive, .impl, s, f, "L292-L303", [], "CSS identifiers compare case-insensitively."⟩,
    ⟨``infinite_rejected, .impl, s, f, "L305-L306", [], "Non-finite numbers are rejected."⟩,
    ⟨``revert_is_css_wide, .impl, s, f, "L313-L321", ["styling.Inheritance"], "revert is a CSS-wide keyword."⟩,
    ⟨``auto_not_css_wide, .impl, s, f, "L313-L321", [], "auto is not CSS-wide."⟩,
    ⟨``calc_known, .impl, s, f, "L323-L329", [], "calc() is a known length function."⟩,
    ⟨``var_not_length_function, .impl, s, f, "L323-L329", [], "var() is not a length function."⟩,
    ⟨``tab_is_whitespace, .impl, s, f, "L338-L349", [], "Tabs count as CSS white space."⟩,
    ⟨``plain_path_kept, .impl, s, f, "L351-L364", [], "Plain path data is kept."⟩,
    ⟨``quoted_path_unwrapped, .impl, s, f, "L351-L364", ["paths.PathDataBNF"], "path('…') unwraps to path data."⟩,
    ⟨``stroke_first_completion, .impl, s, f, "L366-L430", [], "paint-order: stroke completes to stroke fill markers."⟩,
    ⟨``markers_first_completion, .impl, s, f, "L366-L430", [], "paint-order: markers completes to markers fill stroke."⟩,
    ⟨``duplicate_phase_invalid, .impl, s, f, "L366-L430", [], "Repeated paint-order keywords are invalid."⟩,
    ⟨``empty_paint_order_invalid, .impl, s, f, "L366-L430", [], "Empty paint-order is invalid."⟩,
    ⟨``paint_order_complete, .impl, s, f, "L366-L430", [], "A parsed paint order names all three phases."⟩,
    ⟨``unexpandable_shorthand, .impl, s, f, "L432-L441", ["text.WhiteSpace"], "An invalid white-space shorthand is rejected."⟩,
    ⟨``classic_white_space_values, .impl, s, f, "L448-L494", ["text.WhiteSpace"], "Longhand pairs map to the classic white-space values."⟩,
    ⟨``trim_unsupported, .impl, s, f, "L448-L494", [], "white-space-trim other than none is unsupported."⟩,
    ⟨``discard_unsupported, .impl, s, f, "L448-L494", [], "white-space-collapse:discard is unsupported."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleTokens
