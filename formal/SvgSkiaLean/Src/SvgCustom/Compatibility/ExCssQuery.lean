import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/ExCssQuery.cs — selector specificity packing

  `EncodeSpecificity` packs `(ids, classes, tags)` into 4-bit fields below the inline-style
  specificity `2¹⁶`, each component saturating at 15 (it used to OR unbounded shifted counts, so
  16 classes collided with one id — formerly the counterexample `specificity_class_overflow_equals_id`).
  The packing respects the CSS lexicographic order, strictly while components stay below 16.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQuery

def sat (x : Nat) : Nat := min x 15

/-- `EncodeSpecificity`. -/
def encode (ids classes tags : Nat) : Nat := sat ids * 4096 + sat classes * 256 + sat tags * 16

/-- CSS specificity order: lexicographic on `(ids, classes, tags)`. -/
def cssLe (i c t i' c' t' : Nat) : Prop := i < i' ∨ (i = i' ∧ c < c') ∨ (i = i' ∧ c = c' ∧ t ≤ t')

/-- Every selector specificity stays below the inline-style specificity (`1 << 16`). -/
theorem encode_below_inline (i c t : Nat) : encode i c t < 65536 := by
  unfold encode sat; omega

/-- One more id always outranks any number of classes and tags (the overflow is gone). -/
theorem id_outranks_classes (i c t c' t' : Nat) (h : i < 15) : encode i c t < encode (i + 1) c' t' := by
  unfold encode sat; omega

/-- More ids always win, whatever the classes and tags, while ids stay within the 4-bit field. -/
theorem ids_dominate (i c t i' c' t' : Nat) (h : i < i') (h' : i' ≤ 15) :
    encode i c t < encode i' c' t' := by
  unfold encode sat; omega

/-- Below 16 per component the packing is exactly the CSS order. -/
theorem encode_faithful (i c t i' c' t' : Nat) (hi : i < 16) (hc : c < 16) (ht : t < 16)
    (hi' : i' < 16) (hc' : c' < 16) (ht' : t' < 16) :
    encode i c t ≤ encode i' c' t' ↔ cssLe i c t i' c' t' := by
  unfold cssLe encode sat; omega

/-- `#target` beats 16 classes (CssSelectorConformanceTests). -/
theorem sixteen_classes_below_id : encode 0 16 1 < encode 1 0 0 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExCssQuery"
  let f := "src/Svg.Custom/Compatibility/ExCssQuery.cs"
  [ ⟨``encode_below_inline, .impl, s, f, "L472-L499", ["styling.StylingWithCSS", "styling.StyleAttribute"],
      "Selector specificities stay below the inline-style specificity."⟩,
    ⟨``id_outranks_classes, .impl, s, f, "L472-L499", ["styling.SVGUseOfCSS#1", "conform.ConformingSVGViewers#25"],
      "An extra id selector always outranks any number of classes (no field overflow)."⟩,
    ⟨``ids_dominate, .impl, s, f, "L472-L499", ["styling.SVGUseOfCSS#1", "styling.StylingWithCSS"],
      "More id selectors always outrank fewer, whatever the class and tag counts."⟩,
    ⟨``encode_faithful, .impl, s, f, "L472-L499", ["styling.StylingWithCSS"],
      "Below 16 per component, packing is exactly the CSS order."⟩,
    ⟨``sixteen_classes_below_id, .impl, s, f, "L472-L499", ["styling.SVGUseOfCSS#1"],
      "Vector: #id beats a selector with 16 classes."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQuery
