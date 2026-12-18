import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgElement.JavaScriptDomState.cs and SvgCssDeclarationPriority.cs

  Elements keep the raw attribute text seen by scripts (`getAttribute`) and the raw `href`
  values per namespace (SVG 1.1 §5.3.2 `xlink:href`, SVG 2 `href`); clones copy that state.
  CSS declarations ending in `!important` (CSS 2.1 §6.4.2, used by SVG style sheets §6.4) are
  recognised at the end of the value, after trailing whitespace and comments, unless the `!`
  is escaped by an odd number of backslashes.

  Maps are association lists; strings are character lists.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityElementState

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

/-! ## Script-visible attribute values (L14-L51) -/

def lookup (m : List (Str × Str)) (k : Str) : Option Str := (m.find? (·.1 == k)).map (·.2)

def setValue (m : List (Str × Str)) (k v : Str) : List (Str × Str) := (m.filter (·.1 != k)) ++ [(k, v)]

theorem get_after_set (m : List (Str × Str)) (k v : Str) : lookup (setValue m k v) k = some v := by
  simp [lookup, setValue, List.find?_append, List.find?_filter]
  induction m <;> simp_all

theorem set_value_replaces (k a b : Str) : setValue [(k, a)] k b = [(k, b)] := by simp [setValue]

def clearValue (m : List (Str × Str)) (k : Str) : List (Str × Str) := m.filter (·.1 != k)

theorem get_after_clear (m : List (Str × Str)) (k : Str) : lookup (clearValue m k) k = none := by
  simp [lookup, clearValue, List.find?_filter]

theorem get_missing (k : Str) : lookup [] k = none := rfl

/-- `CopyJavaScriptDomAttributeValuesTo`: an empty source leaves the target unchanged. -/
def copyTo (src tgt : List (Str × Str)) : List (Str × Str) := if src.isEmpty then tgt else src

theorem copy_empty_keeps_target (t : List (Str × Str)) : copyTo [] t = t := rfl

/-! ## Raw href values (L60-L121) -/

/-- `TryGetCompatibilityHrefAttributeValue`: a null namespace is the empty namespace. -/
def hrefValue (m : List (Str × Str)) (ns : Option Str) : Option Str := lookup m (ns.getD [])

theorem href_null_namespace (v : Str) : hrefValue [([], v)] none = some v := rfl

/-- `TryGetCompatibilityHrefAttributeValueAfterParse`. -/
def afterParse (has : Bool) (v : Option Nat) : Option (Option Nat) := if has then some v else none

theorem after_parse_unset (v : Option Nat) : afterParse false v = none := rfl

structure State where
  dom : List (Str × Str)
  hrefs : List (Str × Str)
  hasAfter : Bool
  after : Option Nat

/-- `CopyCustomStateTo`. -/
def copyState (src tgt : State) : State :=
  let dom := copyTo src.dom tgt.dom
  if src.hrefs.isEmpty then
    if src.hasAfter then ⟨dom, tgt.hrefs, true, src.after⟩ else ⟨dom, tgt.hrefs, tgt.hasAfter, tgt.after⟩
  else ⟨dom, src.hrefs, src.hasAfter, src.after⟩

theorem copy_state_hrefs (s t : State) (h : s.hrefs ≠ []) : (copyState s t).hrefs = s.hrefs := by
  cases hs : s.hrefs with
  | nil => exact absurd hs h
  | cons x xs => simp [copyState, hs]

theorem copy_state_after_parse_only (d : List (Str × Str)) (v : Option Nat) (t : State) :
    (copyState ⟨d, [], true, v⟩ t).after = v := by simp [copyState]

/-! ## `!important` (L23-L90) -/

def isWs (c : Char) : Bool := c.isWhitespace

/-- Text after the matching `/*` when scanning a reversed value (so after `*` `/`). -/
def dropComment : Str → Option Str
  | '*' :: '/' :: r => some r
  | _ :: r => dropComment r
  | [] => none

