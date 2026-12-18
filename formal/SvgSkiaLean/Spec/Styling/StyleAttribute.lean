import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.BasicDataTypes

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

/-- A `<length>` declaration of a CSS-defined property inside `style` follows CSS rules: the
  unit may be omitted only for zero. -/
theorem style_length_needs_unit (suffix : List Char) (h : suffix ≠ []) :
    Types.BasicDataTypes.cssUnit [] false = none ∧ Types.BasicDataTypes.cssUnit [] true = some .user ∧
    Types.BasicDataTypes.cssUnit suffix false = Types.BasicDataTypes.cssUnit suffix true ∧
    Types.BasicDataTypes.cssUnit "px".toList false = some (.unit "px".toList) := by
  refine ⟨rfl, rfl, ?_, by decide⟩
  simp [Types.BasicDataTypes.cssUnit, h]

/-- Style of `n` elements: one shared rule (`style` element or external sheet) or one inline
  `style` attribute per element. -/
inductive Styling (V : Type) | shared (rule : V) | inline (perElement : List V)

def computed {V : Type} (s : Styling V) (n i : Nat) (fallback : V) : V :=
  match s with
  | .shared r => if i < n then r else fallback
  | .inline vs => vs.getD i fallback

def editShared {V : Type} (v : V) : Styling V → Styling V
  | .shared _ => .shared v
  | .inline vs => .inline vs

/-- A shared rule keeps every element (or document) consistent under any edit; inline styles
  can diverge after an edit to one of them. -/
theorem shared_style_consistent {V : Type} (v w fb : V) (n i j : Nat) (hi : i < n) (hj : j < n) :
    computed (editShared w (.shared v)) n i fb = computed (editShared w (.shared v)) n j fb ∧
    computed (editShared w (.shared v)) n i fb = w := by
  simp [editShared, computed, hi, hj]

theorem inline_styles_diverge :
    computed (Styling.inline [1, 2]) 2 0 0 ≠ computed (Styling.inline [1, 2]) 2 1 0 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``style_attribute_css_syntax, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.StyleAttribute#1", "styling.StylingWithCSS#3", "styling.CaseSensitivity#5",
       "attribute.style"],
      "style attributes are parsed as CSS declarations (case-insensitive names, ';' separated)."⟩,
    ⟨``style_length_needs_unit, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.StyleAttribute#2"],
      "Non-zero lengths of CSS properties in style attributes need a unit."⟩,
    ⟨``shared_style_consistent, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.StyleAttribute#3", "styling.StyleAttribute#4"],
      "A shared style element or external sheet keeps all users consistent under edits."⟩,
    ⟨``inline_styles_diverge, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.StyleAttribute#3"],
      "Per-element inline styles can diverge, hence the advice to regroup reused styles."⟩ ]

end SvgSkiaLean.Spec.Styling.StyleAttribute
