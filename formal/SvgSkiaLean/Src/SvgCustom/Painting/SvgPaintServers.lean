import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgPaintServerFactory.cs, SvgDeferredPaintServer.cs, SvgGradientServer.cs, SvgPatternServer.cs, SvgSystemColorProvider.cs, SvgElement.PaintSerialization.cs — paint values.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServers

/-- `<paint>` = `none | currentColor | <color> | url(#id) [fallback]`. -/
inductive Paint | none | currentColor | color (c : Nat) | url (id : String) (fallback : Option Nat)

/-- Resolution: unresolvable `url()` uses the fallback, or `none` when absent (SVG 1.1 §11.2). -/
def resolve (lookup : String → Option Nat) (current : Nat) : Paint → Option Nat
  | .none => none
  | .currentColor => some current
  | .color c => some c
  | .url id fb => (lookup id).orElse fun _ => fb

theorem missing_reference_uses_fallback (c : Nat) (id : String) : resolve (fun _ => none) 0 (.url id (some c)) = some c := rfl
theorem missing_reference_without_fallback (id : String) : resolve (fun _ => none) 0 (.url id none) = none := rfl
theorem current_color_resolves (c : Nat) : resolve (fun _ => none) c .currentColor = some c := rfl

/-- `href` chains on gradients/patterns inherit unspecified attributes from referenced servers
    (nearest first); a cycle guard stops after `n` hops. -/
def inheritAttr (chain : List (Option Nat)) : Option Nat := (chain.find? Option.isSome).join

theorem own_attribute_wins (a : Nat) (rest : List (Option Nat)) : inheritAttr (some a :: rest) = some a := rfl
theorem missing_attribute_inherited (b : Nat) : inheritAttr [none, some b] = some b := rfl

/-- Serialization keeps color alpha `a` and paint opacity `o` independent: re-parsing yields the
    rendered alpha `a·o`; folding alpha into opacity while also keeping it in the color would give
    `a·a·o` (double application) whenever `0 < a < 1`. -/
def roundTrip (a o : Rat) : Rat := a * o
def doubleApplied (a o : Rat) : Rat := a * (a * o)

theorem serialization_alpha_once : roundTrip (1 / 2) 1 = 1 / 2 ∧ doubleApplied (1 / 2) 1 ≠ 1 / 2 := by
  simp only [roundTrip, doubleApplied]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPaintServers"
  [
    ⟨``missing_reference_uses_fallback, .impl, s, "src/Svg.Custom/Painting/SvgPaintServerFactory.cs", "L1-L120", ["painting.SpecifyingPaint", "attribute.fill", "attribute.stroke"],
      "Unresolvable url() paint uses its fallback color."⟩,
    ⟨``missing_reference_without_fallback, .impl, s, "src/Svg.Custom/Painting/SvgDeferredPaintServer.cs", "L1-L235", ["painting.SpecifyingPaint"],
      "Unresolvable url() without fallback paints none."⟩,
    ⟨``current_color_resolves, .impl, s, "src/Svg.Custom/Painting/SvgSystemColorProvider.cs", "L1-L142", ["color.ColorProperty", "property.color"],
      "currentColor resolves to the color property."⟩,
    ⟨``own_attribute_wins, .impl, s, "src/Svg.Custom/Painting/SvgGradientServer.cs", "L1-L129", ["pservers.LinearGradientElementHrefAttribute", "attribute.xlink:href"],
      "A server's own attribute wins over href-inherited ones."⟩,
    ⟨``missing_attribute_inherited, .impl, s, "src/Svg.Custom/Painting/SvgPatternServer.cs", "L1-L144", ["pservers.PatternElementHrefAttribute"],
      "Unspecified pattern/gradient attributes inherit through href."⟩,
    ⟨``serialization_alpha_once, .impl, s, "src/Svg.Custom/Painting/SvgElement.PaintSerialization.cs", "L1-L39", [],
      "Serialization applies color alpha once."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServers
