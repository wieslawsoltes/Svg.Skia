import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs, SvgSceneDocument.cs — retained paints.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingService

open SvgSkiaLean.Core.Models.Rat

/-- `IsValidHitTestPaintServer`: deferred paint servers are followed at most 8 levels deep. -/
def valid (next : Nat → Option Nat) : Nat → Nat → Bool
  | 0, _ => false
  | fuel + 1, s => match next s with | none => true | some s' => valid next fuel s'

/-- A self-referencing deferred paint server terminates (depth guard) and is invalid. -/
theorem self_reference_terminates (s : Nat) : valid (fun x => some x) 8 s = false := by simp [valid]

theorem direct_server_valid (s : Nat) : valid (fun _ => none) 8 s = true := rfl

/-- `GetCachedOpacityPaint`: opacity ≥ 1 needs no layer; otherwise memoised per value. -/
def opacityLayer (o : Rat) : Option Rat := if 1 ≤ o then none else some (clamp 0 1 o)

theorem full_opacity_no_layer (o : Rat) (h : 1 ≤ o) : opacityLayer o = none := by simp [opacityLayer, h]

theorem partial_opacity_layer_in_unit (o : Rat) (h : o < 1) :
    ∃ a, opacityLayer o = some a ∧ 0 ≤ a ∧ a ≤ 1 := by
  refine ⟨clamp 0 1 o, by simp [opacityLayer]; grind, clamp_ge 0 1 o, clamp_le (by grind) o⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  [
    ⟨``self_reference_terminates, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L177-L197", ["painting.SpecifyingPaint", "linking.IRIReference"],
      "Deferred paint-server chains are depth bounded (cycle safe)."⟩,
    ⟨``direct_server_valid, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L177-L197", ["painting.SpecifyingPaint"],
      "Direct paint servers are valid hit-test paints."⟩,
    ⟨``full_opacity_no_layer, .perf, s, "src/Svg.SceneGraph/SvgSceneDocument.Part02.cs", "L202-L216", ["masking.ObjectAndGroupOpacityProperties"],
      "Opaque elements need no opacity layer."⟩,
    ⟨``partial_opacity_layer_in_unit, .impl, s, "src/Svg.SceneGraph/SvgSceneDocument.Part02.cs", "L202-L216", ["masking.ObjectAndGroupOpacityProperties"],
      "Opacity layers carry an alpha in [0,1]."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingService
