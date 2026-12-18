import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PaintingService.cs — the SVG 1.1 `kerning` property

  SVG 1.1 §10.11: `kerning` says whether the user agent adjusts inter-glyph spacing with the
  font's kerning tables: `auto` enables auto-kerning, a `<length>` disables it.
  `ResolveSvgKerningDisablesAutoKerning` walks the ancestors (inheritance; `inherit` defers) to
  the first declaration; a valid length disables auto-kerning (`FontKerning = "none"`, i.e. the
  HarfBuzz `kern` feature off) unless CSS `font-kerning` was given explicitly.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingServiceSvgKerning

inductive Decl | auto | length | inherit | invalid
  deriving DecidableEq, Repr

/-- `ResolveSvgKerningDisablesAutoKerning` over the declarations from the element up. -/
def disables : List (Option Decl) → Bool
  | [] => false
  | none :: rest => disables rest
  | some .inherit :: rest => disables rest
  | some .length :: _ => true
  | some .auto :: _ => false
  | some .invalid :: _ => false

/-- The `kern` feature handed to the shaper (`none` = font default, i.e. on). -/
def kernFeature (fontKerning : Option String) (chain : List (Option Decl)) : Option String :=
  match fontKerning with
  | some fk => some fk
  | none => if disables chain then some "none" else none

/-- `kerning="<length>"` turns auto-kerning off. -/
theorem length_disables_auto_kerning (rest : List (Option Decl)) :
    kernFeature none (some .length :: rest) = some "none" := rfl

/-- `kerning="auto"` (or no declaration at all) keeps the font's auto-kerning. -/
theorem auto_keeps_auto_kerning (rest : List (Option Decl)) :
    kernFeature none (some .auto :: rest) = none ∧ kernFeature none [] = none := ⟨rfl, rfl⟩

/-- The property is inherited: undeclared or `inherit` levels defer to the ancestors. -/
theorem kerning_inherited (pre rest : List (Option Decl)) (d : Decl)
    (h : ∀ x ∈ pre, x = none ∨ x = some .inherit) :
    disables (pre ++ some d :: rest) = disables (some d :: rest) := by
  induction pre with
  | nil => rfl
  | cons x xs ih =>
    have hx := h x (by simp)
    have ih' := ih (fun y hy => h y (by simp [hy]))
    rcases hx with rfl | rfl <;> simpa [disables] using ih'

/-- An explicit CSS `font-kerning` always wins over the SVG 1.1 property. -/
theorem font_kerning_precedence (fk : String) (chain : List (Option Decl)) :
    kernFeature (some fk) chain = some fk := rfl

/-- Invalid values are ignored (auto-kerning stays on). -/
theorem invalid_value_ignored (rest : List (Option Decl)) :
    kernFeature none (some .invalid :: rest) = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  [ ⟨``length_disables_auto_kerning, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L81-L87", ["text.SpacingProperties#1", "property.kerning"],
      "kerning=<length> disables auto-kerning (kern feature off)."⟩,
    ⟨``auto_keeps_auto_kerning, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L81-L87", ["text.SpacingProperties#1"],
      "kerning=auto (or absent) keeps the font's auto-kerning."⟩,
    ⟨``kerning_inherited, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L171-L196", ["text.SpacingProperties", "property.kerning"],
      "The kerning property is inherited; inherit defers to the parent."⟩,
    ⟨``font_kerning_precedence, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L71-L87", ["text.SpacingProperties"],
      "An explicit CSS font-kerning takes precedence over the SVG kerning property."⟩,
    ⟨``invalid_value_ignored, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L171-L206", ["text.SpacingProperties#1"],
      "Invalid kerning values are ignored."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingServiceSvgKerning
