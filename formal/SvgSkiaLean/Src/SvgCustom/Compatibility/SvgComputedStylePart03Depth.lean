import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgComputedStyle.Part03.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStylePart03Depth

/-- `white-space-trim` flags: discard-before, discard-after, discard-inner. -/
structure Trim where
  before : Bool
  after : Bool
  inner : Bool
  deriving DecidableEq

inductive Tok | none | before | after | inner | other deriving DecidableEq

/-- `TryParseWhiteSpaceTrimToken`: state `(trim, hasTrim)`. -/
def stepTrim (st : Trim × Bool) : Tok → Option (Trim × Bool)
  | .none => if st.2 then Option.none else some (⟨false, false, false⟩, true)
  | .other => Option.none
  | .before => if st.1.before || (st.2 && st.1 = ⟨false, false, false⟩) then Option.none else some ({ st.1 with before := true }, true)
  | .after => if st.1.after || (st.2 && st.1 = ⟨false, false, false⟩) then Option.none else some ({ st.1 with after := true }, true)
  | .inner => if st.1.inner || (st.2 && st.1 = ⟨false, false, false⟩) then Option.none else some ({ st.1 with inner := true }, true)

/-- `TryParseWhiteSpaceTrim`: at least one token, all accepted. -/
def parseTrim (toks : List Tok) : Option Trim :=
  if toks = [] then Option.none
  else (toks.foldlM stepTrim (⟨false, false, false⟩, false)).map (·.1)

/-- `ToCssText(SvgWhiteSpaceTrim)` as tokens. -/
def trimTokens (t : Trim) : List Tok :=
  if t = ⟨false, false, false⟩ then [.none]
  else (if t.before then [Tok.before] else []) ++ (if t.after then [Tok.after] else []) ++ (if t.inner then [Tok.inner] else [])

/-- Serialising and re-parsing `white-space-trim` is lossless. -/
theorem trim_round_trip (t : Trim) : parseTrim (trimTokens t) = some t := by
  obtain ⟨b, a, i⟩ := t
  cases b <;> cases a <;> cases i <;> decide

/-- `ToCssText(SvgWhiteSpaceTrim)` emits only keywords the parser accepts back. -/
theorem trim_text_round_trip (t : Trim) : (parseTrim (trimTokens t)).isSome = true := by
  rw [trim_round_trip]; rfl

/-- A repeated keyword is rejected. -/
theorem trim_rejects_duplicate (k : Tok) (hk : k ≠ .other) : parseTrim [k, k] = Option.none := by
  cases k <;> simp_all <;> decide

/-- `none` cannot be combined with discard keywords. -/
theorem trim_none_exclusive (k : Tok) : parseTrim [.none, k] = Option.none := by
  cases k <;> decide

inductive PaintOrder | normal | fsm | fms | sfm | smf | mfs | msf deriving DecidableEq

def paintOrderText : PaintOrder → String
  | .normal => "normal" | .fsm => "fill stroke markers" | .fms => "fill markers stroke"
  | .sfm => "stroke fill markers" | .smf => "stroke markers fill" | .mfs => "markers fill stroke"
  | .msf => "markers stroke fill"

theorem paint_order_text_injective (a b : PaintOrder) (h : paintOrderText a = paintOrderText b) : a = b := by
  cases a <;> cases b <;> first | rfl | (simp [paintOrderText] at h)

inductive WhiteSpace | normal | pre | noWrap | preWrap | breakSpaces | preLine deriving DecidableEq

def whiteSpaceText : WhiteSpace → String
  | .pre => "pre" | .noWrap => "nowrap" | .preWrap => "pre-wrap" | .breakSpaces => "break-spaces"
  | .preLine => "pre-line" | .normal => "normal"

theorem white_space_text_injective (a b : WhiteSpace) (h : whiteSpaceText a = whiteSpaceText b) : a = b := by
  cases a <;> cases b <;> first | rfl | (simp [whiteSpaceText] at h)

inductive Blend
  | normal | multiply | screen | overlay | darken | lighten | colorDodge | colorBurn | hardLight
  | softLight | difference | exclusion | hue | saturation | color | luminosity
  deriving DecidableEq

def blendText : Blend → String
  | .multiply => "multiply" | .screen => "screen" | .overlay => "overlay" | .darken => "darken"
  | .lighten => "lighten" | .colorDodge => "color-dodge" | .colorBurn => "color-burn"
  | .hardLight => "hard-light" | .softLight => "soft-light" | .difference => "difference"
  | .exclusion => "exclusion" | .hue => "hue" | .saturation => "saturation" | .color => "color"
  | .luminosity => "luminosity" | .normal => "normal"

theorem blend_text_injective (a b : Blend) (h : blendText a = blendText b) : a = b := by
  cases a <;> cases b <;> first | rfl | (simp [blendText] at h)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle.Part03"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.Part03.cs"
  [ ⟨``trim_round_trip, .impl, s, f, "L107-L126", [], "white-space-trim values survive serialisation and re-parsing."⟩,
    ⟨``trim_rejects_duplicate, .impl, s, f, "L128-L159", [], "Repeated white-space-trim keywords are rejected."⟩,
    ⟨``trim_none_exclusive, .impl, s, f, "L128-L159", [], "none cannot be combined with discard keywords."⟩,
    ⟨``paint_order_text_injective, .impl, s, f, "L235-L248", [], "Each paint-order value serialises distinctly."⟩,
    ⟨``white_space_text_injective, .impl, s, f, "L250-L261", [], "Each white-space value serialises distinctly."⟩,
    ⟨``trim_text_round_trip, .impl, s, f, "L263-L287", [], "white-space-trim serialisation always re-parses."⟩,
    ⟨``blend_text_injective, .impl, s, f, "L294-L315", [], "Each mix-blend-mode value serialises distinctly."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStylePart03Depth