/-- `MoveBeforeTrailingWhitespaceAndComments` on the reversed value. -/
def stripTail : Nat → Str → Option Str
  | 0, r => some r
  | f + 1, r =>
    match r.dropWhile isWs with
    | [] => none
    | '/' :: '*' :: rest => (dropComment rest).bind (stripTail f)
    | r' => some r'

theorem strip_tail_examples :
    stripTail 5 "red /*c*/ ".toList.reverse = some "red".toList.reverse ∧ stripTail 5 "  ".toList = none ∧
    stripTail 5 "a/*x".toList.reverse = some "a/*x".toList.reverse := by decide

/-- `IsEscaped`: an odd run of backslashes before the position (reversed tail given). -/
def isEscaped (before : Str) : Bool := (before.takeWhile (· = '\\')).length % 2 = 1

theorem is_escaped_examples : isEscaped "\\a".toList = true ∧ isEscaped "\\\\a".toList = false ∧ isEscaped [] = false := by decide

/-- `TryFindTrailingImportant`: the value before `!` when it ends in `! important`. -/
def trailingImportant (v : Str) : Option Str :=
  match stripTail (v.length + 1) v.reverse with
  | none => none
  | some r =>
    if lower (r.take 9) != "important".toList.reverse then none
    else match (r.drop 9).dropWhile isWs with
      | '!' :: before => if isEscaped before then none else some before.reverse
      | _ => none

theorem trailing_important_examples :
    trailingImportant "red !important".toList = some "red ".toList ∧
    trailingImportant "red! IMPORTANT /*c*/ ".toList = some "red".toList ∧
    trailingImportant "red \\!important".toList = none ∧ trailingImportant "red important".toList = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElement.JavaScriptDomState"
  let f := "src/Svg.Custom/Compatibility/SvgElement.JavaScriptDomState.cs"
  let p := "src/Svg.Custom/Compatibility/SvgCssDeclarationPriority.cs"
  let r := ["struct.DOMInterfaces"]
  [ ⟨``get_after_set, .impl, s, f, "L14-L25", r, "Stored script values are read back."⟩,
    ⟨``get_missing, .impl, s, f, "L14-L25", r, "Missing values are not found."⟩,
    ⟨``set_value_replaces, .impl, s, f, "L27-L31", r, "Setting replaces the value."⟩,
    ⟨``copy_empty_keeps_target, .impl, s, f, "L33-L41", r, "Empty state is not copied."⟩,
    ⟨``get_after_clear, .impl, s, f, "L43-L51", r, "Cleared values are gone."⟩,
    ⟨``href_null_namespace, .impl, s, f, "L60-L72", ["linking.xlinkRefAttrs"], "Null namespaces are empty."⟩,
    ⟨``after_parse_unset, .impl, s, f, "L91-L101", ["linking.xlinkRefAttrs"], "Unset parsed hrefs are absent."⟩,
    ⟨``copy_state_hrefs, .impl, s, f, "L103-L121", ["linking.xlinkRefAttrs"], "Clones copy raw hrefs."⟩,
    ⟨``copy_state_after_parse_only, .impl, s, f, "L103-L121", ["linking.xlinkRefAttrs"], "Parsed hrefs alone are copied."⟩,
    ⟨``trailing_important_examples, .impl, "Svg.Custom/SvgCssDeclarationPriority", p, "L23-L53", ["styling.StylingWithCSS"],
      "!important is found at the end."⟩,
    ⟨``strip_tail_examples, .impl, "Svg.Custom/SvgCssDeclarationPriority", p, "L55-L79", ["styling.StylingWithCSS"],
      "Trailing comments are skipped."⟩,
    ⟨``is_escaped_examples, .impl, "Svg.Custom/SvgCssDeclarationPriority", p, "L81-L90", ["styling.StylingWithCSS"],
      "Odd backslash runs escape."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityElementState
