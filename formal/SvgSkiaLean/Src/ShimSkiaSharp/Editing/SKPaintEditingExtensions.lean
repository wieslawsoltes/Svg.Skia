import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/Editing/SKPaintEditingExtensions.cs — color/shader transforms.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPaintEditingExtensions

/-- `ApplyColorTransform` rewrites the paint color only when present. -/
def applyColor (f : Nat → Nat) : Option Nat → Option Nat
  | some c => some (f c)
  | none => none

theorem apply_color_none (f : Nat → Nat) : applyColor f none = none := rfl

theorem apply_color_compose (f g : Nat → Nat) (c : Option Nat) :
    applyColor f (applyColor g c) = applyColor (f ∘ g) c := by cases c <;> rfl

theorem apply_color_id (c : Option Nat) : applyColor id c = c := by cases c <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/Editing/SKPaintEditingExtensions"
  [
    ⟨``apply_color_none, .impl, s, "src/ShimSkiaSharp/Editing/SKPaintEditingExtensions.cs", "L9-L26", [],
      "Color transform leaves color-less paints unchanged."⟩,
    ⟨``apply_color_compose, .impl, s, "src/ShimSkiaSharp/Editing/SKPaintEditingExtensions.cs", "L9-L26", [],
      "Successive color transforms compose."⟩,
    ⟨``apply_color_id, .impl, s, "src/ShimSkiaSharp/Editing/SKPaintEditingExtensions.cs", "L9-L26", [],
      "Identity color transform is a no-op."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPaintEditingExtensions
