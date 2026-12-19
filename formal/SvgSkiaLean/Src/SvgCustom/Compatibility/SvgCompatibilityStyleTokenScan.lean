import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs — style-source token scan

  Before loading, the loader decides whether a document may carry style sheets (`<style`,
  an `xml-stylesheet` processing instruction or `@import`, SVG 1.1 §6.2-§6.4) by an ASCII,
  case-insensitive scan of the input. Streams are read in chunks; a 15-byte tail of the previous
  chunk is kept so tokens split across chunk boundaries are still found. Supplied CSS or an
  unseekable stream count as "may contain".

  Bytes are characters; chunks are lists.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityStyleTokenScan

abbrev Bytes := List Char

/-- `ToAsciiLower` (L392-L397). -/
def toLowerAscii (c : Char) : Char := if 'A' ≤ c ∧ c ≤ 'Z' then Char.ofNat (c.toNat + 32) else c

theorem to_lower_ascii_examples : toLowerAscii 'S' = 's' ∧ toLowerAscii 's' = 's' ∧ toLowerAscii '@' = '@' := by decide

/-- `StartsWithAsciiIgnoreCase` (L373-L384), with the length check made explicit. -/
def startsWithCI (v tok : Bytes) : Bool :=
  decide (tok.length ≤ v.length) && (v.take tok.length).map toLowerAscii == tok.map toLowerAscii

theorem starts_with_examples :
    startsWithCI "<STYLE>".toList "<style".toList = true ∧ startsWithCI "<st".toList "<style".toList = false := by decide

/-- `EndsWithAsciiIgnoreCase` (L386-L390). -/
def endsWithCI (v tok : Bytes) : Bool := decide (tok.length ≤ v.length) && startsWithCI (v.drop (v.length - tok.length)) tok

theorem ends_with_examples : endsWithCI "ab<sT".toList "<st".toList = true ∧ endsWithCI "t".toList "<st".toList = false := by
  decide

/-- `SpanStartsWithAsciiTokenAt` (L367-L371). -/
def startsAt (s : Bytes) (i : Nat) (tok : Bytes) : Bool := startsWithCI (s.drop i) tok

theorem starts_at_examples : startsAt "x <Style".toList 2 "<style".toList = true ∧ startsAt "x <St".toList 2 "<style".toList = false := by
  decide

def tokens : List Bytes := ["<style".toList, "xml-stylesheet".toList, "@import".toList]

/-- `SpanContainsCompatibilityStyleSourceToken` (L334-L365). -/
def spanContains (s : Bytes) : Bool := (List.range s.length).any fun i => tokens.any (startsAt s i)

theorem span_contains_examples :
    spanContains "<svg><STYLE/>".toList = true ∧ spanContains "a{} @IMPORT".toList = true ∧
    spanContains "<svg><rect/></svg>".toList = false := by decide

/-- `BoundaryContainsAsciiToken` (L313-L332): the token straddles tail and head. -/
def boundaryToken (tail head tok : Bytes) : Bool :=
  (List.range (min (tok.length - 1) tail.length)).any fun k =>
    let split := k + 1
    decide (tok.length - split ≤ head.length) && endsWithCI tail (tok.take split) && startsWithCI head (tok.drop split)

theorem boundary_token_examples :
    boundaryToken "abc<st".toList "yle>".toList "<style".toList = true ∧
    boundaryToken "<style".toList "".toList "<style".toList = false := by decide

/-- `BoundaryContainsCompatibilityStyleSourceToken` (L281-L286). -/
def boundaryContains (tail head : Bytes) : Bool := tokens.any (boundaryToken tail head)

theorem boundary_examples :
    boundaryContains "@imp".toList "ORT".toList = true ∧ boundaryContains "abc".toList "def".toList = false := by decide

/-- `UpdateCompatibilityStyleSourceScanTail` (L288-L311): the last 15 bytes seen. -/
def updateTail (span tail : Bytes) : Bytes :=
  if 15 ≤ span.length then span.drop (span.length - 15)
  else if tail.length + span.length ≤ 15 then tail ++ span
  else tail.drop (tail.length - (15 - span.length)) ++ span

theorem update_tail_examples :
    updateTail "abc".toList "xy".toList = "xyabc".toList ∧
    updateTail "0123456789".toList "abcdefghij".toList = "fghij0123456789".toList ∧
    (updateTail "0123456789abcdefXYZ".toList []).length = 15 := by decide

/-- `StreamContainsCompatibilityStyleSourceToken` (L253-L279) over chunks. -/
def streamContains : Bytes → List Bytes → Bool
  | _, [] => false
  | tail, c :: cs => (!tail.isEmpty && boundaryContains tail c) || spanContains c || streamContains (updateTail c tail) cs

theorem stream_split_token_found :
    streamContains [] ["<svg><st".toList, "yle>a{}".toList] = true ∧
    streamContains [] ["<svg>".toList, "<rect/>".toList] = false := by decide

/-- `MayContainCompatibilityStyleSources(string, css)` (L222-L228). -/
def mayContainText (cssBlank : Bool) (svg : Bytes) : Bool := !cssBlank || spanContains svg

theorem may_contain_text_css (s : Bytes) : mayContainText false s = true := rfl

/-- `MayContainCompatibilityStyleSources(stream, css)` (L230-L251). -/
def mayContainStream (cssBlank canSeek : Bool) (chunks : List Bytes) : Bool :=
  if !cssBlank then true else if !canSeek then true else streamContains [] chunks

theorem may_contain_unseekable (c : List Bytes) : mayContainStream true false c = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocumentCompatibilityLoader"
  let f := "src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs"
  let r := ["styling.StyleElement"]
  [ ⟨``may_contain_text_css, .impl, s, f, "L222-L228", r, "Supplied CSS always counts."⟩,
    ⟨``may_contain_unseekable, .impl, s, f, "L230-L251", r, "Unseekable streams are assumed to style."⟩,
    ⟨``stream_split_token_found, .impl, s, f, "L253-L279", r, "Tokens split across chunks are found."⟩,
    ⟨``boundary_examples, .impl, s, f, "L281-L286", r, "Boundary tokens are detected."⟩,
    ⟨``update_tail_examples, .impl, s, f, "L288-L311", r, "The tail keeps the last 15 bytes."⟩,
    ⟨``boundary_token_examples, .impl, s, f, "L313-L332", r, "A token may straddle the boundary."⟩,
    ⟨``span_contains_examples, .impl, s, f, "L334-L365", r, "Style tokens are found case-insensitively."⟩,
    ⟨``starts_at_examples, .impl, s, f, "L367-L371", r, "Token matching at an index."⟩,
    ⟨``starts_with_examples, .impl, s, f, "L373-L384", r, "Prefixes match case-insensitively."⟩,
    ⟨``ends_with_examples, .impl, s, f, "L386-L390", r, "Suffixes match case-insensitively."⟩,
    ⟨``to_lower_ascii_examples, .impl, s, f, "L392-L397", r, "ASCII lower-casing."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityStyleTokenScan
