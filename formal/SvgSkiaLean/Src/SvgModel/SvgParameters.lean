import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/SvgParameters.cs, ISvgAssetLoader.cs — load parameters and asset loader contracts.
-/

namespace SvgSkiaLean.Src.SvgModel.SvgParameters

/-- `SvgParameters(entities, css)` deconstructs to its components (record struct round trip). -/
structure P where
  entities : Option (List (String × String))
  css : Option String
  deriving DecidableEq

def deconstruct (p : P) : Option (List (String × String)) × Option String := (p.entities, p.css)

theorem deconstruct_roundtrip (p : P) : P.mk (deconstruct p).1 (deconstruct p).2 = p := by cases p; rfl

/-- `ShapedGlyphRun`: glyphs, points and clusters are parallel arrays; a well-formed run has equal
    lengths so every glyph has a position and a cluster. -/
def wellFormedRun (glyphs points clusters : Nat) : Bool := glyphs == points && points == clusters

theorem well_formed_run_lengths (g p c : Nat) (h : wellFormedRun g p c = true) : g = p ∧ p = c := by
  simp [wellFormedRun] at h; exact h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgParameters"
  [
    ⟨``deconstruct_roundtrip, .impl, s, "src/Svg.Model/SvgParameters.cs", "L8-L29", [],
      "SvgParameters deconstruction round-trips."⟩,
    ⟨``well_formed_run_lengths, .impl, s, "src/Svg.Model/ISvgAssetLoader.cs", "L10-L79", ["text.TextLayout"],
      "Well-formed shaped glyph runs have parallel arrays of equal length."⟩ ]

end SvgSkiaLean.Src.SvgModel.SvgParameters
