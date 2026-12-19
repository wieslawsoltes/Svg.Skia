import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart02Depth

/-! # src/Svg.Custom/Compatibility/SvgInlineStyleAttributeParser.cs — quantified laws (#612)

The inline `style` attribute scanner mirrors the stylesheet declaration scanner; its laws are
stated over the shared model. -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgInlineStyleAttributeParserDepth

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart02Depth

theorem inline_decl_end_plain (m r : List Char) (i : Nat) (h : ∀ c ∈ m, plain ';' c) :
    scanTop ';' (m ++ ';' :: r) none false 0 i = some (i + m.length) :=
  scan_top_plain ';' m r i h (by decide)

theorem inline_decl_end_quoted (rest : List Char) (p i : Nat) :
    scanTop ';' ('\'' :: ';' :: '\'' :: rest) none false p i = scanTop ';' rest none false p (i + 3) := by
  simp [scanTop]

theorem inline_separator_plain (m r : List Char) (i : Nat) (h : ∀ c ∈ m, plain ':' c) :
    scanTop ':' (m ++ ':' :: r) none false 0 i = some (i + m.length) :=
  scan_top_plain ':' m r i h (by decide)

theorem inline_skip_ignorable (l r : List Lex) (h : skipIgnorable l = some r) :
    r = [] ∨ ∃ c t, r = .other c :: t :=
  skip_ignorable_stops_at_content l r h

theorem inline_skip_comment (m r : List Char) (i : Nat) (h : '*' ∉ m) :
    skipComment (m ++ '*' :: '/' :: r) i = some (i + m.length + 2) :=
  skip_comment_plain m r i h

theorem inline_normalize_segment (a b : List Seg) :
    normalize (a ++ .comment :: b) = normalize a ++ normalize b :=
  normalize_drops_comments a b

theorem inline_trim_segment (isWs : Char → Bool) (l : List Char) (h : ∀ c ∈ l, isWs c = true) :
    trimSeg isWs l = none :=
  trim_seg_all_ws isWs l h

/-- `NormalizeInlineDeclarationName`: ASCII lower-casing, except custom properties (`--x`). -/
def lowerAscii (c : Char) : Char := if 'A' ≤ c ∧ c ≤ 'Z' then Char.ofNat (c.toNat + 32) else c

def normalizeName (isCustom : Bool) (name : List Char) : List Char :=
  if isCustom then name else name.map lowerAscii

theorem normalize_name_custom_preserved (name : List Char) : normalizeName true name = name := rfl

theorem normalize_name_lowercase_fixed (name : List Char) (h : ∀ c ∈ name, ¬('A' ≤ c ∧ c ≤ 'Z')) :
    normalizeName false name = name := by
  unfold normalizeName
  simp only [Bool.false_eq_true, ↓reduceIte]
  conv => rhs; rw [← List.map_id name]
  apply List.map_congr_left
  intro c hc
  simp [lowerAscii, h c hc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgInlineStyleAttributeParser"
  let f := "src/Svg.Custom/Compatibility/SvgInlineStyleAttributeParser.cs"
  [ ⟨``inline_decl_end_plain, .impl, s, f, "L125-L194", [], "An inline declaration ends at the first top-level ';'."⟩,
    ⟨``inline_decl_end_quoted, .impl, s, f, "L125-L194", [], "Quoted ';' never ends an inline declaration."⟩,
    ⟨``inline_separator_plain, .impl, s, f, "L196-L259", [], "The property separator is the first top-level ':'."⟩,
    ⟨``inline_skip_ignorable, .impl, s, f, "L261-L287", [], "Skipping stops exactly at declaration content or the end."⟩,
    ⟨``inline_skip_comment, .impl, s, f, "L294-L308", [], "An inline comment ends just after the first '*/'."⟩,
    ⟨``inline_normalize_segment, .impl, s, f, "L310-L373", [], "Comments outside strings are removed from inline declarations."⟩,
    ⟨``normalize_name_custom_preserved, .impl, s, f, "L375-L407", [], "Custom property names keep their case."⟩,
    ⟨``normalize_name_lowercase_fixed, .impl, s, f, "L375-L407", [], "Lower-case names are unchanged by normalization."⟩,
    ⟨``inline_trim_segment, .impl, s, f, "L409-L439", [], "All-whitespace inline segments trim to nothing."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgInlineStyleAttributeParserDepth
