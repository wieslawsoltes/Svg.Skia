import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `RoundGlyphOrientation`

  SVG 1.1 §10.7.3: a `glyph-orientation-vertical` angle is restricted to 0, 90, 180 and 270
  degrees, and the user agent rounds the value to the closest permitted value. C# computes
  `k = floor((x + 45) / 90)` and returns `(k mod 4) · 90`. Modelled on integer degrees (the
  floor division is exact there).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneGlyphOrientationRounding

def quarterTurns (x : Int) : Int := (x + 45) / 90

def roundOrientation (x : Int) : Int := (quarterTurns x % 4) * 90

/-- The result is always one of the permitted angles. -/
theorem result_permitted (x : Int) :
    roundOrientation x = 0 ∨ roundOrientation x = 90 ∨ roundOrientation x = 180 ∨
    roundOrientation x = 270 := by
  unfold roundOrientation; omega

/-- The chosen multiple of 90 is the closest one: within 45 degrees of the specified angle. -/
theorem closest_multiple (x : Int) : x - 45 < 90 * quarterTurns x ∧ 90 * quarterTurns x ≤ x + 45 := by
  unfold quarterTurns; omega

/-- The result denotes the same direction as that closest multiple (modulo a full turn). -/
theorem result_same_direction (x : Int) : (roundOrientation x - 90 * quarterTurns x) % 360 = 0 := by
  unfold roundOrientation; omega

/-- Permitted angles are kept unchanged. -/
theorem permitted_fixed (x : Int) (h : x = 0 ∨ x = 90 ∨ x = 180 ∨ x = 270) : roundOrientation x = x := by
  unfold roundOrientation quarterTurns; omega

/-- Rounding is idempotent. -/
theorem round_idempotent (x : Int) : roundOrientation (roundOrientation x) = roundOrientation x :=
  permitted_fixed _ (result_permitted x)

/-- The vectors of the C# test: 80 → 90, 100 → 90, 10 → 0, 350 → 0, -90 → 270. -/
theorem rounding_vectors :
    roundOrientation 80 = 90 ∧ roundOrientation 100 = 90 ∧ roundOrientation 10 = 0 ∧
    roundOrientation 350 = 0 ∧ roundOrientation (-90) = 270 := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``result_permitted, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L578-L586", ["text.GlyphOrientation#4", "property.glyph-orientation-vertical"],
      "RoundGlyphOrientation always yields 0, 90, 180 or 270 degrees."⟩,
    ⟨``closest_multiple, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L578-L586", ["text.GlyphOrientation#4"],
      "RoundGlyphOrientation picks the multiple of 90 closest to the specified angle."⟩,
    ⟨``result_same_direction, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L578-L586", ["text.GlyphOrientation#4"],
      "The rounded angle is that closest multiple modulo a full turn."⟩,
    ⟨``permitted_fixed, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L578-L586", ["text.GlyphOrientation"],
      "Permitted glyph-orientation angles are unchanged."⟩,
    ⟨``round_idempotent, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L578-L586", ["text.GlyphOrientation"],
      "Rounding glyph-orientation angles is idempotent."⟩,
    ⟨``rounding_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L555-L586", ["text.GlyphOrientation#4"],
      "Glyph-orientation rounding vectors shared with GlyphOrientationRoundingTests."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneGlyphOrientationRounding
