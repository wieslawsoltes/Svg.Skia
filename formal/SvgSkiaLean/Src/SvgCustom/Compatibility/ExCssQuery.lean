import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/ExCssQuery.cs — selector specificity packing.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQuery

/-- `GetSpecificity`: `ids·2¹² | classes·2⁸ | tags·2⁴` (bitwise OR of shifted counts). -/
def packed (ids classes tags : Nat) : Nat := (ids * 4096) ||| (classes * 256) ||| (tags * 16)

/-- CSS specificity order: lexicographic on `(ids, classes, tags)`. -/
def cssLt (a b : Nat × Nat × Nat) : Bool :=
  a.1 < b.1 || (a.1 == b.1 && (a.2.1 < b.2.1 || (a.2.1 == b.2.1 && a.2.2 < b.2.2)))

/-- DEFECT: 16 classes pack to the same value as one id, although `(1,0,0) > (0,16,0)` in CSS. -/
theorem specificity_class_overflow_equals_id :
    packed 0 16 0 = packed 1 0 0 ∧ cssLt (0, 16, 0) (1, 0, 0) = true := by decide

/-- DEFECT: OR-merging loses counts: `#a.c1…c16` packs equal to `#a` alone. -/
theorem specificity_or_merge_loses_classes : packed 1 16 0 = packed 1 0 0 ∧ cssLt (1, 0, 0) (1, 16, 0) = true := by
  decide

/-- Within 4-bit fields (< 16 each) packing is faithful to the CSS order (checked exhaustively). -/
theorem specificity_faithful_small :
    (List.range 4).all (fun i => (List.range 16).all (fun c => (List.range 16).all (fun t =>
      packed i c t == i * 4096 + c * 256 + t * 16))) = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExCssQuery"
  [
    ⟨``specificity_class_overflow_equals_id, .impl, s, "src/Svg.Custom/Compatibility/ExCssQuery.cs", "L454-L462", ["styling.StylingWithCSS", "styling.StyleElement"],
      "DEFECT: 16 classes pack to the same specificity as one id."⟩,
    ⟨``specificity_or_merge_loses_classes, .impl, s, "src/Svg.Custom/Compatibility/ExCssQuery.cs", "L454-L462", ["styling.StylingWithCSS"],
      "DEFECT: OR packing loses class counts when fields overflow."⟩,
    ⟨``specificity_faithful_small, .impl, s, "src/Svg.Custom/Compatibility/ExCssQuery.cs", "L454-L462", ["styling.CaseSensitivity"],
      "Packing is faithful while each component stays below 16."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQuery
