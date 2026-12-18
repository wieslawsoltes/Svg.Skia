import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.12 Text decoration drawing order

  Drawing order: underline, overline, then the text fill, the text stroke, and finally
  line-through — so text covers underline/overline and line-through covers the text.
  `svgSkiaDefaultOrder` records Svg.Skia's order for `paint-order: normal`
  (`SvgSceneTextCompiler.GetTextPaintPhase`: Fill, Stroke, Decorations, all decoration lines in
  the last phase): line-through is last as required, but underline/overline are drawn above the
  text, which the specification asks to avoid.
-/

namespace SvgSkiaLean.Spec.Text.TextDecorationProperties

inductive Layer | underline | overline | fill | stroke | lineThrough
  deriving DecidableEq, Repr

def specOrder : List Layer := [.underline, .overline, .fill, .stroke, .lineThrough]

def svgSkiaDefaultOrder : List Layer := [.fill, .stroke, .underline, .overline, .lineThrough]

/-- `a` is drawn before (below) `b` in `order`. -/
def drawnBefore (order : List Layer) (a b : Layer) : Bool := order.idxOf a < order.idxOf b

theorem decoration_order_spec :
    drawnBefore specOrder .underline .fill ∧ drawnBefore specOrder .overline .fill ∧
    drawnBefore specOrder .underline .stroke ∧ drawnBefore specOrder .overline .stroke ∧
    drawnBefore specOrder .fill .lineThrough ∧ drawnBefore specOrder .stroke .lineThrough := by
  decide

/-- Line-through is drawn after the fill and stroke, both in the specification order and in
    Svg.Skia's default paint order. -/
theorem line_through_drawn_last :
    specOrder.getLast? = some .lineThrough ∧ svgSkiaDefaultOrder.getLast? = some .lineThrough ∧
    drawnBefore svgSkiaDefaultOrder .fill .lineThrough ∧
    drawnBefore svgSkiaDefaultOrder .stroke .lineThrough := by decide

inductive Decoration | underline | overline | lineThrough | blink
  deriving DecidableEq, Repr

/-- Decorations actually drawn: `blink` may be dropped by viewers that do not support it. -/
def drawnDecorations (supportsBlink : Bool) (ds : List Decoration) : List Decoration :=
  ds.filter fun d => d != .blink || supportsBlink

theorem blink_optional (ds : List Decoration) :
    (∀ d ∈ ds, d ≠ .blink → d ∈ drawnDecorations false ds) ∧
    Decoration.blink ∉ drawnDecorations false ds ∧ drawnDecorations true ds = ds := by
  refine ⟨fun d hd hb => by simp [drawnDecorations, hd, hb], by simp [drawnDecorations], ?_⟩
  simp [drawnDecorations]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#TextDecorationProperties"
  [ ⟨``decoration_order_spec, .spec, s, a, "-",
      ["text.TextDecorationProperties#2", "text.TextDecorationProperties#3",
       "text.TextDecorationProperties#4"],
      "Underline/overline below the text fill and stroke; line-through above them."⟩,
    ⟨``line_through_drawn_last, .spec, s, a, "-", ["text.TextDecorationProperties#4"],
      "Line-through is drawn last (also in Svg.Skia's default text paint order)."⟩,
    ⟨``blink_optional, .spec, "Spec/Text", "spec:text.html#TextDecorationProperties", "-",
      ["text.TextDecorationProperties#1"],
      "Viewers may omit blink; all other decorations are still drawn."⟩ ]

end SvgSkiaLean.Spec.Text.TextDecorationProperties
