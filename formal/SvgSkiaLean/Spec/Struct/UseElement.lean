import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.6 `use`: `width` / `height`

  On a `use` that references a `symbol` or `svg`, the `width`/`height` become the viewport
  size of the generated element: a negative value is an error and zero disables rendering of
  the instance (as for `svg`).
-/

namespace SvgSkiaLean.Spec.Struct.UseElement

/-- Rendering status of a `use` instance with viewport size `(w, h)`. -/
def useSizeStatus (w h : Rat) : Option Bool :=
  if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem use_size_status (w h : Rat) :
    (useSizeStatus w h = none ↔ (w < 0 ∨ h < 0)) ∧ useSizeStatus 0 10 = some false ∧
    useSizeStatus 10 10 = some true := by
  refine ⟨?_, by decide, by decide⟩
  unfold useSizeStatus; split <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``use_size_status, .spec, "Spec/Struct", "spec:struct.html#UseElement", "-",
      ["struct.UseElement#2", "element.use"],
      "use width/height: negative is an error, zero disables the instance."⟩ ]

end SvgSkiaLean.Spec.Struct.UseElement
