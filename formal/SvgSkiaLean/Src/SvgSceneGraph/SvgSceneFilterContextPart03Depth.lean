import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs — quantified laws

  CSS angle parsing with a default for empty values.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart03Depth

inductive Kind | number | angle
  deriving DecidableEq

/-- `TryParseCssAngleOrDefault` over the trimmed value: `mathResult` is the math evaluation result,
    `startsMath` whether the text starts with a math function, `token` the plain token parse,
    `conv` the unit conversion (numbers are degrees) and `finite` the finiteness check. -/
def parseAngleOrDefault {R : Type} (blank : Bool) (mathResult : Option (Kind × R)) (startsMath : Bool)
    (token : Option (Kind × R)) (conv : Kind × R → R) (finite : R → Bool) (dflt : R) : Option R :=
  if blank then some dflt else
  match mathResult with
  | some c => if finite (conv c) then some (conv c) else none
  | none =>
    if startsMath then none else
    match token with
    | some t => some (conv t)
    | none => none

/-- Empty values take the default; an evaluated math expression is accepted only if finite; a
    math function that fails to evaluate is rejected without falling back to token parsing. -/
theorem parse_angle_or_default_cases {R : Type} (blank : Bool) (mathResult : Option (Kind × R))
    (startsMath : Bool) (token : Option (Kind × R)) (conv : Kind × R → R) (finite : R → Bool) (d : R) :
    (blank = true → parseAngleOrDefault blank mathResult startsMath token conv finite d = some d) ∧
    (blank = false → mathResult = none → startsMath = true →
      parseAngleOrDefault blank mathResult startsMath token conv finite d = none) ∧
    (∀ c, blank = false → mathResult = some c →
      (parseAngleOrDefault blank mathResult startsMath token conv finite d = some (conv c) ↔ finite (conv c) = true)) := by
  refine ⟨?_, ?_, ?_⟩
  · rintro rfl; rfl
  · rintro rfl rfl rfl; rfl
  · rintro c rfl rfl
    by_cases h : finite (conv c) = true <;> simp [parseAngleOrDefault, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext.Part03"
  let f := "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs"
  [ ⟨``parse_angle_or_default_cases, .impl, s, f, "L332-L365", [], "Empty angles take the default; math results must be finite; failed math is not re-parsed."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart03Depth
