import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.cs — `GetGlyphTransY` (SVG fonts)

  SVG 1.1 §10.9.2: when scripts are mixed on a line, glyphs of each script are aligned on their
  own script's baseline, as positioned by the dominant baseline table.

  `GetGlyphTransY` resolves the glyph's script baseline (`ResolveScriptBaseline`: ideographic,
  hanging, mathematical or alphabetic from the characters) and the dominant baseline, reads both
  coordinates from the font's baseline table (`GetBaselineCoordinate`), and returns
  `scriptCoordinate * glyphScale + (dominantCoordinate - scriptCoordinate) * tableScale`, where
  `tableScale` is the baseline-table size (the parent's font size unless the element creates its
  own table).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontBaselineAlignment

/-- `GetGlyphTransY`: script coordinate `s`, dominant coordinate `d`, glyph scale `g`, table
    scale `t`. -/
def transY (s d g t : Rat) : Rat := s * g + (d - s) * t

/-- Every glyph's own script baseline (at `s * g` in its scaled em) is moved to the position of
    that baseline in the dominant baseline table (`(d - s) * t` from the dominant baseline), so
    glyphs of different scripts and sizes line up on their respective baselines. -/
theorem script_baseline_on_table (s d g t : Rat) : transY s d g t - s * g = (d - s) * t := by
  unfold transY; grind

/-- Two glyphs of different scripts in the same baseline table are offset exactly by the
    distance between their baselines in that table (scaled by their own sizes). -/
theorem mixed_scripts_aligned (s₁ s₂ d g₁ g₂ t : Rat) :
    (transY s₁ d g₁ t - s₁ * g₁) - (transY s₂ d g₂ t - s₂ * g₂) = (s₂ - s₁) * t := by
  unfold transY; grind

/-- With the glyph at the table size, the shift is the dominant baseline alone. -/
theorem same_size_dominant (s d g : Rat) : transY s d g g = d * g := by
  unfold transY; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  [ ⟨``script_baseline_on_table, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs", "L412-L421",
      ["text.BaselineAlignmentProperties#1", "property.alignment-baseline"],
      "Each glyph's script baseline is placed on that baseline of the dominant baseline table."⟩,
    ⟨``mixed_scripts_aligned, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs", "L412-L421", ["text.BaselineAlignmentProperties#1"],
      "Glyphs of different scripts are offset by the distance between their table baselines."⟩,
    ⟨``same_size_dominant, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs", "L412-L421", ["property.dominant-baseline"],
      "At the table size the shift is the dominant baseline coordinate."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontBaselineAlignment
