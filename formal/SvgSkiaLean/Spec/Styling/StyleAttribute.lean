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

private theorem lower_ascii_idem_ascii : ∀ n : Fin 128,
    lowerAscii (lowerAscii (Char.ofNat n.val)) = lowerAscii (Char.ofNat n.val) := by decide

private theorem lower_ascii_idem (c : Char) : lowerAscii (lowerAscii c) = lowerAscii c := by
  by_cases hc : c.toNat < 128
  · have := lower_ascii_idem_ascii ⟨c.toNat, hc⟩
    simpa using this
  · have hn : ¬('A' ≤ c ∧ c ≤ 'Z') := by
      intro ⟨_, h2⟩
      rw [Char.le_def, UInt32.le_iff_toNat_le] at h2
      have : c.toNat = c.val.toNat := rfl
      have : ('Z' : Char).val.toNat = 90 := rfl
      omega
    have hl : lowerAscii c = c := by simp [lowerAscii, hn]
    rw [hl, hl]

private theorem split_on_ne_nil (sep : Char) (s : List Char) : splitOn sep s ≠ [] := by
  cases s with
  | nil => simp [splitOn]
  | cons c cs =>
    simp only [splitOn]
    split
    · simp
    · split <;> simp

/-- CSS declaration blocks: `;` separates independent declarations. -/
theorem split_on_append (sep : Char) (s t : List Char) :
    splitOn sep (s ++ sep :: t) = splitOn sep s ++ splitOn sep t := by
  induction s with
  | nil => simp [splitOn]
  | cons c cs ih =>
    simp only [List.cons_append, splitOn, ih]
    split
    · simp
    · obtain ⟨g, gs, hg⟩ : ∃ g gs, splitOn sep cs = g :: gs := by
        cases h : splitOn sep cs with
        | nil => exact absurd h (split_on_ne_nil sep cs)
        | cons g gs => exact ⟨g, gs, rfl⟩
      simp [hg]

/-- Every `style` value is parsed declaration by declaration across `;`, as in CSS. -/
theorem parse_style_append (s t : List Char) :
    parseStyle (s ++ ';' :: t) = parseStyle s ++ parseStyle t := by
  simp [parseStyle, split_on_append]

/-- CSS rules: property names are matched case-insensitively (normalised to lower case). -/
theorem declaration_name_lowercase (d n v : List Char) (h : declaration d = some (n, v)) :
    n.map lowerAscii = n := by
  unfold declaration at h
  dsimp only at h
  split at h
  · simp at h
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    rw [← h.1, List.map_map]
    congr 1; funext c; exact lower_ascii_idem c

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``style_attribute_css_syntax, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.StyleAttribute#1", "styling.StylingWithCSS#3", "styling.CaseSensitivity#5",
       "attribute.style"],
      "style attributes are parsed as CSS declarations (case-insensitive names, ';' separated)."⟩,
    ⟨``parse_style_append, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.StyleAttribute#1", "styling.StylingWithCSS#3", "styling.CaseSensitivity#5"],
      "For all style values: ';'-separated declarations are parsed independently (CSS syntax)."⟩,
    ⟨``declaration_name_lowercase, .spec, "Spec/Styling", "spec:styling.html#StyleAttribute", "-",
      ["styling.CaseSensitivity#5", "styling.StyleAttribute#1", "styling.StylingWithCSS#3"],
      "For all declarations: property names are case-normalised, as CSS rules require."⟩,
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
