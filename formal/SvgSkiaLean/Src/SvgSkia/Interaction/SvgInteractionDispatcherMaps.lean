import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs — event value mapping.

  `ToSvgMouseButtonValue` maps buttons to the Svg event-caller codes 1..5 (0 = none);
  `ToJavaScriptEventType` strips the `on` prefix of attribute names (`onclick` → `click`).
-/

namespace SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherMaps

inductive MouseButton | none | left | middle | right | x1 | x2
  deriving DecidableEq, Repr

def buttonValue : MouseButton → Nat
  | .left => 1 | .middle => 2 | .right => 3 | .x1 => 4 | .x2 => 5 | .none => 0

theorem button_value_injective (a b : MouseButton) (h : buttonValue a = buttonValue b) : a = b := by
  cases a <;> cases b <;> simp_all [buttonValue]

theorem button_value_range (b : MouseButton) : buttonValue b ≤ 5 := by cases b <;> decide

theorem only_none_is_zero (b : MouseButton) : buttonValue b = 0 ↔ b = .none := by
  cases b <;> decide

def toJavaScriptEventType : List Char → List Char
  | 'o' :: 'n' :: rest => rest
  | s => s

theorem strips_on_prefix (rest : List Char) : toJavaScriptEventType ('o' :: 'n' :: rest) = rest := rfl

theorem onclick_is_click :
    toJavaScriptEventType ['o', 'n', 'c', 'l', 'i', 'c', 'k'] = ['c', 'l', 'i', 'c', 'k'] := rfl

theorem plain_name_unchanged : toJavaScriptEventType ['c', 'l', 'i', 'c', 'k'] = ['c', 'l', 'i', 'c', 'k'] := rfl

theorem strip_never_lengthens (s : List Char) : (toJavaScriptEventType s).length ≤ s.length := by
  unfold toJavaScriptEventType; split <;> simp; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/Interaction/SvgInteractionDispatcher"
  [
    ⟨``button_value_injective, .impl, s, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs", "L324-L335", ["interact.UIEvents"],
      "Distinct mouse buttons get distinct event-caller codes."⟩,
    ⟨``button_value_range, .impl, s, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs", "L324-L335", ["interact.UIEvents"],
      "Mouse button codes are in 0..5."⟩,
    ⟨``only_none_is_zero, .impl, s, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs", "L324-L335", ["interact.UIEvents"],
      "Only the absent button maps to 0."⟩,
    ⟨``strips_on_prefix, .impl, s, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs", "L337-L342", ["script.EventAttributes"],
      "Event attribute names lose their on prefix."⟩,
    ⟨``onclick_is_click, .impl, s, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs", "L337-L342", ["script.EventAttributes"],
      "onclick dispatches the click event type."⟩,
    ⟨``plain_name_unchanged, .impl, s, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs", "L337-L342", ["script.EventAttributes"],
      "Names without the prefix are unchanged."⟩,
    ⟨``strip_never_lengthens, .impl, s, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs", "L337-L342", [],
      "Prefix stripping never lengthens a name."⟩ ]

end SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherMaps
