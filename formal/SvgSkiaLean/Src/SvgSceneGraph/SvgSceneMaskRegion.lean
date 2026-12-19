import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneResource.cs — `ResolveMaskPayload`: empty mask regions

  SVG 1.1 §14.4: a negative mask `width`/`height` is an error and zero disables rendering of the
  element. `TransformsService.CalculateRect` yields no rectangle when the resolved width or height
  is `≤ 0`, `CompileMaskNode` then returns no node, and `ResolveMaskPayload` substitutes the empty
  mask payload, so the masked element contributes no pixels (it used to be drawn unmasked).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneMaskRegion

/-- `CalculateRect` validity of the resolved mask size. -/
def regionValid (w h : Rat) : Bool := decide (0 < w) && decide (0 < h)

inductive Payload | empty | mask
  deriving DecidableEq, Repr

def resolvePayload (w h : Rat) : Payload := if regionValid w h then .mask else .empty

/-- Coverage of the element at a point under the payload (`maskValue` = the rendered mask's
    luminance there, in `[0,1]`). -/
def coverage (p : Payload) (maskValue : Rat) : Rat := match p with | .empty => 0 | .mask => maskValue

/-- A zero or negative mask size hides the element everywhere. -/
theorem empty_region_hides_element (w h m : Rat) (hn : w ≤ 0 ∨ h ≤ 0) :
    coverage (resolvePayload w h) m = 0 := by
  have : regionValid w h = false := by simp [regionValid]; grind
  simp [resolvePayload, this, coverage]

/-- A positive mask size uses the rendered mask. -/
theorem valid_region_uses_mask (w h m : Rat) (hw : 0 < w) (hh : 0 < h) :
    coverage (resolvePayload w h) m = m := by
  have : regionValid w h = true := by simp [regionValid, hw, hh]
  simp [resolvePayload, this, coverage]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneResource"
  let file := "src/Svg.SceneGraph/SvgSceneResource.cs"
  [ ⟨``empty_region_hides_element, .impl, s, file, "L137-L155", ["masking.Masking#3", "element.mask"],
      "A mask with zero (disables rendering) or negative (error) size hides the masked element."⟩,
    ⟨``valid_region_uses_mask, .impl, s, file, "L137-L160", ["masking.Masking"],
      "A mask with a positive size renders through the compiled mask."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneMaskRegion
