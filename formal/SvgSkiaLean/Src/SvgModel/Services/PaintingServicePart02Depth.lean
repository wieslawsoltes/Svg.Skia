import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/PaintingService.Part02.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingServicePart02Depth

/-- `IsVerticalWritingModeValue` on the trimmed, case-folded value. -/
def verticalValue (folded : String) : Bool :=
  folded == "tb" || folded == "tb-rl" || folded == "vertical-rl" || folded == "vertical-lr"

theorem vertical_value_iff (folded : String) :
    verticalValue folded = true ↔
      folded = "tb" ∨ folded = "tb-rl" ∨ folded = "vertical-rl" ∨ folded = "vertical-lr" := by
  simp [verticalValue, or_assoc]

inductive FontStyle | normal | oblique | italic | other deriving DecidableEq
inductive Slant | upright | oblique | italic deriving DecidableEq

/-- `ToFontStyleSlant`. -/
def slantOf : FontStyle → Slant
  | .oblique => .oblique
  | .italic => .italic
  | _ => .upright

theorem slant_of_spec (s : FontStyle) :
    slantOf s = .upright ↔ s ≠ .oblique ∧ s ≠ .italic := by
  cases s <;> simp [slantOf]

/-- `ResolveInheritedTextLanguage`: the nearest ancestor's language, with `_` normalised to `-`. -/
def inheritedLanguage : List (Option (List Char)) → Option (List Char)
  | [] => none
  | some l :: _ => some (l.map fun c => if c = '_' then '-' else c)
  | none :: rest => inheritedLanguage rest

theorem inherited_language_spec (l : List Char) (rest : List (Option (List Char))) :
    inheritedLanguage (none :: rest) = inheritedLanguage rest ∧
    inheritedLanguage (some l :: rest) = some (l.map fun c => if c = '_' then '-' else c) ∧
    ∀ r, inheritedLanguage (some l :: rest) = some r → '_' ∉ r := by
  refine ⟨rfl, rfl, fun r h => ?_⟩
  simp only [inheritedLanguage, Option.some.injEq] at h
  subst h
  simp only [List.mem_map, not_exists, not_and]
  intro c _ hc; split at hc <;> simp_all

/-- `ResolveInheritedTextPaintProperty`: the nearest real declaration wins; absent, blank,
    `inherit` and `unset` defer to the parent; `initial` or the default value mean "not set". -/
inductive Decl | absent | inheritLike | initialLike | value (v : String)

def inheritedPaint : List Decl → Option String
  | [] => none
  | .absent :: rest | .inheritLike :: rest => inheritedPaint rest
  | .initialLike :: _ => none
  | .value v :: _ => some v

theorem inherited_paint_spec (v : String) (rest : List Decl) :
    inheritedPaint (.absent :: rest) = inheritedPaint rest ∧
    inheritedPaint (.inheritLike :: rest) = inheritedPaint rest ∧
    inheritedPaint (.initialLike :: rest) = none ∧ inheritedPaint (.value v :: rest) = some v :=
  ⟨rfl, rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  let f := "src/Svg.Model/Services/PaintingService.Part02.cs"
  [ ⟨``vertical_value_iff, .impl, s, f, "L12-L19", [], "tb, tb-rl, vertical-rl and vertical-lr are the vertical writing modes."⟩,
    ⟨``slant_of_spec, .impl, s, f, "L31-L39", [], "Only oblique and italic font styles slant."⟩,
    ⟨``inherited_language_spec, .impl, s, f, "L132-L143", [], "The nearest language is inherited with underscores normalised to hyphens."⟩,
    ⟨``inherited_paint_spec, .impl, s, f, "L233-L263", [], "The nearest real text paint declaration wins; initial or default means unset."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingServicePart02Depth
