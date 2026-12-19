import SvgSkiaLean.Core.LawEntry

/-!
  # Svg.Custom property getters — initial values and inheritance flags.

  Each property getter is `GetAttribute(name, inherited, initial)` (or a computed-style lookup
  falling back to the initial value). The model is a lookup with a fallback; the laws fix the
  initial values and inheritance flags against SVG 1.1 / CSS, and `SvgContextPaintServer`'s
  equality and serialisation.
-/

namespace SvgSkiaLean.Src.SvgCustom.SvgPropertyInitialValues

/-- `GetAttribute(name, inherited, initial)`: own value, else (if inherited) the parent's
    computed value, else the initial value. -/
def getAttribute {α : Type} (own parent : Option α) (inherited : Bool) (initial : α) : α :=
  match own with
  | some v => v
  | none => if inherited then parent.getD initial else initial

inductive PointerEvents | visiblePainted | visibleFill | visibleStroke | visible | painted | fill | stroke | all | none
  deriving DecidableEq, Repr

inductive VectorEffect | none | nonScalingStroke | nonScalingSize | nonRotation | fixedPosition
  deriving DecidableEq, Repr

inductive TransformBox | contentBox | borderBox | fillBox | strokeBox | viewBox
  deriving DecidableEq, Repr

def pointerEvents (own parent : Option PointerEvents) : PointerEvents :=
  getAttribute own parent true .visiblePainted
def vectorEffect (own parent : Option VectorEffect) : VectorEffect :=
  getAttribute own parent false .none
def transformBox (own parent : Option TransformBox) : TransformBox :=
  getAttribute own parent false .viewBox

theorem pointer_events_initial : pointerEvents none none = .visiblePainted := rfl

theorem pointer_events_inherited (p : PointerEvents) : pointerEvents none (some p) = p := rfl

theorem own_value_wins {α : Type} (v : α) (parent : Option α) (i : Bool) (init : α) :
    getAttribute (some v) parent i init = v := rfl

theorem vector_effect_not_inherited (p : VectorEffect) : vectorEffect none (some p) = .none := rfl

theorem transform_box_initial_view_box (p : Option TransformBox) : transformBox none p = .viewBox := rfl

inductive Isolation | auto | isolate
  deriving DecidableEq, Repr

inductive BlendMode | normal | multiply | screen | overlay | other
  deriving DecidableEq, Repr

/-- Computed-style getters with fallback (`TryGetIsolation` / `TryGetMixBlendMode`). -/
def isolation (computed : Option Isolation) : Isolation := computed.getD .auto
def mixBlendMode (computed : Option BlendMode) : BlendMode := computed.getD .normal

theorem compositing_initial_values : isolation none = .auto ∧ mixBlendMode none = .normal := ⟨rfl, rfl⟩

inductive ContextPaintKind | fill | stroke
  deriving DecidableEq, Repr

/-- `SvgContextPaintServer.ToString`. -/
def contextPaintString : ContextPaintKind → String
  | .stroke => "context-stroke"
  | .fill => "context-fill"

theorem context_paint_strings_distinct : contextPaintString .fill ≠ contextPaintString .stroke := by
  simp [contextPaintString]

/-- `Equals` compares `Kind` only, so equality agrees with the serialised form. -/
theorem context_paint_equality_by_kind (a b : ContextPaintKind) :
    a = b ↔ contextPaintString a = contextPaintString b := by
  cases a <;> cases b <;> simp [contextPaintString]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPropertyInitialValues"
  [
    ⟨``pointer_events_initial, .impl, s, "src/Svg.Custom/Interaction/SvgPointerEvents.cs", "L23-L30",
      ["property.pointer-events"], "pointer-events initial value is visiblePainted."⟩,
    ⟨``pointer_events_inherited, .impl, s, "src/Svg.Custom/Interaction/SvgPointerEvents.cs", "L23-L30",
      ["property.pointer-events"], "pointer-events is inherited."⟩,
    ⟨``own_value_wins, .impl, s, "src/Svg.Custom/Interaction/SvgPointerEvents.cs", "L23-L30",
      ["styling.Inheritance"], "A specified value beats inheritance and the initial value."⟩,
    ⟨``vector_effect_not_inherited, .impl, s, "src/Svg.Custom/Painting/SvgVectorEffect.cs", "L19-L26",
      [], "vector-effect is not inherited and defaults to none."⟩,
    ⟨``transform_box_initial_view_box, .impl, s, "src/Svg.Custom/Transforms/SvgTransform2Properties.cs",
      "L22-L36", [], "transform-box defaults to view-box and is not inherited."⟩,
    ⟨``compositing_initial_values, .impl, s, "src/Svg.Custom/Painting/SvgCompositingProperties.cs",
      "L47-L72", [], "isolation defaults to auto and mix-blend-mode to normal."⟩,
    ⟨``context_paint_strings_distinct, .impl, s, "src/Svg.Custom/Painting/SvgContextPaintServer.cs",
      "L44-L47", ["painting.SpecifyingPaint"], "context-fill and context-stroke serialise differently."⟩,
    ⟨``context_paint_equality_by_kind, .impl, s, "src/Svg.Custom/Painting/SvgContextPaintServer.cs",
      "L34-L47", ["painting.SpecifyingPaint"], "Context paint equality agrees with its serialised form."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SvgPropertyInitialValues
