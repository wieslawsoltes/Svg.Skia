import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Painting/SvgPaintOrder.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintOrderDepth

inductive Ty | string | other deriving DecidableEq

/-- `CanConvertFrom` / `CanConvertTo`: strings always, otherwise the base converter decides. -/
def canConvert (t : Ty) (base : Bool) : Bool := t == .string || base

theorem can_convert_from_spec (t : Ty) (base : Bool) : canConvert t base = false ↔ t = .other ∧ base = false := by
  cases t <;> cases base <;> decide

theorem can_convert_to_spec (base : Bool) : canConvert .string base = true := by
  simp [canConvert]

/-- `ConvertFrom`: strings are parsed, other values go to the base converter. -/
def convertFrom {P : Type} (v : Option String) (parse : String → P) (base : Option P) : Option P :=
  match v with
  | some s => some (parse s)
  | none => base

theorem convert_from_spec {P : Type} (s : String) (parse : String → P) (base : Option P) :
    convertFrom (some s) parse base = some (parse s) ∧ convertFrom none parse base = base := ⟨rfl, rfl⟩

inductive PaintOrder | normal | fsm | fms | sfm | smf | mfs | msf deriving DecidableEq

def text : PaintOrder → String
  | .normal => "normal" | .fsm => "fill stroke markers" | .fms => "fill markers stroke"
  | .sfm => "stroke fill markers" | .smf => "stroke markers fill" | .mfs => "markers fill stroke"
  | .msf => "markers stroke fill"

/-- `ConvertTo`: every paint order serialises to a distinct string. -/
theorem convert_to_injective (a b : PaintOrder) (h : text a = text b) : a = b := by
  cases a <;> cases b <;> first | rfl | (simp [text] at h)

/-- `PaintOrder` getter: the computed value, or `normal`. -/
theorem paint_order_default (computed : Option PaintOrder) :
    computed.getD .normal = (match computed with | some p => p | none => .normal) := by
  cases computed <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPaintOrder"
  let f := "src/Svg.Custom/Painting/SvgPaintOrder.cs"
  [ ⟨``can_convert_from_spec, .impl, s, f, "L22-L25", [], "Paint order converts from strings, else defers to the base converter."⟩,
    ⟨``can_convert_to_spec, .impl, s, f, "L27-L30", [], "Paint order always converts to strings."⟩,
    ⟨``convert_from_spec, .impl, s, f, "L32-L40", [], "String values are parsed as paint orders."⟩,
    ⟨``convert_to_injective, .impl, s, f, "L42-L60", [], "Each paint order serialises distinctly."⟩,
    ⟨``paint_order_default, .impl, s, f, "L136-L141", [], "Paint order defaults to normal."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintOrderDepth
