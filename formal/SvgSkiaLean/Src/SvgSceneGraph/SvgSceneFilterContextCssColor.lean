import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssColorMath

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — CSS colours in `drop-shadow()`

  `TryParseCssColor` (`currentColor`, else a concrete CSS colour), `GetCurrentColor` (the element's
  `color`, else opaque black), `TryParseCssFunctionalColor` (`rgb()` before `hsl()`),
  `TryParseCssRgbColorFunction`, `TryParseCssHslColorFunction`, `TrySplitCssColorComponents`
  (legacy comma form with 3–4 parts, or space form with an optional `/ alpha`),
  `TryParseCssRgbComponent`, `TryParseCssAlpha`, `TryParseCssHue`, `TryParseCssPercentage01`.
  Number parsing is abstract (`Option Rat`); tokens carry a `%` flag.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssColor

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssColorMath

/-- A numeric token: its number (`none` when unparsable/non-finite) and whether it ended in `%`. -/
structure NumTok where
  num : Option Rat
  pct : Bool

/-- `TryParseCssRgbComponent`: `n%` scales to `n * 255 / 100`, then `ToByte`. -/
def rgbComponent (t : NumTok) : Option Int :=
  t.num.map fun n => toByte (if t.pct then n * 255 / 100 else n)

/-- `TryParseCssAlpha`: a missing alpha is opaque; `n%` is `n / 100`; clamped to `[0, 1]`. -/
def alphaByte (t : Option NumTok) : Option Int :=
  match t with
  | none => some 255
  | some t => t.num.map fun n => toByte (clamp (if t.pct then n / 100 else n) 0 1 * 255)

theorem missing_alpha_opaque : alphaByte none = some 255 := rfl

theorem alpha_extremes (n : Rat) (pct : Bool) (h : n ≤ 0) : alphaByte (some ⟨some n, pct⟩) = some 0 := by
  have : clamp (if pct then n / 100 else n) 0 1 = 0 := by
    unfold clamp; cases pct <;> simp only [ite_true, Bool.false_eq_true, ite_false] <;> split <;> (try split) <;> grind
  simp only [alphaByte, Option.map_some, this]
  decide +kernel

theorem rgb_component_vectors :
    rgbComponent ⟨some 100, true⟩ = some 255 ∧ rgbComponent ⟨some 300, false⟩ = some 255 ∧
    rgbComponent ⟨some (-5), false⟩ = some 0 ∧ rgbComponent ⟨some (127 / 2), false⟩ = some 64 ∧
    rgbComponent ⟨none, false⟩ = none := by
  decide +kernel

/-- `TryParseCssPercentage01`: only percentages, clamped to `[0, 1]`. -/
def percentage01 (t : NumTok) : Option Rat :=
  if t.pct then t.num.map fun n => clamp (n / 100) 0 1 else none

theorem percentage01_range (t : NumTok) (r : Rat) (h : percentage01 t = some r) : 0 ≤ r ∧ r ≤ 1 := by
  unfold percentage01 at h
  split at h
  · cases hn : t.num with
    | none => simp [hn] at h
    | some n =>
      simp only [hn, Option.map_some, Option.some.injEq] at h
      subst h; exact clamp_bounds _ 0 1 (by decide)
  · simp at h

theorem percentage01_requires_percent (n : Option Rat) : percentage01 ⟨n, false⟩ = none := rfl

/-- `TryParseCssHue`: an angle (here in turns) is converted to degrees; a bare number is degrees. -/
def hueDegrees (angleTurns : Option Rat) (number : Option Rat) : Option Rat :=
  match angleTurns with
  | some turns => some (turns * 360)
  | none => number

theorem hue_number_is_degrees (n : Rat) : hueDegrees none (some n) = some n := rfl
theorem hue_turn_vector : hueDegrees (some (1 / 4)) none = some 90 := by decide +kernel

/-- `TrySplitCssColorComponents`: comma parts if there is more than one, else space tokens
    (with `/` as its own token). Returns the three components and the optional alpha. -/
def splitComponents {T : Type} (commaParts : List T) (spaceTokens : List (Option T)) :
    Option (List T × Option T) :=
  match commaParts with
  | [a, b, c] => some ([a, b, c], none)
  | [a, b, c, d] => some ([a, b, c], some d)
  | _ :: _ :: _ => none
  | _ =>
    match spaceTokens with
    | [some a, some b, some c, none, some d] => some ([a, b, c], some d)
    | [some a, some b, some c] => some ([a, b, c], none)
    | _ => none

/-- Whatever succeeds yields exactly three components. -/
theorem split_three_components {T : Type} (cp : List T) (st : List (Option T)) (cs : List T) (al : Option T)
    (h : splitComponents cp st = some (cs, al)) : cs.length = 3 := by
  unfold splitComponents at h
  repeat' split at h
  all_goals (simp only [Option.some.injEq, Prod.mk.injEq, reduceCtorEq] at h)
  all_goals (try (obtain ⟨rfl, -⟩ := h; rfl))

/-- The legacy comma form takes 3 or 4 parts; 2 or 5 parts are invalid. -/
theorem comma_part_counts {T : Type} (a b c d e : T) (st : List (Option T)) :
    splitComponents [a, b] st = none ∧ splitComponents [a, b, c, d, e] st = none ∧
    splitComponents [a, b, c, d] st = some ([a, b, c], some d) := by
  simp [splitComponents]

/-- `TryParseCssRgbColorFunction` from the split components. -/
def rgbColor (cs : List NumTok) (alpha : Option NumTok) : Option (Int × Int × Int × Int) :=
  match cs with
  | [r, g, b] =>
    match rgbComponent r, rgbComponent g, rgbComponent b, alphaByte alpha with
    | some r, some g, some b, some a => some (r, g, b, a)
    | _, _, _, _ => none
  | _ => none

theorem rgb_without_alpha_opaque (r g b : NumTok) (x y z : Int) (hr : rgbComponent r = some x)
    (hg : rgbComponent g = some y) (hb : rgbComponent b = some z) :
    rgbColor [r, g, b] none = some (x, y, z, 255) := by
  simp [rgbColor, hr, hg, hb, missing_alpha_opaque]

/-- `TryParseCssHslColorFunction`: hue, saturation %, lightness %, alpha. -/
def hslColor (hue : Option Rat) (s l : NumTok) (alpha : Option NumTok) : Option (Int × Int × Int × Nat) :=
  match hue, percentage01 s, percentage01 l, alphaByte alpha with
  | some h, some s, some l, some a => some (fromHsl h s l a.toNat)
  | _, _, _, _ => none

/-- HSL saturation and lightness must be percentages. -/
theorem hsl_needs_percentages (h : Option Rat) (s : Option Rat) (l : NumTok) (a : Option NumTok) :
    hslColor h ⟨s, false⟩ l a = none := by
  simp only [hslColor, percentage01_requires_percent]

/-- `TryParseCssFunctionalColor`: `rgb()` is tried first. -/
def functionalColor {C : Type} (rgb hsl : Option C) : Option C := rgb.or hsl

theorem rgb_tried_first {C : Type} (x : C) (hsl : Option C) : functionalColor (some x) hsl = some x := rfl
theorem hsl_fallback {C : Type} (hsl : Option C) : functionalColor none hsl = hsl := rfl

/-- `GetCurrentColor`: the element's `color` when it resolves to a colour, else opaque black. -/
def currentColor (elementColor : Option (Nat × Nat × Nat × Nat)) : Nat × Nat × Nat × Nat :=
  elementColor.getD (0, 0, 0, 255)

theorem current_color_spec (c : Option (Nat × Nat × Nat × Nat)) :
    (∀ x, c = some x → currentColor c = x) ∧ (c = none → currentColor c = (0, 0, 0, 255)) := by
  cases c <;> simp [currentColor]

/-- `TryParseCssColor`: `currentColor` (any case) or a concrete CSS colour. -/
def parseColor (isCurrentColorKeyword : Bool) (element : Option (Nat × Nat × Nat × Nat))
    (concrete : Option (Nat × Nat × Nat × Nat)) : Option (Nat × Nat × Nat × Nat) :=
  if isCurrentColorKeyword then some (currentColor element) else concrete

theorem current_color_keyword (e c : Option (Nat × Nat × Nat × Nat)) :
    parseColor true e c = some (currentColor e) ∧ parseColor false e c = c := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``missing_alpha_opaque, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L182-L206", [], "A missing alpha component is opaque."⟩,
    ⟨``alpha_extremes, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L182-L206", [], "Non-positive alpha values clamp to transparent."⟩,
    ⟨``rgb_component_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L161-L180", [],
      "RGB components: 100% is 255, values clamp to [0, 255] and round half to even."⟩,
    ⟨``percentage01_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L222-L240", [], "HSL percentages are clamped to [0, 1]."⟩,
    ⟨``percentage01_requires_percent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L222-L240", [],
      "HSL saturation/lightness require a percent sign."⟩,
    ⟨``hue_number_is_degrees, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L208-L220", [], "A bare hue number is in degrees."⟩,
    ⟨``hue_turn_vector, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L208-L220", [], "A hue of 0.25turn is 90 degrees."⟩,
    ⟨``split_three_components, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L16-L57", [],
      "TrySplitCssColorComponents always yields three components."⟩,
    ⟨``comma_part_counts, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L16-L57", [],
      "The comma form takes 3 or 4 parts; the fourth is the alpha."⟩,
    ⟨``rgb_without_alpha_opaque, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L455-L475", [],
      "rgb() without alpha is opaque and carries its three components."⟩,
    ⟨``hsl_needs_percentages, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L477-L497", [],
      "hsl() rejects non-percentage saturation."⟩,
    ⟨``rgb_tried_first, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L449-L453", [], "TryParseCssFunctionalColor tries rgb() first."⟩,
    ⟨``hsl_fallback, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L449-L453", [], "Without an rgb() match the hsl() result is used."⟩,
    ⟨``current_color_spec, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L316-L329", ["property.color"],
      "GetCurrentColor is the element's colour, else opaque black."⟩,
    ⟨``current_color_keyword, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L430-L447", ["property.color"],
      "currentColor resolves to the element's colour; other values parse as concrete colours."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssColor
