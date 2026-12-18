import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.Part03.cs — white-space shorthand, trim, isolation,
  # mix-blend-mode and serialisation

  * `white-space` (CSS Text 4 §3): the six classic keywords expand to fixed
    (`white-space-collapse`, `text-wrap-mode`, `white-space-trim`) triples; otherwise up to five
    longhand tokens, each longhand at most once (omitted ones take their initial values).
  * `white-space-trim`: `none` alone, or a set of distinct `discard-*` flags.
  * `isolation` and `mix-blend-mode` (Compositing 1) parse their keyword sets; `ToCssText`
    serialises every value back to a distinct keyword, so parse ∘ serialise is the identity.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleKeywords

/-! ## white-space shorthand -/

inductive Classic | normal | pre | nowrap | preWrap | breakSpaces | preLine
  deriving DecidableEq, Repr

inductive Collapse | collapse | preserve | preserveBreaks | breakSpaces | discard | preserveSpaces
  deriving DecidableEq, Repr

/-- Classic keyword expansion: (collapse, wraps, trim none). -/
def expand : Classic → Collapse × Bool × Bool
  | .normal => (.collapse, true, true)
  | .pre => (.preserve, false, true)
  | .nowrap => (.collapse, false, true)
  | .preWrap => (.preserve, true, true)
  | .breakSpaces => (.breakSpaces, true, true)
  | .preLine => (.preserveBreaks, true, true)

theorem classic_expansions_distinct : [Classic.normal, .pre, .nowrap, .preWrap, .breakSpaces, .preLine].map expand |>.Nodup := by decide

theorem classic_trim_none (c : Classic) : (expand c).2.2 = true := by cases c <;> rfl

/-- Longhand token list: each longhand at most once, at most five tokens. -/
inductive Tok | collapse (c : Collapse) | wrap (w : Bool) | trim (t : Nat)
  deriving DecidableEq, Repr

def longhands (toks : List Tok) : Option (Collapse × Bool) :=
  if toks.isEmpty || toks.length > 5 then none
  else
    let cs := toks.filterMap fun | .collapse c => some c | _ => none
    let ws := toks.filterMap fun | .wrap w => some w | _ => none
    if cs.length > 1 || ws.length > 1 then none
    else some (cs.headD .collapse, ws.headD true)

theorem omitted_longhands_initial : longhands [.trim 0] = some (.collapse, true) := rfl

theorem repeated_collapse_invalid : longhands [.collapse .preserve, .collapse .collapse] = none := by decide

theorem too_many_tokens_invalid : longhands (List.replicate 6 (.trim 0)) = none := by decide

/-! ## white-space-trim -/

inductive Trim | none | before | after | inner
  deriving DecidableEq, Repr

/-- `TryParseWhiteSpaceTrimToken` folded over the tokens: `none` excludes everything else. -/
def trimStep : Option (Bool × List Trim) → Trim → Option (Bool × List Trim)
  | none, _ => none
  | some (seenNone, flags), .none => if seenNone || !flags.isEmpty then none else some (true, flags)
  | some (seenNone, flags), f => if seenNone || f ∈ flags then none else some (false, flags ++ [f])

def parseTrim (toks : List Trim) : Option (List Trim) :=
  if toks.isEmpty then none else (toks.foldl trimStep (some (false, []))).map (·.2)

theorem trim_none_alone : parseTrim [.none] = some [] := rfl
theorem trim_flags_combine : parseTrim [.before, .after] = some [.before, .after] := rfl
theorem trim_none_exclusive : parseTrim [.none, .before] = none := rfl
theorem trim_flag_once : parseTrim [.inner, .inner] = none := rfl
theorem trim_empty_invalid : parseTrim [] = none := rfl

/-- `ToCssText(SvgWhiteSpaceTrim)`: flags in the fixed order before, after, inner. -/
def trimText (flags : List Trim) : List Trim :=
  if flags.isEmpty then [.none] else [Trim.before, .after, .inner].filter (· ∈ flags)

theorem trim_text_canonical_order : trimText [.inner, .before] = [.before, .inner] := by decide

/-! ## isolation and mix-blend-mode -/

inductive Isolation | auto | isolate
  deriving DecidableEq, Repr

def isolationText : Isolation → String | .auto => "auto" | .isolate => "isolate"

def parseIsolation (s : String) : Option Isolation :=
  if s = "auto" then some .auto else if s = "isolate" then some .isolate else none

theorem isolation_round_trip (i : Isolation) : parseIsolation (isolationText i) = some i := by
  cases i <;> decide

theorem unknown_isolation_invalid : parseIsolation "group" = none := by decide

inductive Blend | normal | multiply | screen | overlay | darken | lighten | colorDodge | colorBurn
  | hardLight | softLight | difference | exclusion | hue | saturation | color | luminosity
  deriving DecidableEq, Repr

def blendText : Blend → String
  | .normal => "normal" | .multiply => "multiply" | .screen => "screen" | .overlay => "overlay"
  | .darken => "darken" | .lighten => "lighten" | .colorDodge => "color-dodge" | .colorBurn => "color-burn"
  | .hardLight => "hard-light" | .softLight => "soft-light" | .difference => "difference"
  | .exclusion => "exclusion" | .hue => "hue" | .saturation => "saturation" | .color => "color"
  | .luminosity => "luminosity"

def allBlends : List Blend := [.normal, .multiply, .screen, .overlay, .darken, .lighten, .colorDodge, .colorBurn,
  .hardLight, .softLight, .difference, .exclusion, .hue, .saturation, .color, .luminosity]

def parseBlend (s : String) : Option Blend := allBlends.find? (blendText · == s)

theorem blend_texts_distinct : (allBlends.map blendText).Nodup := by decide

theorem blend_round_trip (b : Blend) : parseBlend (blendText b) = some b := by cases b <;> decide

theorem unknown_blend_invalid : parseBlend "plus-lighter" = none := by decide

/-! ## Serialisation of paint-order and white-space -/

inductive Order | normal | fsm | fms | sfm | smf | mfs | msf
  deriving DecidableEq, Repr

def orderText : Order → String
  | .normal => "normal" | .fsm => "fill stroke markers" | .fms => "fill markers stroke"
  | .sfm => "stroke fill markers" | .smf => "stroke markers fill" | .mfs => "markers fill stroke"
  | .msf => "markers stroke fill"

theorem order_texts_distinct : ([Order.normal, .fsm, .fms, .sfm, .smf, .mfs, .msf].map orderText).Nodup := by decide

def classicText : Classic → String
  | .normal => "normal" | .pre => "pre" | .nowrap => "nowrap" | .preWrap => "pre-wrap"
  | .breakSpaces => "break-spaces" | .preLine => "pre-line"

theorem white_space_texts_distinct : ([Classic.normal, .pre, .nowrap, .preWrap, .breakSpaces, .preLine].map classicText).Nodup := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.Part03.cs"
  [ ⟨``classic_expansions_distinct, .impl, s, f, "L13-L105", ["text.WhiteSpace"], "The classic white-space keywords expand to distinct longhands."⟩,
    ⟨``classic_trim_none, .impl, s, f, "L13-L105", [], "Classic keywords never trim."⟩,
    ⟨``omitted_longhands_initial, .impl, s, f, "L13-L105", [], "Omitted longhands take their initial values."⟩,
    ⟨``repeated_collapse_invalid, .impl, s, f, "L13-L105", [], "A longhand may appear only once."⟩,
    ⟨``too_many_tokens_invalid, .impl, s, f, "L13-L105", [], "More than five tokens are invalid."⟩,
    ⟨``trim_none_alone, .impl, s, f, "L107-L126", [], "white-space-trim:none parses."⟩,
    ⟨``trim_empty_invalid, .impl, s, f, "L107-L126", [], "An empty white-space-trim is invalid."⟩,
    ⟨``trim_flags_combine, .impl, s, f, "L128-L159", [], "discard-* flags combine."⟩,
    ⟨``trim_none_exclusive, .impl, s, f, "L128-L159", [], "none cannot combine with discard-* flags."⟩,
    ⟨``trim_flag_once, .impl, s, f, "L128-L159", [], "Each discard-* flag appears once."⟩,
    ⟨``isolation_round_trip, .impl, s, f, "L161-L175", [], "isolation keywords parse back from their text."⟩,
    ⟨``unknown_isolation_invalid, .impl, s, f, "L161-L175", [], "Unknown isolation keywords are invalid."⟩,
    ⟨``blend_round_trip, .impl, s, f, "L177-L233", [], "mix-blend-mode keywords parse back from their text."⟩,
    ⟨``unknown_blend_invalid, .impl, s, f, "L177-L233", [], "Unknown blend modes are invalid."⟩,
    ⟨``order_texts_distinct, .impl, s, f, "L235-L248", [], "paint-order serialisations are distinct."⟩,
    ⟨``white_space_texts_distinct, .impl, s, f, "L250-L261", ["text.WhiteSpace"], "white-space serialisations are distinct."⟩,
    ⟨``trim_text_canonical_order, .impl, s, f, "L263-L287", [], "white-space-trim serialises flags in canonical order."⟩,
    ⟨``blend_texts_distinct, .impl, s, f, "L294-L315", [], "Blend mode serialisations are distinct."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleKeywords
