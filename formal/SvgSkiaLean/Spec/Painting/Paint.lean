import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # SVG 1.1 §11.2 Specifying paint, §11.3–11.4 fill/stroke opacity, §11.8 inheritance

  `<paint> ::= none | currentColor | <color> [<icccolor>] | <funciri> [fallback] | inherit`.
  An invalid IRI uses the fallback if present, otherwise the document is in error.
  Opacity values are clamped to `[0, 1]`. Painting properties inherit down to leaves, and
  painting always happens per graphics element.
-/

namespace SvgSkiaLean.Spec.Painting.Paint
open SvgSkiaLean.Core.Models.Rat

/-- An sRGB byte color. -/
structure RGB where
  r : Nat
  g : Nat
  b : Nat
  deriving Repr, DecidableEq

/-- Fallback paints allowed after a `<funciri>`. -/
inductive Simple | none | currentColor | color (c : RGB) (icc : Bool)
  deriving Repr, DecidableEq

inductive PaintSpec
  | simple (s : Simple)
  | iri (ref : String) (fallback : Option Simple)
  | inherit
  deriving Repr, DecidableEq

/-- What actually gets painted. -/
inductive Resolved | none | color (c : RGB) | server (ref : String) | error
  deriving Repr, DecidableEq

def resolveSimple (currentColor : RGB) : Simple → Resolved
  | .none => .none
  | .currentColor => .color currentColor
  | .color c _ => .color c

/-- Resolve a paint given the computed `color`, the parent's resolved paint and a predicate
    telling whether an IRI designates a valid paint server. -/
def resolvePaint (valid : String → Bool) (currentColor : RGB) (parent : Resolved) :
    PaintSpec → Resolved
  | .simple s => resolveSimple currentColor s
  | .inherit => parent
  | .iri r fb =>
    if valid r then .server r
    else match fb with
      | some s => resolveSimple currentColor s
      | none => .error

/-- IRI resolution: a valid reference wins; an invalid one uses the fallback, else error. -/
theorem iri_fallback_rules (valid : String → Bool) (cc : RGB) (par : Resolved) (r : String)
    (s : Simple) :
    (valid r = true → resolvePaint valid cc par (.iri r (some s)) = .server r) ∧
    (valid r = false → resolvePaint valid cc par (.iri r (some s)) = resolveSimple cc s) ∧
    (valid r = false → resolvePaint valid cc par (.iri r none) = .error) := by
  refine ⟨fun h => by simp [resolvePaint, h], fun h => by simp [resolvePaint, h],
    fun h => by simp [resolvePaint, h]⟩

/-- `currentColor` paints with the current `color` value; `inherit` takes the parent's. -/
theorem current_color_and_inherit (valid : String → Bool) (cc : RGB) (par : Resolved) :
    resolvePaint valid cc par (.simple .currentColor) = .color cc ∧
    resolvePaint valid cc par .inherit = par ∧
    resolvePaint valid cc par (.simple .none) = .none := by
  simp [resolvePaint, resolveSimple]

/-- `SVGPaint.paintType` codes. -/
def paintTypeCode : PaintSpec → Nat
  | .simple .none => 101
  | .simple .currentColor => 102
  | .simple (.color _ false) => 1
  | .simple (.color _ true) => 2
  | .iri _ (some .none) => 103
  | .iri _ (some .currentColor) => 104
  | .iri _ (some (.color _ false)) => 105
  | .iri _ (some (.color _ true)) => 106
  | .iri _ none => 107
  | .inherit => 0

theorem paint_type_codes (c : RGB) :
    [PaintSpec.simple (.color c false), .simple (.color c true), .simple .none,
      .simple .currentColor, .iri "" (some .none), .iri "" (some .currentColor),
      .iri "" (some (.color c false)), .iri "" (some (.color c true)), .iri "" none].map
      paintTypeCode = [1, 2, 101, 102, 103, 104, 105, 106, 107] := rfl

/-- `<opacity-value>`: clamped into `[0, 1]` (fill-opacity, stroke-opacity, stop-opacity,
    flood-opacity, opacity). -/
def opacityValue (v : Rat) : Rat := clamp 0 1 v

theorem opacity_value_spec (v : Rat) :
    0 ≤ opacityValue v ∧ opacityValue v ≤ 1 ∧ (0 ≤ v → v ≤ 1 → opacityValue v = v) :=
  ⟨clamp_ge _ _ _, clamp_le (by grind) _, fun h1 h2 => clamp_of_mem h1 h2⟩

/-- §11.8: painting properties flow down the tree; the effective fill of a leaf is the first
    specified value on the path from the leaf to the root, else the initial value. -/
def effectiveProp {α : Type} (initial : α) : List (Option α) → α
  | [] => initial
  | some v :: _ => v
  | none :: rest => effectiveProp initial rest

/-- A `fill` set on a `g` reaches every leaf rect that does not override it (the gradient in
    Example Inheritance is applied per rectangle). -/
theorem fill_inherited_to_leaves {α : Type} (init v : α) (leaf : List (Option α)) (rest : List (Option α))
    (h : ∀ x ∈ leaf, x = none) :
    effectiveProp init (leaf ++ some v :: rest) = v := by
  induction leaf with
  | nil => rfl
  | cons x xs ih =>
    have hx := h x (List.mem_cons_self ..)
    subst hx
    exact ih (fun y hy => h y (List.mem_cons_of_mem _ hy))

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let a := "spec:painting.html#SpecifyingPaint"
  [ ⟨``iri_fallback_rules, .spec, s, a, "-",
      ["painting.SpecifyingPaint#1", "painting.SpecifyingPaint", "types.BasicDataTypes", "property.fill", "property.stroke"],
      "Invalid paint IRI uses the fallback; without fallback the document is in error."⟩,
    ⟨``current_color_and_inherit, .spec, s, a, "-",
      ["painting.SpecifyingPaint", "property.color", "painting.FillProperties",
       "painting.StrokeProperties"],
      "currentColor paints with the color property; inherit takes the parent value."⟩,
    ⟨``paint_type_codes, .spec, s, "spec:painting.html#InterfaceSVGPaint", "-",
      ["painting.InterfaceSVGPaint", "painting.DOMInterfaces"],
      "SVG_PAINTTYPE_* codes for every paint form."⟩,
    ⟨``opacity_value_spec, .spec, s, "spec:painting.html#FillProperties", "-",
      ["implnote.RangeClamping#2", "painting.FillProperties", "property.fill-opacity", "property.stroke-opacity"],
      "Opacity values are clamped to [0,1] and identity within range."⟩,
    ⟨``fill_inherited_to_leaves, .spec, s, "spec:painting.html#InheritanceOfPaintingProperties",
      "-", ["painting.InheritanceOfPaintingProperties", "painting.Introduction", "painting.Chapter"],
      "Painting properties inherit to each leaf; painting happens per graphics element."⟩ ]

end SvgSkiaLean.Spec.Painting.Paint
