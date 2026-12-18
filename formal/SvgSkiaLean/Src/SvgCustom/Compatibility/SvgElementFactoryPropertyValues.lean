import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgElementFactory.cs — property values

  Presentation lengths such as `stroke-width="10PX"` are ignored as invalid (unit identifiers are
  lower case in attribute values, SVG 1.1 §4.2 `<length>`). Opacity percentages are normalised to
  `[0, 1]`; malformed percentages are dropped. `SetPropertyValue` handles custom properties,
  `mix-blend-mode`/`isolation`, `stop-opacity: inherit` and `opacity="undefined"` before binding
  the value; CSS declarations the binder cannot represent (`filter` functions, multi-keyword
  `white-space`, geometry keywords) are kept as computed-style declarations.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryPropertyValues

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

def trim (s : Str) : Str := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

/-! ## Attribute name sets (L282-L301, L634-L649) -/

def opacityNames : List Str := ["fill-opacity", "flood-opacity", "opacity", "stop-opacity", "stroke-opacity"].map String.toList

def isOpacity (n : Str) : Bool := opacityNames.contains n

theorem opacity_names_examples : isOpacity "stop-opacity".toList = true ∧ isOpacity "Opacity".toList = false := by decide

def geometryNames : List Str := ["x", "y", "x1", "y1", "x2", "y2", "cx", "cy", "r", "rx", "ry", "width", "height"].map String.toList

/-- `IsGeometryAttribute`: case-insensitive. -/
def isGeometry (n : Str) : Bool := geometryNames.contains (lower n)

theorem geometry_examples : isGeometry "WIDTH".toList = true ∧ isGeometry "d".toList = false := by decide

/-! ## HasUppercaseLengthUnitIdentifier (L317-L394) -/

def dropSign (s : Str) : Str := match s with
  | c :: r => if c = '+' ∨ c = '-' then r else s
  | [] => []

def afterExponent (r2 : Str) : Str :=
  match r2 with
  | e :: r =>
    if e = 'e' ∨ e = 'E' then
      let (ed, rest) := (dropSign r).span Char.isDigit
      if ed.isEmpty then r2 else rest
    else r2
  | [] => []

def hasUpperUnit (v : Str) : Bool :=
  let (d1, r1) := (dropSign (trim v)).span Char.isDigit
  let (frac, r2) := match r1 with
    | '.' :: r => r.span Char.isDigit
    | _ => ([], r1)
  if d1.isEmpty && frac.isEmpty then false
  else
    match (afterExponent r2).dropWhile Char.isWhitespace with
    | [] => false
    | '%' :: _ => false
    | r4 => (r4.takeWhile Char.isAlpha).any Char.isUpper

theorem upper_unit_examples :
    hasUpperUnit "10PX".toList = true ∧ hasUpperUnit " 10px ".toList = false ∧ hasUpperUnit "1E3PX".toList = true ∧
    hasUpperUnit "2Em".toList = true ∧ hasUpperUnit "10%".toList = false ∧ hasUpperUnit "Auto".toList = false := by decide

def caseSensitiveLengthNames : List Str :=
  ["stroke-width", "font-size", "letter-spacing", "word-spacing", "baseline-shift", "kerning", "shape-padding",
   "shape-margin", "inline-size"].map String.toList

/-- `ShouldIgnoreInvalidPresentationStyleAttribute` (L297-L301). -/
def ignoreInvalidPresentation (n v : Str) : Bool := caseSensitiveLengthNames.contains n && hasUpperUnit v

theorem ignore_uppercase_stroke_width :
    ignoreInvalidPresentation "stroke-width".toList "2PX".toList = true ∧
    ignoreInvalidPresentation "x".toList "2PX".toList = false := by decide

/-! ## Opacity percentages (L426-L459) -/

/-- `Clamp` (L451-L459). -/
def clamp (v lo hi : Rat) : Rat := if v < lo then lo else if v > hi then hi else v

theorem clamp_bounds (v : Rat) : 0 ≤ clamp v 0 1 ∧ clamp v 0 1 ≤ 1 := by
  unfold clamp; split <;> (try split) <;> grind

/-- `TryHandlePercentageOpacityAttribute`: `(ignore, normalised value)`; `parsed` is the number
    before `%` (none when malformed); `pct` whether the trimmed value ends in `%`. -/
def percentageOpacity (isOpacityName pct : Bool) (parsed : Option Rat) : Bool × Option Rat :=
  if !isOpacityName || !pct then (false, none)
  else match parsed with
    | none => (true, none)
    | some p => (false, some (clamp (p / 100) 0 1))

theorem percentage_opacity_examples :
    percentageOpacity true true (some 50) = (false, some (1 / 2)) ∧ percentageOpacity true true (some 250) = (false, some 1) ∧
    percentageOpacity true true none = (true, none) ∧ percentageOpacity false true (some 50) = (false, none) := by
  decide +kernel

/-! ## Computed-style declarations (L561-L632) -/

def urlAux : Str → Option Char → Bool
  | [], q => q.isNone
  | c :: cs, some q => urlAux cs (if c = q then none else some q)
  | c :: cs, none => if c = '"' ∨ c = '\'' then urlAux cs (some c) else if c = ')' then false else urlAux cs none

/-- `IsSingleCssUrlReference`. -/
def isSingleUrl (v : Str) : Bool :=
  if v.length < 6 || lower (v.take 4) != "url(".toList || v.getLast? != some ')' then false
  else
    let inner := (v.drop 4).dropLast
    urlAux inner none && !(trim inner).isEmpty

theorem single_url_examples :
    isSingleUrl "url(#f)".toList = true ∧ isSingleUrl "URL('a)b')".toList = true ∧
    isSingleUrl "url(#a) url(#b)".toList = false ∧ isSingleUrl "url( )".toList = false := by decide

/-- `ShouldKeepFilterComputedStyleDeclaration`: filter functions stay CSS declarations. -/
def keepFilter (n v : Str) : Bool :=
  lower n == "filter".toList && lower (trim v) != "none".toList && !isSingleUrl (trim v)

theorem keep_filter_examples :
    keepFilter "filter".toList "blur(2px)".toList = true ∧ keepFilter "filter".toList "url(#f)".toList = false ∧
    keepFilter "filter".toList "None".toList = false ∧ keepFilter "fill".toList "blur(2px)".toList = false := by decide

/-- `IsMultiKeywordWhiteSpaceDeclaration`: `parses` stands for the shorthand parser. -/
def multiKeywordWhiteSpace (n : Str) (tokenCount : Nat) (parses : Bool) : Bool :=
  lower n == "white-space".toList && decide (1 < tokenCount) && parses

theorem white_space_single_keyword : multiKeywordWhiteSpace "white-space".toList 1 true = false := by decide

def geometryKeyword (v : Str) : Bool := ["auto", "inherit", "initial", "unset"].map String.toList |>.contains (lower (trim v))

/-- `ShouldKeepComputedStyleDeclaration`. -/
def keepComputed (n v : Str) (tokenCount : Nat) (parses : Bool) : Bool :=
  keepFilter n v || multiKeywordWhiteSpace n tokenCount parses || (isGeometry n && geometryKeyword v)

theorem keep_computed_geometry_auto : keepComputed "width".toList " AUTO".toList 1 false = true := by decide

/-! ## SetPropertyValue (L461-L559) -/

inductive Out where
  | customProperty | blendIsolation | stopOpacityStaged | stopOpacityRaw | invalidPercentage | keptAsStyle
  | bound | customAttribute | unknownStyle
  deriving DecidableEq

def setProperty (isCustomProp : Bool) (n v : Str) (isStyle pctInvalid keep setOk : Bool) : Out :=
  if isCustomProp then .customProperty
  else if n == "mix-blend-mode".toList || n == "isolation".toList then .blendIsolation
  else if n == "stop-opacity".toList && lower v == "inherit".toList then (if isStyle then .stopOpacityStaged else .stopOpacityRaw)
  else if pctInvalid then .invalidPercentage
  else if isStyle && keep then .keptAsStyle
  else if setOk then .bound
  else if isStyle then .unknownStyle else .customAttribute

theorem set_property_examples (s p k o : Bool) :
    setProperty true "--x".toList "1".toList s p k o = .customProperty ∧
    setProperty false "stop-opacity".toList "Inherit".toList false p k o = .stopOpacityRaw ∧
    setProperty false "foo".toList "1".toList false false k false = .customAttribute ∧
    setProperty false "foo".toList "1".toList true false false false = .unknownStyle := by
  refine ⟨rfl, ?_, ?_, rfl⟩ <;> cases p <;> cases k <;> cases o <;> decide

/-- `opacity="undefined"` is read as `1`. -/
def normalizeOpacity (n v : Str) : Str := if n == "opacity".toList && v == "undefined".toList then "1".toList else v

theorem opacity_undefined : normalizeOpacity "opacity".toList "undefined".toList = "1".toList := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementFactory"
  let f := "src/Svg.Custom/Compatibility/SvgElementFactory.cs"
  let r := ["styling.UsingPresentationAttributes"]
  [ ⟨``opacity_names_examples, .impl, s, f, "L282-L295", ["masking.ObjectAndGroupOpacityProperties"], "Opacity attributes are listed."⟩,
    ⟨``ignore_uppercase_stroke_width, .impl, s, f, "L297-L301", ["types.BasicDataTypes"], "Upper-case units invalidate lengths."⟩,
    ⟨``upper_unit_examples, .impl, s, f, "L317-L394", ["types.BasicDataTypes"], "Upper-case unit detection."⟩,
    ⟨``percentage_opacity_examples, .impl, s, f, "L426-L449", ["masking.ObjectAndGroupOpacityProperties"], "Percent opacities normalise."⟩,
    ⟨``clamp_bounds, .impl, s, f, "L451-L459", ["masking.ObjectAndGroupOpacityProperties"], "Clamp stays in [0, 1]."⟩,
    ⟨``set_property_examples, .impl, s, f, "L461-L559", r, "Property values are routed in order."⟩,
    ⟨``opacity_undefined, .impl, s, f, "L461-L559", r, "opacity=undefined means 1."⟩,
    ⟨``keep_computed_geometry_auto, .impl, s, f, "L561-L570", r, "Geometry keywords stay CSS."⟩,
    ⟨``keep_filter_examples, .impl, s, f, "L572-L582", ["filters.FilterProperty"], "Filter functions stay CSS."⟩,
    ⟨``single_url_examples, .impl, s, f, "L584-L625", ["linking.IRIReference"], "Single url() references."⟩,
    ⟨``white_space_single_keyword, .impl, s, f, "L627-L632", ["text.WhiteSpace"], "Single white-space keywords bind."⟩,
    ⟨``geometry_examples, .impl, s, f, "L634-L649", r, "Geometry names match case-insensitively."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryPropertyValues
