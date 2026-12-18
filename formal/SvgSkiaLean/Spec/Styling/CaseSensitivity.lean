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

/-- Attribute keywords are accepted only in their exact defining case. -/
theorem attr_keyword_exact (v : List Char) : attrKeyword v = true ↔ v ∈ keywords := by
  simp [attrKeyword]

/-- No case variant of a keyword is accepted as a presentation attribute value. -/
theorem attr_keyword_case_variant_rejected (v k : List Char) (hk : k ∈ keywords) (hne : v ≠ k)
    (hl : v.map lowerAscii = k.map lowerAscii) : attrKeyword v = false := by
  rw [← Bool.not_eq_true, attr_keyword_exact]
  intro hv
  simp only [keywords, List.map_cons, List.map_nil, List.mem_cons, List.not_mem_nil,
    or_false] at hk hv
  rcases hk with rfl | rfl | rfl | rfl <;> rcases hv with rfl | rfl | rfl | rfl <;>
    first | exact hne rfl | exact absurd hl (by decide)

/-- `sRGB`: among all spellings with the same letters, only lowercase `s` + uppercase `RGB`. -/
theorem srgb_exact_case (v : List Char) (hl : v.map lowerAscii = "srgb".toList) :
    attrKeyword v = true ↔ v = "sRGB".toList := by
  constructor
  · intro h
    refine Decidable.byContradiction fun hne => ?_
    have := attr_keyword_case_variant_rejected v "sRGB".toList (by decide) hne
      (by rw [hl]; decide)
    simp [this] at h
  · rintro rfl; decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:styling.html#CaseSensitivity"
  [ ⟨``keyword_case_rules, .spec, "Spec/Styling", a, "-",
      ["styling.CaseSensitivity#3", "styling.CaseSensitivity#4"],
      "Attribute keywords need the exact case (sRGB); CSS keywords match case-insensitively."⟩,
    ⟨``attr_keyword_exact, .spec, "Spec/Styling", a, "-", ["styling.CaseSensitivity#3"],
      "For every value: an attribute keyword is accepted iff it is spelled exactly as defined."⟩,
    ⟨``attr_keyword_case_variant_rejected, .spec, "Spec/Styling", a, "-", ["styling.CaseSensitivity#3"],
      "Any case variant of a keyword is rejected in presentation attributes."⟩,
    ⟨``srgb_exact_case, .spec, "Spec/Styling", a, "-", ["styling.CaseSensitivity#4"],
      "Of all case spellings of srgb only sRGB is accepted."⟩,
    ⟨``exact_case_accepted_everywhere, .spec, "Spec/Styling", a, "-", ["styling.CaseSensitivity#6"],
      "Exact-case keywords are valid both as attributes and in CSS, hence the recommendation."⟩ ]

end SvgSkiaLean.Spec.Styling.CaseSensitivity
