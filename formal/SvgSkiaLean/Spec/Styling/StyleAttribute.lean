import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.5–6.6 The `style` attribute follows CSS declaration syntax

  A `style` attribute is a CSS declaration block body: `;`-separated `name : value`
  declarations, white space around tokens ignored, empty declarations skipped, and property
  names matched ASCII case-insensitively (CSS rules), unlike presentation attributes.
-/

namespace SvgSkiaLean.Spec.Styling.StyleAttribute

def isWs (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r'

def trim (s : List Char) : List Char := ((s.dropWhile isWs).reverse.dropWhile isWs).reverse

def lowerAscii (c : Char) : Char := if 'A' ≤ c ∧ c ≤ 'Z' then Char.ofNat (c.toNat + 32) else c

/-- Split on a separator character. -/
def splitOn (sep : Char) : List Char → List (List Char)
  | [] => [[]]
  | c :: cs =>
    let r := splitOn sep cs
    if c == sep then [] :: r else match r with
      | g :: gs => (c :: g) :: gs
      | [] => [[c]]

/-- Parse one declaration `name : value`. -/
def declaration (d : List Char) : Option (List Char × List Char) :=
  let name := trim (d.takeWhile (· != ':'))
  let rest := d.dropWhile (· != ':')
  if rest.isEmpty || name.isEmpty then none else some (name.map lowerAscii, trim (rest.drop 1))

def parseStyle (s : List Char) : List (List Char × List Char) := (splitOn ';' s).filterMap declaration

theorem style_attribute_css_syntax :
    parseStyle " fill : red ;Stroke-Width:2px;; ".toList =
      [("fill".toList, "red".toList), ("stroke-width".toList, "2px".toList)] ∧
    parseStyle "FILL:blue".toList = [("fill".toList, "blue".toList)] ∧
    parseStyle "garbage".toList = [] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``style_attribute_css_syntax, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.StyleAttribute#1", "styling.StylingWithCSS#3", "styling.CaseSensitivity#5",
       "attribute.style"],
      "style attributes are parsed as CSS declarations (case-insensitive names, ';' separated)."⟩ ]

end SvgSkiaLean.Spec.Styling.StyleAttribute
