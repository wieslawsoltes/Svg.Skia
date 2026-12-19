import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs — quantified laws

  CSS `rgb()` component parsing (number or percentage, clamped to a byte).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart04Depth

/-- `ToByte` on an integral value: clamp to `[0, 255]`. -/
def toByte (x : Int) : Int := if x < 0 then 0 else if x > 255 then 255 else x

/-- `TryParseCssRgbComponent`: `parsed` is the finite float parse (or `none`); percentages are
    scaled by 255/100. -/
def rgbComponent (isPercent : Bool) (parsed : Option Int) : Option Int :=
  match parsed with
  | none => none
  | some p => some (toByte (if isPercent then p * 255 / 100 else p))

/-- Components are always bytes; `100%` and above give 255, non-positive values give 0, and an
    in-range plain number is kept exactly. -/
theorem rgb_component_byte (isPercent : Bool) (parsed : Option Int) :
    (∀ b, rgbComponent isPercent parsed = some b → 0 ≤ b ∧ b ≤ 255) ∧
    (∀ p, parsed = some p → p ≤ 0 → rgbComponent isPercent parsed = some 0) ∧
    (∀ p, parsed = some p → isPercent = true → 100 ≤ p → rgbComponent isPercent parsed = some 255) ∧
    (∀ p, parsed = some p → isPercent = false → 0 ≤ p → p ≤ 255 → rgbComponent isPercent parsed = some p) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro b h
    cases parsed with
    | none => simp [rgbComponent] at h
    | some p =>
      simp only [rgbComponent, Option.some.injEq] at h
      subst h; unfold toByte; split <;> (try split) <;> omega
  · rintro p rfl hp
    cases isPercent
    · simp [rgbComponent, toByte]; omega
    · have : p * 255 / 100 ≤ 0 := Int.ediv_nonpos_of_nonpos_of_neg (by omega) (by omega)
      simp only [rgbComponent, toByte, ↓reduceIte, Option.some.injEq]; split <;> omega
  · rintro p rfl rfl hp
    have : 255 ≤ p * 255 / 100 := by omega
    simp only [rgbComponent, toByte, ↓reduceIte, Option.some.injEq]; split <;> (try split) <;> omega
  · rintro p rfl rfl h0 h1
    simp only [rgbComponent, toByte, Bool.false_eq_true, ↓reduceIte, Option.some.injEq]
    split <;> (try split) <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext.Part04"
  let f := "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs"
  [ ⟨``rgb_component_byte, .impl, s, f, "L161-L180", [], "rgb() components are clamped bytes; 100% maps to 255 and plain in-range numbers are kept."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart04Depth
