import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneRuntime.cs — initial viewport resolution.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRuntime

/-- `GetInitialViewport` fallback chain: own size → own viewBox → owner size → owner viewBox → 1×1. -/
def firstSome {α : Type} : List (Option α) → α → α
  | [], d => d
  | some x :: _, _ => x
  | none :: xs, d => firstSome xs d

theorem first_some_head {α : Type} (x : α) (xs : List (Option α)) (d : α) : firstSome (some x :: xs) d = x := rfl

theorem first_some_skip {α : Type} (xs : List (Option α)) (d : α) : firstSome (none :: xs) d = firstSome xs d := rfl

/-- With no size and no viewBox anywhere the viewport is `1×1` (CSS replaced-element default is
    300×150; `NeedsViewportNormalization` later rescales tiny viewports). -/
theorem final_fallback_unit (d : Nat × Nat) (h : d = (1, 1)) : firstSome ([none, none, none, none] : List (Option (Nat × Nat))) d = (1, 1) := by
  subst h; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRuntime"
  [
    ⟨``first_some_head, .impl, s, "src/Svg.SceneGraph/SvgSceneRuntime.cs", "L102-L141", ["coords.InitialCoordinateSystem", "struct.SVGElementWidthAttribute"],
      "Explicit document size wins for the initial viewport."⟩,
    ⟨``first_some_skip, .impl, s, "src/Svg.SceneGraph/SvgSceneRuntime.cs", "L102-L141", ["coords.InitialCoordinateSystem"],
      "Missing sources fall through the viewport fallback chain."⟩,
    ⟨``final_fallback_unit, .impl, s, "src/Svg.SceneGraph/SvgSceneRuntime.cs", "L139-L141", ["coords.IntrinsicSizing"],
      "COMPAT: final viewport fallback is 1x1 (CSS default 300x150)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRuntime
