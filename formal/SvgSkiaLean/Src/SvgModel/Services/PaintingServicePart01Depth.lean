import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/PaintingService.Part01.cs — quantified laws (#612)

Keyword inputs are modelled after trimming and case folding (the C# compares ignoring case). -/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingServicePart01Depth

/-- `IsValidFill`: a fill is set and is not `none`. -/
inductive Fill | none | paint deriving DecidableEq

def isValidFill (fill : Option Fill) : Bool := fill == some .paint

theorem is_valid_fill_iff (fill : Option Fill) : isValidFill fill = true ↔ fill = some .paint := by
  simp [isValidFill]

/-- `IsVerticalWritingModeValue` (shared with Part02). -/
def verticalValue (folded : String) : Bool :=
  folded == "tb" || folded == "tb-rl" || folded == "vertical-rl" || folded == "vertical-lr"

/-- `IsVerticalWritingMode`: walk from the text element to the root; a `tspan`'s own
    `writing-mode` is ignored and blank values are skipped; the first other declaration decides. -/
def isVerticalWritingMode : List (Bool × Option String) → Bool
  | [] => false
  | (isTspan, decl) :: rest =>
      if isTspan then isVerticalWritingMode rest
      else match decl with
        | some v => if v.isEmpty then isVerticalWritingMode rest else verticalValue v
        | none => isVerticalWritingMode rest

theorem vertical_writing_mode_walk (decl : Option String) (v : String) (rest : List (Bool × Option String)) :
    isVerticalWritingMode ((true, decl) :: rest) = isVerticalWritingMode rest ∧
    isVerticalWritingMode ((false, none) :: rest) = isVerticalWritingMode rest ∧
    (v ≠ "" → isVerticalWritingMode ((false, some v) :: rest) = verticalValue v) := by
  refine ⟨rfl, rfl, fun h => ?_⟩
  simp [isVerticalWritingMode, String.isEmpty_iff, h]

/-- `TryResolveDeclaredDirection`: `rtl` is right-to-left, `ltr`/`initial` left-to-right, anything
    else is not a declared direction. -/
def declaredDirection (folded : String) : Option Bool :=
  if folded == "rtl" then some true
  else if folded == "ltr" || folded == "initial" then some false
  else none

theorem declared_direction_spec (folded : String) :
    (declaredDirection folded = some true ↔ folded = "rtl") ∧
    (declaredDirection folded = some false ↔ folded = "ltr" ∨ folded = "initial") := by
  unfold declaredDirection
  by_cases h1 : folded = "rtl"
  · subst h1; decide
  · by_cases h2 : folded = "ltr" ∨ folded = "initial"
    · rcases h2 with rfl | rfl <;> decide
    · simp_all

/-- `IsRightToLeftWritingModeValue`: `rl` and `rl-tb`. -/
def rtlWritingMode (folded : String) : Bool := folded == "rl" || folded == "rl-tb"

theorem rtl_writing_mode_iff (folded : String) :
    rtlWritingMode folded = true ↔ folded = "rl" ∨ folded = "rl-tb" := by
  simp [rtlWritingMode]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  let f := "src/Svg.Model/Services/PaintingService.Part01.cs"
  [ ⟨``is_valid_fill_iff, .impl, s, f, "L276-L281", [], "A fill is valid when set and not none."⟩,
    ⟨``vertical_writing_mode_walk, .impl, s, f, "L518-L538", [], "The nearest non-tspan, non-blank writing-mode decides verticality."⟩,
    ⟨``declared_direction_spec, .impl, s, f, "L540-L558", [], "rtl is right-to-left; ltr and initial are left-to-right; others undeclared."⟩,
    ⟨``rtl_writing_mode_iff, .impl, s, f, "L560-L565", [], "Only rl and rl-tb are right-to-left writing modes."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingServicePart01Depth
