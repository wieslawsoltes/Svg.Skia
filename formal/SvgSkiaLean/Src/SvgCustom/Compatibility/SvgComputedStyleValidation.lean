import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.cs — invalid-declaration filtering.

  `ShouldIgnoreInvalidDeclaration` never drops unknown properties, values containing `var()`
  (validated at computed-value time), or CSS-wide keywords; otherwise a declaration is dropped
  when empty after trimming or rejected by the property's validator. `IsValidLineHeight`
  accepts `normal` or a positive number/length.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleValidation

def shouldIgnore (known hasVar cssWide trimmedEmpty valid : Bool) : Bool :=
  if !known || hasVar || cssWide then false else trimmedEmpty || !valid

theorem unknown_property_kept (v w e ok : Bool) : shouldIgnore false v w e ok = false := by
  simp [shouldIgnore]

theorem var_reference_kept (k w e ok : Bool) : shouldIgnore k true w e ok = false := by
  simp [shouldIgnore]

theorem css_wide_keyword_kept (k v e ok : Bool) : shouldIgnore k v true e ok = false := by
  simp [shouldIgnore]

theorem valid_value_kept (k v w : Bool) : shouldIgnore k v w false true = false := by
  cases k <;> cases v <;> cases w <;> rfl

theorem invalid_known_value_dropped : shouldIgnore true false false false false = true := rfl

theorem empty_known_value_dropped (ok : Bool) : shouldIgnore true false false true ok = true := by
  cases ok <;> rfl

/-- `IsValidLineHeight` for the numeric branch. -/
def lineHeightNumberValid (x : Rat) : Bool := decide (0 < x)

theorem zero_line_height_invalid : lineHeightNumberValid 0 = false := by decide

theorem negative_line_height_invalid (x : Rat) (h : x < 0) : lineHeightNumberValid x = false := by
  simp only [lineHeightNumberValid, decide_eq_false_iff_not]; grind

theorem positive_line_height_valid (x : Rat) (h : 0 < x) : lineHeightNumberValid x = true := by
  simp [lineHeightNumberValid, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Compatibility/SvgComputedStyle"
  [
    ⟨``unknown_property_kept, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L689-L701", ["styling.StylingWithCSS"],
      "Unknown properties are never dropped by validation."⟩,
    ⟨``var_reference_kept, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L689-L701", ["styling.StylingWithCSS"],
      "Declarations with var() are validated later, not dropped."⟩,
    ⟨``css_wide_keyword_kept, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L689-L701", ["styling.Inheritance"],
      "CSS-wide keywords are always accepted."⟩,
    ⟨``valid_value_kept, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L689-L701", ["styling.StylingWithCSS"],
      "Valid non-empty values are kept."⟩,
    ⟨``invalid_known_value_dropped, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L689-L701", ["styling.StylingWithCSS"],
      "Invalid values of known properties are dropped."⟩,
    ⟨``empty_known_value_dropped, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L699-L700", ["styling.StylingWithCSS"],
      "Empty values of known properties are dropped."⟩,
    ⟨``zero_line_height_invalid, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L725-L738", [],
      "line-height: 0 is rejected."⟩,
    ⟨``negative_line_height_invalid, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L725-L738", [],
      "Negative line-height is rejected."⟩,
    ⟨``positive_line_height_valid, .impl, s, "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L725-L738", [],
      "Positive line-height numbers are accepted."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleValidation
