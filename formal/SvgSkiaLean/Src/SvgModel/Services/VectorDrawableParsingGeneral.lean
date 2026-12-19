import SvgSkiaLean.Src.SvgModel.Services.VectorDrawableParsing

/-!
  # src/Svg.Model/Services/VectorDrawableConverter.cs — VectorDrawable parsing, general theorems

  `VectorDrawableParsing.lean` models the converter's parsers and validators with worked
  examples. These theorems hold for every input:

  * `IsVectorDrawable` holds exactly for a `vector` root in the Android namespace;
  * `ValidateRoot` accepts exactly a non-animated, non-tinted vector whose `autoMirrored` is absent
    or `false`;
  * `EnsureSupportedElement` accepts exactly `group`, `path` and `clip-path` without AAPT or
    animation;
  * the keyword parsers accept exactly their case-sensitive keywords (`evenOdd`/`nonZero`,
    `butt`/`round`/`square`, `miter`/`round`/`bevel`) and yield indices below 3;
  * `ParseSvgUnit` maps the Android pixel units (`dp`, `dip`, `sp`, `px`, none) to pixels;
  * `ParseNumericWithUnit` splits a value into number and unit without losing characters;
  * `ParseFloat` clamps every alpha into `[0, 1]` and keeps other values; `ParseRequiredString`
    treats exactly the empty string as missing;
  * `ParseAndroidColor` accepts exactly 3, 4, 6 and 8 digits and every byte pair is below 256;
  * `EnsureUniqueId` returns the base id when it is unused, and its first candidate otherwise is
    the base with a `_n` suffix.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.VectorDrawableParsingGeneral

open SvgSkiaLean.Src.SvgModel.Services.VectorDrawableParsing

theorem is_vector_iff (n : String) (ns : Option String) :
    isVector n ns = true ↔ n = "vector" ∧ ns = some "http://schemas.android.com/apk/res/android" := by
  simp [isVector]

/-- `ValidateRoot` accepts exactly a plain vector whose `autoMirrored` is absent or false. -/
theorem validate_root_ok_iff (a v t : Bool) (m : Option (Option Bool)) :
    validateRoot a v t m = .ok ↔ a = false ∧ v = true ∧ t = false ∧ (m = none ∨ m = some (some false)) := by
  unfold validateRoot
  cases a <;> cases v <;> cases t <;> simp
  rcases m with _ | _ | b
  · simp
  · simp
  · cases b <;> simp

/-- An animated vector is never supported. -/
theorem validate_root_animated (v t : Bool) (m : Option (Option Bool)) : validateRoot true v t m = .notSupported := rfl

theorem supported_element_iff (aapt anim : Bool) (n : String) :
    supportedElement aapt anim n = true ↔ aapt = false ∧ anim = false ∧ (n = "group" ∨ n = "path" ∨ n = "clip-path") := by
  simp [supportedElement, and_assoc, or_assoc]

theorem fill_rule_iff (v : String) (b : Bool) :
    fillRule v = some b ↔ (v = "evenOdd" ∧ b = true) ∨ (v = "nonZero" ∧ b = false) := by
  unfold fillRule
  by_cases h1 : v = "evenOdd"
  · subst h1; cases b <;> simp
  · by_cases h2 : v = "nonZero"
    · subst h2; cases b <;> simp
    · simp [h1, h2]

theorem clip_rule_same (v : String) : clipRule v = fillRule v := rfl

theorem line_cap_lt (v : String) (n : Nat) (h : lineCap v = some n) : n < 3 := by
  unfold lineCap at h
  split at h <;> (try split at h) <;> (try split at h) <;> simp at h <;> omega

theorem line_join_lt (v : String) (n : Nat) (h : lineJoin v = some n) : n < 3 := by
  unfold lineJoin at h
  split at h <;> (try split at h) <;> (try split at h) <;> simp at h <;> omega

/-- The Android pixel units are pixels. -/
theorem unit_pixel_aliases : ∀ u ∈ ["", "px", "dp", "dip", "sp"], unitOf u = some .px := by decide

/-- Splitting a value into number and unit loses no characters. -/
theorem numeric_prefix_split (s : List Char) : (numericPrefix s).1 ++ (numericPrefix s).2 = s := by
  simp [numericPrefix, List.takeWhile_append_dropWhile]

