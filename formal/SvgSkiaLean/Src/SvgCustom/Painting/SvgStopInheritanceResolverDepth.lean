import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Painting/SvgStopInheritanceResolver.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgStopInheritanceResolverDepth

def clamp01 (v : Rat) : Rat := if v < 0 then 0 else if v > 1 then 1 else v

inductive Raw | number (v : Rat) | inherit | text (parsed : Option Rat) | absent

inductive Result | opacity (v : Rat) | inherit | none deriving DecidableEq

/-- `TryGetExplicitStopOpacity`: typed numbers are clamped, `inherit` inherits, parsable text is
    used, anything else is not explicit. -/
def explicitStopOpacity : Raw → Result
  | .number v => .opacity (clamp01 v)
  | .inherit => .inherit
  | .text (some v) => .opacity v
  | .text none => .none
  | .absent => .none

theorem explicit_stop_opacity_number (v : Rat) : ∃ o, explicitStopOpacity (.number v) = .opacity o ∧ 0 ≤ o ∧ o ≤ 1 := by
  refine ⟨clamp01 v, rfl, ?_⟩
  unfold clamp01; split
  · constructor <;> grind
  · split <;> constructor <;> grind

theorem explicit_stop_opacity_inherit : explicitStopOpacity .inherit = .inherit ∧ explicitStopOpacity .absent = .none :=
  ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgStopInheritanceResolver"
  let f := "src/Svg.Custom/Painting/SvgStopInheritanceResolver.cs"
  [ ⟨``explicit_stop_opacity_number, .impl, s, f, "L139-L185", [], "Typed stop-opacity values are clamped to [0,1]."⟩,
    ⟨``explicit_stop_opacity_inherit, .impl, s, f, "L139-L185", [], "stop-opacity: inherit inherits; a missing value is not explicit."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgStopInheritanceResolverDepth
