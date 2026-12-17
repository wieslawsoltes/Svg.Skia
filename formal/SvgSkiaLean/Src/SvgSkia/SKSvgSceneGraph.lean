import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/Svg.Skia/SKSvg.SceneGraph.cs, SKSvg.NativeComposition.cs — retained scene access and native composition layers.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgSceneGraph

open SvgSkiaLean.Core.Models.Geometry

/-- `TryEnsureRetainedSceneGraph`: build once, then reuse (lazy memoisation). -/
def ensure {σ : Type} (build : Unit → σ) : Option σ → σ × Option σ
  | some s => (s, some s)
  | none => let s := build (); (s, some s)

theorem ensure_idempotent {σ : Type} (build : Unit → σ) (c : Option σ) :
    ensure build (ensure build c).2 = ensure build c := by
  cases c <;> rfl

/-- `OffsetRect(rect, dx, dy)` preserves width/height (native layer translation). -/
def offsetRect (r : Rect) (dx dy : Rat) : Rect := ⟨r.l + dx, r.t + dy, r.r + dx, r.b + dy⟩

theorem offset_rect_preserves_size (r : Rect) (dx dy : Rat) :
    (offsetRect r dx dy).width = r.width ∧ (offsetRect r dx dy).height = r.height := by
  simp only [offsetRect, Rect.width, Rect.height]; constructor <;> grind

theorem offset_rect_compose (r : Rect) (a b c d : Rat) :
    offsetRect (offsetRect r a b) c d = offsetRect r (a + c) (b + d) := by
  simp only [offsetRect, Rect.mk.injEq]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Native composition opacity is clamped to `[0,1]` before handing to the compositor. -/
def clampOpacity (o : Rat) : Rat := if o < 0 then 0 else if 1 < o then 1 else o

theorem clamp_opacity_unit (o : Rat) : 0 ≤ clampOpacity o ∧ clampOpacity o ≤ 1 := by
  unfold clampOpacity; split <;> (try split) <;> constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgSceneGraph"
  [
    ⟨``ensure_idempotent, .impl, s, "src/Svg.Skia/SKSvg.SceneGraph.cs", "L25-L72", ["struct.Chapter"],
      "Retained scene graph is built once and reused."⟩,
    ⟨``offset_rect_preserves_size, .impl, s, "src/Svg.Skia/SKSvg.NativeComposition.cs", "L438-L446", [],
      "Native layer offsets preserve layer size."⟩,
    ⟨``offset_rect_compose, .impl, s, "src/Svg.Skia/SKSvg.NativeComposition.cs", "L438-L446", [],
      "Native layer offsets compose additively."⟩,
    ⟨``clamp_opacity_unit, .impl, s, "src/Svg.Skia/SKSvg.NativeComposition.cs", "L526-L541", ["masking.ObjectAndGroupOpacityProperties"],
      "Native composition opacity lies in [0,1]."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgSceneGraph
