import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Editing/SvgDocumentEditingExtensions.cs — `UpdateStyleAttributes`

  `UpdateStyleAttributes` rejects null arguments, then walks the document in traversal order and
  applies `update` to every visual element accepted by `predicate`, returning how many it
  updated (styling: SVG 1.1 §6 presentation attributes, edited through the DOM).
-/

namespace SvgSkiaLean.Src.SvgModel.Editing.SvgDocumentEditingStyleUpdates

/-- Elements in traversal order: `some v` for visual elements, `none` for the others. -/
def updateStyles {α : Type} (hasDocument hasPredicate hasUpdate : Bool) (pred : α → Bool) (elems : List (Option α)) :
    Except String (List α) :=
  if !hasDocument then .error "ArgumentNullException(document)"
  else if !hasPredicate then .error "ArgumentNullException(predicate)"
  else if !hasUpdate then .error "ArgumentNullException(update)"
  else .ok (elems.filterMap fun e => e.filter pred)

theorem update_styles_null_arguments {α : Type} (p : α → Bool) (es : List (Option α)) :
    updateStyles false true true p es = .error "ArgumentNullException(document)" ∧
    updateStyles true false true p es = .error "ArgumentNullException(predicate)" ∧
    updateStyles true true false p es = .error "ArgumentNullException(update)" := ⟨rfl, rfl, rfl⟩

/-- The updated elements are the accepted visual elements, in traversal order; so the count
    never exceeds the number of elements. -/
theorem update_styles_count_le {α : Type} (p : α → Bool) (es : List (Option α)) (us : List α)
    (h : updateStyles true true true p es = .ok us) : us.length ≤ es.length := by
  simp only [updateStyles] at h
  cases h
  exact List.length_filterMap_le _ _

theorem update_styles_skips_non_visual {α : Type} (p : α → Bool) (es : List (Option α)) :
    updateStyles true true true p (none :: es) = updateStyles true true true p es := by
  simp [updateStyles]

theorem update_styles_example :
    updateStyles true true true (fun n : Nat => n % 2 == 0) [some 1, none, some 2, some 4] = .ok [2, 4] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgDocumentEditingExtensions"
  let f := "src/Svg.Model/Editing/SvgDocumentEditingExtensions.cs"
  [ ⟨``update_styles_null_arguments, .impl, s, f, "L38-L69", ["styling.UsingPresentationAttributes"], "Null arguments throw."⟩,
    ⟨``update_styles_count_le, .impl, s, f, "L38-L69", ["styling.UsingPresentationAttributes"], "At most every element is updated."⟩,
    ⟨``update_styles_skips_non_visual, .impl, s, f, "L38-L69", ["styling.UsingPresentationAttributes"], "Non-visual elements are skipped."⟩,
    ⟨``update_styles_example, .impl, s, f, "L38-L69", ["styling.UsingPresentationAttributes"], "Matching visual elements are updated."⟩ ]

end SvgSkiaLean.Src.SvgModel.Editing.SvgDocumentEditingStyleUpdates