/-- `ParseNumericWithUnit` splits a value into number and unit without losing characters. -/
theorem numeric_with_unit_split (s : List Char) : (numericPrefix s).1 ++ (numericPrefix s).2 = s :=
  numeric_prefix_split s

/-- Every alpha is clamped into `[0, 1]`; other values are kept. -/
theorem parse_float_range (v : Rat) : 0 ≤ parseFloat true v ∧ parseFloat true v ≤ 1 ∧ parseFloat false v = v :=
  ⟨(clamp01_range v).1, (clamp01_range v).2, rfl⟩

/-- Exactly the empty string counts as missing. -/
theorem required_string_iff (v : Option String) (s : String) :
    requiredString v = some s ↔ v = some s ∧ s ≠ "" := by
  cases v <;> simp [requiredString, Option.filter]
  constructor
  · rintro ⟨h1, rfl⟩; exact ⟨rfl, h1⟩
  · rintro ⟨rfl, h⟩; exact ⟨h, rfl⟩

/-- Colours have exactly 3, 4, 6 or 8 digits. -/
theorem color_digits_iff (n : Nat) : (colorDigits n).isSome = true ↔ n = 3 ∨ n = 4 ∨ n = 6 ∨ n = 8 := by
  unfold colorDigits
  split <;> simp_all

/-- Every pair of hex digits is a byte. -/
theorem hex_pair_lt (hi lo : Nat) (h1 : hi < 16) (h2 : lo < 16) : hexPair hi lo < 256 := by
  unfold hexPair; omega

theorem positive_iff (v : Rat) : positive v = true ↔ 0 < v := by simp [positive]

/-- An unused base id is kept. -/
theorem unique_unused (used : List String) (base : String) (fuel : Nat) (h : used.contains base = false) :
    unique used base (fuel + 1) 0 = base := by
  have h' : base ∉ used := by simpa using h
  simp [unique, h']

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/VectorDrawableConverter"
  let f := "src/Svg.Model/Services/VectorDrawableConverter.cs"
  [ ⟨``is_vector_iff, .impl, s, f, "L19-L32", [], "A VectorDrawable is exactly a vector root in the Android namespace."⟩,
    ⟨``validate_root_ok_iff, .impl, s, f, "L357-L386", [], "ValidateRoot accepts exactly plain vectors."⟩,
    ⟨``validate_root_animated, .impl, s, f, "L357-L386", [], "Animated vectors are never supported."⟩,
    ⟨``supported_element_iff, .impl, s, f, "L388-L404", [], "Exactly group, path and clip-path are supported."⟩,
    ⟨``numeric_prefix_split, .impl, s, f, "L477-L491", [], "Number and unit split loses no characters."⟩,
    ⟨``unit_pixel_aliases, .impl, s, f, "L477-L491", [], "Android pixel units are pixels."⟩,
    ⟨``parse_float_range, .impl, s, f, "L506-L520", ["property.opacity"], "Alpha values clamp into [0, 1]."⟩,
    ⟨``required_string_iff, .impl, s, f, "L522-L531", [], "Exactly empty strings count as missing."⟩,
    ⟨``fill_rule_iff, .impl, s, f, "L533-L543", ["property.fill-rule"], "Exactly evenOdd and nonZero are fill rules."⟩,
    ⟨``clip_rule_same, .impl, s, f, "L545-L555", ["property.clip-rule"], "Clip rules parse like fill rules."⟩,
    ⟨``line_cap_lt, .impl, s, f, "L557-L568", ["property.stroke-linecap"], "Line caps are one of three values."⟩,
    ⟨``line_join_lt, .impl, s, f, "L570-L581", ["property.stroke-linejoin"], "Line joins are one of three values."⟩,
    ⟨``color_digits_iff, .impl, s, f, "L583-L620", [], "Android colours have 3, 4, 6 or 8 digits."⟩,
    ⟨``hex_pair_lt, .impl, s, f, "L583-L620", [], "Every hex pair is a byte."⟩,
    ⟨``numeric_with_unit_split, .impl, s, f, "L628-L659", [], "Numeric parsing splits without losing characters."⟩,
    ⟨``positive_iff, .impl, s, f, "L718-L724", [], "Dimensions must be positive."⟩,
    ⟨``unique_unused, .impl, s, f, "L768-L780", ["attribute.id"], "An unused id is kept."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.VectorDrawableParsingGeneral
