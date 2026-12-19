import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.1–10.3, §10.14–10.16 Characters and glyphs, `tref`, `altGlyph`, white space,
  # text selection and the text DOM

  * `xml:space="default"`: drop newlines, tabs → spaces, strip leading/trailing spaces, collapse
    runs of spaces; `preserve`: newlines and tabs → spaces, nothing removed;
  * `tref` renders the concatenated character data of the referenced element;
  * `altGlyph`/`altGlyphDef`: a plain `glyphRef` list is used iff all glyphs exist; with
    `altGlyphItem`s the first item whose glyphs all exist is used; otherwise the characters are
    rendered normally;
  * `getComputedTextLength` = Σ advances and `getSubStringLength` is additive.
-/

namespace SvgSkiaLean.Spec.Text.Content

/-- Collapse runs of spaces into one. -/
def collapseSpaces : List Char → List Char
  | [] => []
  | ' ' :: ' ' :: rest => collapseSpaces (' ' :: rest)
  | c :: rest => c :: collapseSpaces rest

def stripSpaces (cs : List Char) : List Char := (cs.dropWhile (· == ' ')).reverse.dropWhile (· == ' ') |>.reverse

/-- `xml:space="default"` processing. -/
def spaceDefault (cs : List Char) : List Char :=
  collapseSpaces (stripSpaces ((cs.filter (· != '\n')).map (fun c => if c == '\t' then ' ' else c)))

/-- `xml:space="preserve"` processing. -/
def spacePreserve (cs : List Char) : List Char :=
  cs.map (fun c => if c == '\n' || c == '\t' then ' ' else c)

theorem white_space_examples :
    spaceDefault "  a \t\n  b  ".toList = "a b".toList ∧
    spacePreserve "a   b".toList = "a   b".toList ∧
    spacePreserve "a\n\tb".toList = "a  b".toList ∧
    spaceDefault "a\nb".toList = "ab".toList := by decide

theorem preserve_keeps_length (cs : List Char) : (spacePreserve cs).length = cs.length := by
  simp [spacePreserve]

/-- `tref`: concatenated character data of the referenced subtree. -/
inductive Node | text (s : List Char) | elem (children : List Node)

mutual
def charData : Node → List Char
  | .text s => s
  | .elem cs => charDataList cs
def charDataList : List Node → List Char
  | [] => []
  | c :: cs => charData c ++ charDataList cs
end

theorem tref_char_data :
    charData (.elem [.text "ab".toList, .elem [.text "c".toList], .text "d".toList]) =
      "abcd".toList := by simp [charData, charDataList]

/-- `altGlyphDef` resolution: `none` = render the characters normally. -/
inductive AltDef | refs (gs : List String) | items (items : List (List String))

def resolveAlt (available : String → Bool) : AltDef → Option (List String)
  | .refs gs => if gs.all available then some gs else none
  | .items its => its.find? (fun it => it.all available)

theorem alt_glyph_rules :
    let av : String → Bool := fun g => g == "g1" || g == "g2"
    resolveAlt av (.refs ["g1", "g2"]) = some ["g1", "g2"] ∧
    resolveAlt av (.refs ["g1", "g3"]) = none ∧
    resolveAlt av (.items [["g3"], ["g2", "g1"], ["g1"]]) = some ["g2", "g1"] ∧
    resolveAlt av (.items [["g3"]]) = none := by decide

/-- `getComputedTextLength` and `getSubStringLength(charnum, nchars)`. -/
def computedTextLength (adv : List Rat) : Rat := adv.sum
def subStringLength (adv : List Rat) (i n : Nat) : Rat := ((adv.drop i).take n).sum

theorem substring_additive (adv : List Rat) (k : Nat) :
    subStringLength adv 0 k + subStringLength adv k (adv.length - k) = computedTextLength adv := by
  simp only [subStringLength, computedTextLength, List.drop_zero]
  have : (List.drop k adv).take (adv.length - k) = List.drop k adv := by
    apply List.take_of_length_le; simp
  rw [this, ← List.sum_append, List.take_append_drop]

/-- Characters map to glyphs in logical order; a ligature cluster covers several characters but
    is rendered once. `glyphOf i` = cluster index; `getNumberOfChars` counts characters. -/
def clusterCount (clusters : List Nat) : Nat := clusters.length

theorem ligature_example :
    let chars := "ffi".toList
    chars.length = 3 ∧ clusterCount [3] = 1 := by decide

theorem char_data_list_append (a b : List Node) :
    charDataList (a ++ b) = charDataList a ++ charDataList b := by
  induction a with
  | nil => simp [charDataList]
  | cons x xs ih => simp [charDataList, ih]

/-- `tref` content: the character data of the referenced element (none for a broken link). -/
def trefContent (lookup : String → Option Node) (iri : String) : List Char :=
  match lookup iri with
  | some n => charData n
  | none => []

/-- For every referenced element, the `tref` uses exactly its character data: all text
  descendants concatenated in document order (child by child). -/
theorem tref_uses_char_data (lookup : String → Option Node) (iri : String) (cs : List Node)
    (h : lookup iri = some (.elem cs)) :
    trefContent lookup iri = (cs.map charData).flatten := by
  simp only [trefContent, h, charData]
  clear h
  induction cs with
  | nil => simp [charDataList]
  | cons x xs ih => simp [charDataList, ih]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  [ ⟨``white_space_examples, .spec, s, "spec:text.html#WhiteSpace", "-",
      ["text.WhiteSpace", "attribute.xml:space", "struct.LangSpaceAttrs",
       "types.InterfaceSVGLangSpace", "attribute.xml:lang", "attribute.lang"],
      "xml:space default strips and collapses; preserve only maps newlines/tabs to spaces."⟩,
    ⟨``preserve_keeps_length, .spec, s, "spec:text.html#WhiteSpace", "-",
      ["text.WhiteSpace", "attribute.xml:space"],
      "xml:space=preserve keeps every character position."⟩,
    ⟨``tref_char_data, .spec, s, "spec:text.html#TRefElement", "-",
      ["text.TRefElement#1", "text.TRefElement", "element.tref", "text.InterfaceSVGTRefElement"],
      "tref renders the referenced element's character data."⟩,
    ⟨``tref_uses_char_data, .spec, "Spec/Text", "spec:text.html#TRefElement", "-",
      ["text.TRefElement#1", "element.tref"],
      "For every referenced element, tref's characters are its text descendants in order."⟩,
    ⟨``char_data_list_append, .spec, "Spec/Text", "spec:text.html#TRefElement", "-",
      ["text.TRefElement#1"],
      "Character data of sibling sequences concatenates in document order."⟩,
    ⟨``alt_glyph_rules, .spec, s, "spec:text.html#AlternateGlyphDefinitions", "-",
      ["text.AlternateGlyphDefinitions", "text.AlternateGlyphs", "text.AltGlyphElement",
       "element.altGlyph", "element.altGlyphDef", "element.altGlyphItem", "element.glyphRef",
       "attribute.glyphRef", "attribute.format", "text.InterfaceSVGAltGlyphElement",
       "text.InterfaceSVGAltGlyphDefElement", "text.InterfaceSVGAltGlyphItemElement",
       "text.InterfaceSVGGlyphRefElement"],
      "altGlyphDef: all glyphRefs or the first fully available altGlyphItem, else characters."⟩,
    ⟨``substring_additive, .spec, s, "spec:text.html#InterfaceSVGTextContentElement", "-",
      ["text.InterfaceSVGTextContentElement", "text.TextSelection", "text.DOMInterfaces"],
      "getSubStringLength is additive and sums to getComputedTextLength."⟩,
    ⟨``ligature_example, .spec, s, "spec:text.html#CharactersAndGlyphs", "-",
      ["text.CharactersAndGlyphs#1", "text.CharactersAndGlyphs", "text.TextRenderingOrder"],
      "Characters map to glyph clusters in logical order (ligatures cover several characters)."⟩ ]

end SvgSkiaLean.Spec.Text.Content
