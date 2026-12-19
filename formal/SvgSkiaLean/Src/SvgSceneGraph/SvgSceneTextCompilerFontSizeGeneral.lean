import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerNaturalAdvances

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs — simple font-size resolution and custom
  # OpenType properties, general theorems

  `SvgSceneTextCompilerNaturalAdvances.lean` models these helpers with worked examples. These
  theorems hold for every input:

  * `TryResolveSimpleFontSizeUnit`: absolute units resolve to their device value, relative units
    (`%`, `em`, `ex`) are never resolved on the fast path;
  * `TryResolveSimpleSpecifiedFontSize`: the font-size attribute wins over the cascaded value;
    a missing value is not specified, and a cascaded value that fails to parse is unsupported;
  * `TryResolveSimpleTextMetricsFontSize`: the nearest resolved ancestor size wins, an unsupported
    ancestor stops the fast path, and with nothing specified the size is 12; the result is always
    the default or one of the resolved sizes;
  * `HasCustomTextOpenTypePaintProperty`: blank, `inherit`, `unset`, `initial` and the default
    value are never custom.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFontSizeGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerNaturalAdvances

/-- Absolute units resolve to their device value. -/
theorem size_unit_absolute (d : Rat) : sizeUnit .px d = .resolved d ∧ sizeUnit .pt d = .resolved d := by
  simp [sizeUnit]

/-- Relative units are never resolved on the fast path. -/
theorem size_unit_relative_all (d : Rat) :
    sizeUnit .percent d = .unsupported ∧ sizeUnit .em d = .unsupported ∧ sizeUnit .ex d = .unsupported := by
  simp [sizeUnit]

/-- The font-size attribute wins over the cascaded value. -/
theorem specified_attribute_wins (u : SvgSceneTextCompilerNaturalAdvances.Unit) (v : Rat) (c : Option (Option (SvgSceneTextCompilerNaturalAdvances.Unit × Rat))) :
    specifiedSize (some (u, v)) c = sizeUnit u v := rfl

/-- Without an attribute, the cascaded value is used. -/
theorem specified_cascaded (u : SvgSceneTextCompilerNaturalAdvances.Unit) (v : Rat) : specifiedSize none (some (some (u, v))) = sizeUnit u v := rfl

/-- With neither, the size is not specified. -/
theorem specified_missing : specifiedSize none none = .notSpecified := rfl

/-- The nearest resolved ancestor size wins. -/
theorem metrics_nearest (d : Nat) (v : Rat) (ss : List Status) : metricsSize (d + 1) (.resolved v :: ss) = some v := rfl

/-- An unsupported ancestor stops the fast path. -/
theorem metrics_unsupported (d : Nat) (ss : List Status) : metricsSize (d + 1) (.unsupported :: ss) = none := rfl

/-- With nothing specified on the chain, the size is the default 12. -/
theorem metrics_all_unspecified (d : Nat) (ss : List Status) (h : ∀ s ∈ ss, s = .notSpecified) :
    metricsSize d ss = some 12 := by
  induction ss generalizing d with
  | nil => cases d <;> rfl
  | cons s rest ih =>
    cases d with
    | zero => rfl
    | succ d =>
      rw [h s (by simp)]
      exact ih d (fun x hx => h x (by simp [hx]))

/-- The result is always the default 12 or one of the resolved sizes on the chain. -/
theorem metrics_source (d : Nat) (ss : List Status) (v : Rat) (h : metricsSize d ss = some v) :
    v = 12 ∨ .resolved v ∈ ss := by
  induction ss generalizing d with
  | nil => cases d <;> simp_all [metricsSize]
  | cons s rest ih =>
    cases d with
    | zero => simp [metricsSize] at h; exact Or.inl h.symm
    | succ d =>
      cases s with
      | resolved w => simp [metricsSize] at h; subst h; exact Or.inr (by simp)
      | unsupported => simp [metricsSize] at h
      | notSpecified =>
        rcases ih d h with h1 | h1
        · exact Or.inl h1
        · exact Or.inr (by simp [h1])

/-- Blank, `inherit`, `unset`, `initial` and the default value are never custom. -/
theorem custom_value_reserved (d : String) :
    customValue none d = false ∧ customValue (some "inherit") d = false ∧ customValue (some "unset") d = false ∧
    customValue (some "initial") d = false ∧ customValue (some d) d = false := by
  simp [customValue]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs"
  let r := ["property.font-size"]
  [ ⟨``custom_value_reserved, .impl, s, f, "L455-L472", [], "Blank, inherit, unset, initial and default values are never custom."⟩,
    ⟨``metrics_nearest, .impl, s, f, "L474-L503", r, "The nearest resolved ancestor font size wins."⟩,
    ⟨``metrics_unsupported, .impl, s, f, "L474-L503", r, "An unsupported ancestor font size stops the fast path."⟩,
    ⟨``metrics_all_unspecified, .impl, s, f, "L474-L503", r, "With nothing specified, the font size is 12."⟩,
    ⟨``metrics_source, .impl, s, f, "L474-L503", r, "The resolved font size is the default or a resolved ancestor size."⟩,
    ⟨``specified_attribute_wins, .impl, s, f, "L505-L541", r, "The font-size attribute wins over the cascaded value."⟩,
    ⟨``specified_cascaded, .impl, s, f, "L505-L541", r, "Without an attribute, the cascaded font-size is used."⟩,
    ⟨``specified_missing, .impl, s, f, "L505-L541", r, "Without either, the font size is not specified."⟩,
    ⟨``size_unit_absolute, .impl, s, f, "L543-L557", r, "Absolute font sizes resolve to their device value."⟩,
    ⟨``size_unit_relative_all, .impl, s, f, "L543-L557", r, "Relative font sizes are not resolved on the fast path."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFontSizeGeneral
