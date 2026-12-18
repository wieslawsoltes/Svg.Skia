import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascade

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.cs — cascade lookups and feature flags, general
  # theorems

  `SvgComputedStyleCascade.lean` models the cascade helpers with worked examples. These theorems
  characterise them for every input:

  * `GetOwnCascadedStyleFeatureFlags` raises exactly the requested flags whose declaration is a
    candidate; `AddCascadedStyleFeatureFlag` adds exactly the declared flag and keeps every other
    one; the geometry flag is sticky;
  * the candidate tests: a feature value is a candidate exactly when it is set and is none of
    `initial`, `unset` and the initial value; marker values exactly when set and none of `none`,
    `initial`, `inherit`, `unset`; cursors exactly when set and not `inherit`; `enable-background`
    exactly for `new` alone or followed by a separator;
  * the property sets: exactly the four marker properties and the nine geometry properties;
  * `TryGetHighestCssDeclaration` returns the last (highest) rule that is not the presentation
    attribute, and nothing when every rule is the presentation attribute; the exact-case
    declaration wins over the case-insensitive one.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascadeGeneral

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascade

/-! ### Feature flags -/

/-- Own flags are exactly the requested flags whose declaration is a candidate. -/
theorem own_flags_iff (r c : Flags) (f : Nat) : ownFlags r c f = true ↔ r f = true ∧ c f = true := by
  simp [ownFlags, inter]

/-- A declared flag is added and every other flag is kept. -/
theorem add_flag_declared (fl : Flags) (f g : Nat) : addFlag fl (some true) f g = (fl g || g == f) := rfl

/-- An undeclared or non-candidate declaration changes nothing. -/
theorem add_flag_other (fl : Flags) (d : Option Bool) (hd : d ≠ some true) (f : Nat) : addFlag fl d f = fl := by
  unfold addFlag
  split
  · contradiction
  · rfl

/-- Adding never removes a flag. -/
theorem add_flag_monotone (fl : Flags) (d : Option Bool) (f g : Nat) (h : fl g = true) : addFlag fl d f g = true := by
  unfold addFlag; split <;> simp [h]

/-- The geometry flag is raised exactly when already raised or requested and found. -/
theorem add_geometry_iff (r a f : Bool) : addGeometry r a f = true ↔ a = true ∨ (r = true ∧ f = true) := by
  simp [addGeometry]

/-! ### Candidate values -/

theorem feature_candidate_iff (v i : String) :
    featureCandidate v i = true ↔ v ≠ "" ∧ v ≠ "initial" ∧ v ≠ "unset" ∧ v ≠ i := by
  simp [featureCandidate, and_assoc]

theorem marker_candidate_iff (v : String) :
    markerCandidate v = true ↔ v ≠ "" ∧ v ≠ "none" ∧ v ≠ "initial" ∧ v ≠ "inherit" ∧ v ≠ "unset" := by
  simp [markerCandidate]

theorem cursor_candidate_iff (v : String) : cursorCandidate v = true ↔ v ≠ "" ∧ v ≠ "inherit" := by
  simp [cursorCandidate]

/-- `new` alone, or followed by white space or a comma, is an `enable-background` candidate. -/
theorem enable_background_new (rest : List Char) (h : rest = [] ∨ ∃ c t, rest = c :: t ∧ (c.isWhitespace = true ∨ c = ',')) :
    enableBackgroundCandidate ("new".toList ++ rest) = true := by
  rcases h with rfl | ⟨c, t, rfl, hc⟩
  · decide
  · unfold enableBackgroundCandidate
    rcases hc with hc | rfl
    · simp [hc]
    · simp

/-- Every `enable-background` candidate starts with `new`. -/
theorem enable_background_prefix (v : List Char) (h : enableBackgroundCandidate v = true) : "new".toList.isPrefixOf v = true := by
  unfold enableBackgroundCandidate at h
  simp only [Bool.and_eq_true] at h
  exact h.1

/-! ### Property sets -/

theorem marker_property_iff (n : String) :
    markerProperty n = true ↔ n = "marker" ∨ n = "marker-start" ∨ n = "marker-mid" ∨ n = "marker-end" := by
  simp [markerProperty]

theorem geometry_property_iff (n : String) :
    geometryProperty n = true ↔
      n = "x" ∨ n = "y" ∨ n = "width" ∨ n = "height" ∨ n = "rx" ∨ n = "ry" ∨ n = "cx" ∨ n = "cy" ∨ n = "r" := by
  simp [geometryProperty]

/-! ### Declaration lookup -/

/-- When every rule is the presentation attribute, there is no CSS declaration. -/
theorem highest_css_presentation_only (k : Int) (rules : List (Int × String)) (h : ∀ r ∈ rules, r.1 = k) :
    highestCss k rules = none := by
  unfold highestCss
  rw [List.find?_eq_none.mpr]
  · rfl
  · intro x hx
    have := h x (List.mem_reverse.mp hx)
    simp [this]

/-- The last rule wins when it is not the presentation attribute. -/
theorem highest_css_last (k : Int) (rules : List (Int × String)) (r : Int × String) (h : r.1 ≠ k) :
    highestCss k (rules ++ [r]) = some r.2 := by
  simp [highestCss, h]

/-- The exact-case declaration wins over the case-insensitive one. -/
theorem css_declaration_exact_first (k : Int) (e c : List (Int × String)) (v : String) (h : highestCss k e = some v) :
    cssDeclaration k (some e) (some c) = some v := by
  simp [cssDeclaration, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.cs"
  let st := ["styling.StylingWithCSS", "styling.UsingPresentationAttributes"]
  [ ⟨``css_declaration_exact_first, .impl, s, f, "L1016-L1034", st, "The exact-case CSS declaration wins."⟩,
    ⟨``highest_css_presentation_only, .impl, s, f, "L1061-L1074", st, "Presentation attributes alone give no CSS declaration."⟩,
    ⟨``highest_css_last, .impl, s, f, "L1061-L1074", st, "The highest non-presentation rule wins."⟩,
    ⟨``own_flags_iff, .impl, s, f, "L1076-L1272", st, "Own feature flags are exactly the requested candidate flags."⟩,
    ⟨``add_geometry_iff, .impl, s, f, "L1399-L1420", [], "The geometry flag is sticky and needs a found declaration."⟩,
    ⟨``add_flag_declared, .impl, s, f, "L1442-L1521", [], "A declared flag is added."⟩,
    ⟨``add_flag_other, .impl, s, f, "L1442-L1521", [], "Undeclared flags change nothing."⟩,
    ⟨``add_flag_monotone, .impl, s, f, "L1442-L1521", [], "Adding a flag never removes one."⟩,
    ⟨``cursor_candidate_iff, .impl, s, f, "L1542-L1547", ["property.cursor"], "Cursor candidates are set and not inherit."⟩,
    ⟨``enable_background_new, .impl, s, f, "L1549-L1556", ["property.enable-background"], "new, alone or with a separator, is a candidate."⟩,
    ⟨``enable_background_prefix, .impl, s, f, "L1549-L1556", ["property.enable-background"], "Every candidate starts with new."⟩,
    ⟨``marker_property_iff, .impl, s, f, "L1572-L1578", ["property.marker"], "Exactly the four marker properties."⟩,
    ⟨``geometry_property_iff, .impl, s, f, "L1580-L1595", [], "Exactly the nine geometry length properties."⟩,
    ⟨``marker_candidate_iff, .impl, s, f, "L1597-L1605", ["property.marker"], "Marker candidates are set and not none/initial/inherit/unset."⟩,
    ⟨``feature_candidate_iff, .impl, s, f, "L1607-L1614", [], "Feature candidates are set and not initial/unset/the initial value."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascadeGeneral
