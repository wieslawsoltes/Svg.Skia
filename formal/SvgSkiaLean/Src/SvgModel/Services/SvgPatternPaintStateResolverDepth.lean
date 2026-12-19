import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/SvgPatternPaintStateResolver.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgPatternPaintStateResolverDepth

inductive Overflow | visible | hidden | scroll | auto deriving DecidableEq

/-- `TryParseOverflow`: a parsed value is used; a parse failure reports `false` with `hidden`
    (the pattern default clips). -/
def parseOverflow (parsed : Option Overflow) : Bool × Overflow :=
  match parsed with
  | some o => (true, o)
  | none => (false, .hidden)

theorem parse_overflow_spec (parsed : Option Overflow) :
    ((parseOverflow parsed).1 = false → (parseOverflow parsed).2 = .hidden) ∧
    (∀ o, parsed = some o → parseOverflow parsed = (true, o)) := by
  cases parsed <;> simp [parseOverflow]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgPatternPaintStateResolver"
  let f := "src/Svg.Model/Services/SvgPatternPaintStateResolver.cs"
  [ ⟨``parse_overflow_spec, .impl, s, f, "L239-L255", [], "Unparsable overflow falls back to hidden."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgPatternPaintStateResolverDepth
