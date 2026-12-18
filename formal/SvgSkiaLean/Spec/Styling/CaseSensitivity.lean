import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.7 Case sensitivity of property names and values

  Presentation attributes are XML: keyword values are case-sensitive and must use the exact
  case of their defining specification (`sRGB`, `italic`). CSS (style sheets and `style`)
  matches keywords case-insensitively. Authors are strongly recommended to use the exact case
  everywhere, which is the only spelling accepted in both contexts.
-/

namespace SvgSkiaLean.Spec.Styling.CaseSensitivity

def lowerAscii (c : Char) : Char := if 'A' ≤ c ∧ c ≤ 'Z' then Char.ofNat (c.toNat + 32) else c

def keywords : List (List Char) := ["sRGB", "linearRGB", "italic", "auto"].map String.toList

def attrKeyword (v : List Char) : Bool := keywords.contains v

def cssKeyword (v : List Char) : Bool := keywords.any fun k => k.map lowerAscii == v.map lowerAscii

theorem keyword_case_rules :
    attrKeyword "sRGB".toList = true ∧ attrKeyword "srgb".toList = false ∧
    attrKeyword "SRGB".toList = false ∧ attrKeyword "Italic".toList = false ∧
    cssKeyword "SRGB".toList = true := by decide

theorem exact_case_accepted_everywhere (v : List Char) (h : attrKeyword v = true) :
    cssKeyword v = true := by
  simp only [attrKeyword, List.contains_iff_mem] at h
  simp only [cssKeyword, List.any_eq_true, beq_iff_eq]
  exact ⟨v, h, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:styling.html#CaseSensitivity"
  [ ⟨``keyword_case_rules, .spec, "Spec/Styling", a, "-",
      ["styling.CaseSensitivity#3", "styling.CaseSensitivity#4"],
      "Attribute keywords need the exact case (sRGB); CSS keywords match case-insensitively."⟩,
    ⟨``exact_case_accepted_everywhere, .spec, "Spec/Styling", a, "-", ["styling.CaseSensitivity#6"],
      "Exact-case keywords are valid both as attributes and in CSS, hence the recommendation."⟩ ]

end SvgSkiaLean.Spec.Styling.CaseSensitivity
