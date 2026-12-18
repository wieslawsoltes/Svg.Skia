import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgInlineStyleAttributeParser.cs — inline `style` declarations

  `style="…"` (SVG 1.1 §6.5) is split by a fast path into `name: value` declarations at
  top-level semicolons (outside quotes, parentheses and comments); comments are removed from
  names and values, both are trimmed, and names are lower-cased unless they are custom
  properties. Empty values are skipped (except for custom properties). Anything the fast path
  cannot read (no colon, unterminated quote, parenthesis or comment) falls back to the CSS
  parser on `#a{…}`.

  Strings are character lists; loops carry fuel.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgInlineStyleDeclarations

abbrev Str := List Char

def isCustom (n : Str) : Bool := decide (2 < n.length) && n.take 2 == "--".toList

def trimWs (s : Str) : Str := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

/-! ## Comments and trimming (L261-L308, L409-L439) -/

/-- `TrySkipStyleComment`: text after the closing `*/`, if any. -/
def skipComment : Str → Option Str
  | '*' :: '/' :: r => some r
  | _ :: r => skipComment r
  | [] => none

theorem skip_comment_examples : skipComment "x*/y".toList = some "y".toList ∧ skipComment "x*".toList = none := by decide

/-- `SkipIgnorableStyleContent`: whitespace, semicolons and comments; `none` for an unterminated comment. -/
def skipIgnorable : Nat → Str → Option Str
  | 0, s => some s
  | _ + 1, [] => some []
  | f + 1, c :: cs =>
    if c.isWhitespace || c = ';' then skipIgnorable f cs
    else match c, cs with
      | '/', '*' :: r => (skipComment r).bind (skipIgnorable f)
      | _, _ => some (c :: cs)

theorem skip_ignorable_examples :
    skipIgnorable 20 " ;/*c*/ fill".toList = some "fill".toList ∧ skipIgnorable 20 " /* x".toList = none := by decide

/-- `TryTrimSegment`: `none` when the segment is empty or blank. -/
def trimSegment (s : Str) : Option Str := let t := trimWs s; if t.isEmpty then none else some t

theorem trim_segment_examples : trimSegment "  a b ".toList = some "a b".toList ∧ trimSegment "  ".toList = none := by decide

/-! ## Declaration boundaries (L125-L259) -/

/-- Shared scanner: split at the first top-level `stop` character (outside quotes, parentheses
    and comments). `atEnd` says whether reaching the end is a successful split. -/
def scan (stop : Char) (atEnd : Bool) : Nat → Str → Option Char → Bool → Nat → Str → Option (Str × Str)
  | 0, _, _, _, _, _ => none
  | _ + 1, [], q, _, d, acc => if atEnd && q.isNone && d = 0 then some (acc, []) else none
  | f + 1, c :: cs, some q, esc, d, acc =>
    if esc then scan stop atEnd f cs (some q) false d (acc ++ [c])
    else if c = '\\' then scan stop atEnd f cs (some q) true d (acc ++ [c])
    else scan stop atEnd f cs (if c = q then none else some q) false d (acc ++ [c])
  | f + 1, c :: cs, none, esc, d, acc =>
    match c, cs with
    | '/', '*' :: r =>
      match skipComment r with
      | none => none
      | some r' => scan stop atEnd f r' none esc d (acc ++ ['/', '*'] ++ r.take (r.length - r'.length))
    | _, _ =>
      if c = '\'' ∨ c = '"' then scan stop atEnd f cs (some c) esc d (acc ++ [c])
      else if c = '(' then scan stop atEnd f cs none esc (d + 1) (acc ++ [c])
      else if c = ')' then scan stop atEnd f cs none esc (d - 1) (acc ++ [c])
      else if c = stop ∧ d = 0 then some (acc, cs)
      else scan stop atEnd f cs none esc d (acc ++ [c])

/-- `TryFindInlineDeclarationEnd`: `(declaration, rest)` at the first top-level `;`. -/
def findEnd (s : Str) : Option (Str × Str) := scan ';' true (s.length + 1) s none false 0 []

theorem find_end_examples :
    findEnd "fill:url('a;b');x".toList = some ("fill:url('a;b')".toList, "x".toList) ∧
    findEnd "fill:f(a;b)".toList = some ("fill:f(a;b)".toList, []) ∧ findEnd "a:'x".toList = none := by decide

/-- `TryFindInlineDeclarationSeparator`: the first top-level `:`. -/
def separator (s : Str) : Option (Str × Str) := scan ':' false (s.length + 1) s none false 0 []

theorem separator_examples :
    separator "fill: red".toList = some ("fill".toList, " red".toList) ∧ separator "fill red".toList = none ∧
    separator "a/*:*/b:c".toList = some ("a/*:*/b".toList, "c".toList) := by decide

/-! ## Normalisation (L310-L407) -/

/-- Remove comments outside quotes (`none` for an unterminated comment). -/
def stripComments : Nat → Str → Option Char → Option Str
  | 0, s, _ => some s
  | _ + 1, [], _ => some []
  | f + 1, c :: cs, some q => (stripComments f cs (if c = q then none else some q)).map (c :: ·)
  | f + 1, c :: cs, none =>
    match c, cs with
    | '/', '*' :: r => (skipComment r).bind fun r' => stripComments f r' none
    | _, _ => (stripComments f cs (if c = '\'' ∨ c = '"' then some c else none)).map (c :: ·)

/-- `NormalizeInlineDeclarationSegment`: an unterminated comment keeps the raw trimmed text. -/
def normalizeSegment (s : Str) : Str :=
  match trimSegment s with
  | none => []
  | some t => match stripComments (t.length + 1) t none with
    | some r => trimWs r
    | none => t

theorem normalize_segment_examples :
    normalizeSegment " /*x*/ red ".toList = "red".toList ∧ normalizeSegment "'/*k*/'".toList = "'/*k*/'".toList ∧
    normalizeSegment "red /*".toList = "red /*".toList := by decide

def asciiLower (c : Char) : Char := if 'A' ≤ c ∧ c ≤ 'Z' then Char.ofNat (c.toNat + 32) else c

/-- `NormalizeInlineDeclarationName`: ASCII lower case except custom properties. -/
def normalizeName (s : Str) : Str := let n := normalizeSegment s; if isCustom n then n else n.map asciiLower

theorem normalize_name_examples : normalizeName " FILL ".toList = "fill".toList ∧ normalizeName "--Main".toList = "--Main".toList := by
  decide

/-! ## Reading and applying (L16-L123) -/

/-- `TryReadInlineDeclaration`: `(name, value, rest)`; a missing colon or empty name fails. -/
def readDecl (s : Str) : Option (Str × Str × Str) :=
  match findEnd s with
  | none => none
  | some (d, rest) =>
    match separator d with
    | none => none
    | some (n, v) => let name := normalizeName n; if name.isEmpty then none else some (name, normalizeSegment v, rest)

theorem read_decl_example : readDecl "Fill : red ; x".toList = some ("fill".toList, "red".toList, " x".toList) := by decide

/-- `TryApplyInlineDeclarations`: the fast path; `none` means "fall back to the CSS parser". -/
def fastPath : Nat → Str → Option (List (Str × Str))
  | 0, _ => some []
  | f + 1, s =>
    match skipIgnorable (s.length + 1) s with
    | none => none
    | some [] => some []
    | some s' => match readDecl s' with
      | none => none
      | some (n, v, rest) => (fastPath f rest).map fun ds => if v.isEmpty && !isCustom n then ds else (n, v) :: ds

def declarations (s : Str) : Option (List (Str × Str)) := fastPath (s.length + 1) s

theorem declarations_examples :
    declarations "fill:red; STROKE : Blue;".toList = some [("fill".toList, "red".toList), ("stroke".toList, "Blue".toList)] ∧
    declarations "fill:;--x:;".toList = some [("--x".toList, [])] ∧ declarations "fill".toList = none := by decide

/-- `ApplyDeclaration`: custom properties are stored as such; invalid paint or declarations are
    dropped; the rest is added at the (priority-adjusted) specificity. -/
inductive Applied where
  | customProperty | ignored | added
  deriving DecidableEq

def applyDeclaration (name : Str) (invalidPaint invalidDecl : Bool) : Applied :=
  if isCustom name then .customProperty else if invalidPaint || invalidDecl then .ignored else .added

theorem apply_declaration_examples (a b : Bool) :
    applyDeclaration "--c".toList a b = .customProperty ∧ applyDeclaration "fill".toList true b = .ignored := by
  cases a <;> cases b <;> decide

/-- `ApplyStyles`: the CSS parser runs only when the fast path fails. -/
def applyStyles (fast : Option (List (Str × Str))) (parsed : List (Str × Str)) : List (Str × Str) := fast.getD parsed

theorem apply_styles_fallback (p : List (Str × Str)) : applyStyles none p = p := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgInlineStyleAttributeParser"
  let f := "src/Svg.Custom/Compatibility/SvgInlineStyleAttributeParser.cs"
  let r := ["styling.StyleAttribute"]
  [ ⟨``apply_styles_fallback, .impl, s, f, "L16-L40", r, "The CSS parser is the fallback."⟩,
    ⟨``declarations_examples, .impl, s, f, "L42-L75", r, "The fast path splits declarations."⟩,
    ⟨``apply_declaration_examples, .impl, s, f, "L77-L98", r, "Custom and invalid declarations."⟩,
    ⟨``read_decl_example, .impl, s, f, "L100-L123", r, "A declaration is name: value."⟩,
    ⟨``find_end_examples, .impl, s, f, "L125-L194", r, "Semicolons in quotes or parentheses do not split."⟩,
    ⟨``separator_examples, .impl, s, f, "L196-L259", r, "The first top-level colon separates."⟩,
    ⟨``skip_ignorable_examples, .impl, s, f, "L261-L287", r, "Whitespace, semicolons and comments."⟩,
    ⟨``skip_comment_examples, .impl, s, f, "L294-L308", r, "Comments end at */."⟩,
    ⟨``normalize_segment_examples, .impl, s, f, "L310-L373", r, "Comments are removed outside quotes."⟩,
    ⟨``normalize_name_examples, .impl, s, f, "L375-L407", ["styling.CaseSensitivity"], "Names are lower-cased."⟩,
    ⟨``trim_segment_examples, .impl, s, f, "L409-L439", r, "Blank segments are empty."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgInlineStyleDeclarations
