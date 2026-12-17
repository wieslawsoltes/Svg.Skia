import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/ClipPath.cs, PathClip.cs — nested clip paths.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.ClipPath

/-- A clip path is a union of path clips, intersected with its own nested `Clip`. -/
inductive CP where
  | mk (clips : List Bool) (nested : Option CP)

/-- Point membership: inside some clip and (if present) inside the nested clip. -/
def CP.mem : CP → Bool
  | .mk cs none => cs.any id
  | .mk cs (some n) => cs.any id && n.mem

/-- `IsEmpty` (no clips) clips everything away. -/
theorem empty_clip_excludes (n : Option CP) : (CP.mk [] n).mem = false := by
  cases n <;> simp [CP.mem]

/-- Nested `clip-path` on a `clipPath` only shrinks the region. -/
theorem nested_clip_shrinks (cs : List Bool) (n : CP) : (CP.mk cs (some n)).mem = true → (CP.mk cs none).mem = true := by
  simp [CP.mem]; intro h _; exact h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/ClipPath"
  [
    ⟨``empty_clip_excludes, .impl, s, "src/ShimSkiaSharp/ClipPath.cs", "L9-L44", ["masking.EstablishingANewClippingPath", "element.clipPath"],
      "An empty clipPath clips away everything."⟩,
    ⟨``nested_clip_shrinks, .impl, s, "src/ShimSkiaSharp/PathClip.cs", "L9-L37", ["masking.EstablishingANewClippingPath", "property.clip-path"],
      "clip-path on a clipPath intersects (only shrinks) the clip region."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.ClipPath
