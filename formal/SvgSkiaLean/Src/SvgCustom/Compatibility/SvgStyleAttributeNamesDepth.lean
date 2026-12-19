import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgStyleAttributeNames.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgStyleAttributeNamesDepth

/-- The presentation/style attribute names (lower case). -/
def names : List String := ["alignment-baseline", "baseline-shift", "clip", "clip-path", "clip-rule", "color", "color-interpolation", "color-interpolation-filters", "color-profile", "color-rendering", "cx", "cy", "cursor", "d", "direction", "display", "dominant-baseline", "enable-background", "fill", "fill-opacity", "fill-rule", "filter", "flood-color", "flood-opacity", "font", "font-family", "font-feature-settings", "font-kerning", "font-size", "font-size-adjust", "font-stretch", "font-style", "font-variant", "font-variant-ligatures", "font-weight", "glyph-orientation-horizontal", "glyph-orientation-vertical", "height", "image-rendering", "inline-size", "isolation", "kerning", "letter-spacing", "line-break", "line-height", "lighting-color", "marker", "marker-end", "marker-mid", "marker-start", "mask", "mask-type", "mix-blend-mode", "opacity", "overflow", "overflow-wrap", "paint-order", "pointer-events", "r", "rx", "ry", "shape-rendering", "shape-inside", "shape-subtract", "shape-padding", "shape-margin", "shape-image-threshold", "stop-color", "stop-opacity", "stroke", "stroke-dasharray", "stroke-dashoffset", "stroke-linecap", "stroke-linejoin", "stroke-miterlimit", "stroke-opacity", "stroke-width", "text-anchor", "text-decoration", "text-overflow", "text-rendering", "text-transform", "text-wrap-mode", "transform-box", "transform-origin", "unicode-bidi", "vector-effect", "visibility", "white-space", "white-space-collapse", "white-space-trim", "width", "word-break", "word-spacing", "writing-mode", "x", "x1", "x2", "y", "y1", "y2"]

/-- `ContainsIgnoreCase` on the lower-cased name. -/
def containsIgnoreCase (lower : String → String) (n : String) : Bool := lower n ∈ names

/-- `Contains`: exact match, or an upper-case spelling matched case-insensitively. -/
def contains (lower : String → String) (hasUpper : String → Bool) (n : Option String) : Bool :=
  match n with
  | none => false
  | some s => s ∈ names || (hasUpper s && containsIgnoreCase lower s)

theorem contains_lowercase (lower : String → String) (hasUpper : String → Bool) (s : String)
    (h : hasUpper s = false) : contains lower hasUpper (some s) = true ↔ s ∈ names := by
  simp [contains, h]

theorem contains_uppercase_spelling (lower : String → String) (hasUpper : String → Bool) (s : String)
    (h : hasUpper s = true) (hl : lower s ∈ names) : contains lower hasUpper (some s) = true := by
  simp [contains, containsIgnoreCase, h, hl]

theorem contains_null (lower : String → String) (hasUpper : String → Bool) : contains lower hasUpper none = false := rfl

theorem contains_ignore_case_spec (lower : String → String) (s : String) :
    containsIgnoreCase lower s = true ↔ lower s ∈ names := by
  simp [containsIgnoreCase]

/-- `IsCssOnlyProperty` on the lower-cased name; both are style names. -/
def isCssOnly (folded : String) : Bool := folded = "isolation" || folded = "mix-blend-mode"

theorem css_only_are_style_names (s : String) (h : isCssOnly s = true) : s ∈ names := by
  simp only [isCssOnly, Bool.or_eq_true, decide_eq_true_eq] at h
  rcases h with rfl | rfl <;> simp [names]

/-- `ContainsAsciiUppercase`. -/
def hasAsciiUpper (s : List Char) : Bool := s.any fun c => 'A' ≤ c && c ≤ 'Z'

theorem has_ascii_upper_spec (s : List Char) :
    hasAsciiUpper s = true ↔ ∃ c ∈ s, 'A' ≤ c ∧ c ≤ 'Z' := by
  simp [hasAsciiUpper]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgStyleAttributeNames"
  let f := "src/Svg.Custom/Compatibility/SvgStyleAttributeNames.cs"
  [ ⟨``contains_lowercase, .impl, s, f, "L14-L126", [], "Lower-case names are style names exactly when listed."⟩,
    ⟨``contains_uppercase_spelling, .impl, s, f, "L14-L126", [], "Upper-case spellings of listed names are accepted."⟩,
    ⟨``contains_null, .impl, s, f, "L14-L126", [], "A null name is never a style name."⟩,
    ⟨``css_only_are_style_names, .impl, s, f, "L128-L133", [], "CSS-only properties are style names."⟩,
    ⟨``has_ascii_upper_spec, .impl, s, f, "L135-L146", [], "Upper-case detection finds any ASCII capital."⟩,
    ⟨``contains_ignore_case_spec, .impl, s, f, "L148-L251", [], "Case-insensitive lookup matches the lower-cased name."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgStyleAttributeNamesDepth
