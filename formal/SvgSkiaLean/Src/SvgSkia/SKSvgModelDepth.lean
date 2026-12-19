import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.Model.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgModelDepth

/-- Static `Draw`: the canvas receives the model exactly when one was created. -/
def drawn {P : Type} (picture : Option P) : List P := picture.toList

theorem draw_spec {P : Type} (p : Option P) : drawn p = [] ↔ p = none := by
  cases p <;> simp [drawn]

/-- `AnimationTime`: the controller clock, or zero without a controller. -/
def animationTime (clock : Option Rat) : Rat := clock.getD 0

theorem animation_time_spec (t : Rat) :
    animationTime none = 0 ∧ animationTime (some t) = t := by simp [animationTime]

/-- `AreSameVisualSelectionLine` on (top, bottom) spans with non-negative heights. -/
def sameLine (t1 b1 t2 b2 : Rat) : Bool :=
  let overlap := min b1 b2 - max t1 t2
  let minH := min (b1 - t1) (b2 - t2)
  decide (minH > 0) && decide (overlap ≥ minH / 2)

theorem same_line_symm (t1 b1 t2 b2 : Rat) : sameLine t1 b1 t2 b2 = sameLine t2 b2 t1 b1 := by
  have h1 : min b1 b2 = min b2 b1 := by grind
  have h2 : max t1 t2 = max t2 t1 := by grind
  have h3 : min (b1 - t1) (b2 - t2) = min (b2 - t2) (b1 - t1) := by grind
  simp only [sameLine, h1, h2, h3]

theorem same_line_refl (t b : Rat) (h : t < b) : sameLine t b t b = true := by
  have h1 : min b b = b := by grind
  have h2 : max t t = t := by grind
  have h3 : min (b - t) (b - t) = b - t := by grind
  simp only [sameLine, h1, h2, h3, Bool.and_eq_true, decide_eq_true_eq]
  constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.Model"
  let f := "src/Svg.Skia/SKSvg.Model.cs"
  [ ⟨``draw_spec, .impl, s, f, "L99-L113", [], "Static drawing paints only a created model."⟩,
    ⟨``animation_time_spec, .impl, s, f, "L180-L180", [], "Animation time is zero without a controller."⟩,
    ⟨``same_line_symm, .impl, s, f, "L391-L396", [], "Visual line grouping is symmetric."⟩,
    ⟨``same_line_refl, .impl, s, f, "L391-L396", [], "A positive-height extent is on its own line."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgModelDepth
