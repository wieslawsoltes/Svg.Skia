import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Custom/Painting/SvgStopInheritanceResolver.cs, SvgGradientStop.cs — `stop-color` inheritance and offsets.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgStopInheritanceResolver

open SvgSkiaLean.Core.Models.Rat

/-- A chain of ancestors (nearest first); `none` = not specified, `some none` = `inherit`. -/
def resolve (default : Nat) : List (Option (Option Nat)) → Nat
  | [] => default
  | none :: _ => default                     -- not inherited: initial value
  | some (some c) :: _ => c
  | some none :: rest => resolve default rest -- explicit inherit: look at parent

/-- `stop-color` is not inherited by default (SVG 1.1 property index): unspecified ⇒ initial. -/
theorem unspecified_uses_initial (d c : Nat) : resolve d [none, some (some c)] = d := rfl

theorem explicit_inherit_uses_parent (d c : Nat) : resolve d [some none, some (some c)] = c := rfl

/-- `SvgGradientStop.Offset` clamps to `[0, 1]` (or `[0, 100]%`). -/
theorem offset_clamped (v : Rat) : 0 ≤ clamp 0 1 v ∧ clamp 0 1 v ≤ 1 := ⟨clamp_ge _ _ _, clamp_le (by grind) _⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgStopInheritanceResolver"
  [
    ⟨``unspecified_uses_initial, .impl, s, "src/Svg.Custom/Painting/SvgStopInheritanceResolver.cs", "L24-L36", ["pservers.StopColorProperty", "property.stop-color"],
      "stop-color is not inherited unless specified as inherit."⟩,
    ⟨``explicit_inherit_uses_parent, .impl, s, "src/Svg.Custom/Painting/SvgStopInheritanceResolver.cs", "L38-L60", ["property.stop-opacity", "styling.Inheritance"],
      "stop-color: inherit takes the parent's value."⟩,
    ⟨``offset_clamped, .impl, s, "src/Svg.Custom/Painting/SvgGradientStop.cs", "L26-L40", ["pservers.StopElementOffsetAttribute", "attribute.offset"],
      "Gradient stop offsets are clamped to [0,1]."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgStopInheritanceResolver
