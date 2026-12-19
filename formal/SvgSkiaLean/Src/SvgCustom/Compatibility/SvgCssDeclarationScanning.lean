import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01/Part02.cs — declaration scanning

  Raw declaration blocks (`name: value; …`) are scanned for custom properties and for SVG 2
  geometry properties (`cx`, `r`, `d`, …) that ExCSS does not model:
  * a declaration ends at a top-level `;` outside strings, parentheses and comments; an
    unterminated string, parenthesis or comment invalidates it;
  * the name/value separator is the first top-level `:`;
  * comments outside strings are removed from names and values, then the text is trimmed.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationScanning

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

/-- `TrySkipDeclarationComment`: comment body through `*/`, or none when unterminated. -/
def closeDecl : List Char → Option (List Char × List Char)
  | '*' :: '/' :: rest => some (['*', '/'], rest)
  | c :: rest => (closeDecl rest).map fun p => (c :: p.1, p.2)
  | [] => none

theorem closed_decl_comment : closeDecl "x*/a".toList = some ("x*/".toList, ['a']) := by decide
theorem unterminated_decl_comment : closeDecl "x*".toList = none := by decide

/-- `TryFindDeclarationEnd`: (valid, declaration text, rest after `;`). -/
def findEnd : Nat → Option Char → Bool → Nat → List Char → List Char → Bool × List Char × List Char
  | 0, _, _, _, acc, l => (false, acc, l)
  | _ + 1, q, _, p, acc, [] => (q.isNone && p == 0, acc, [])
  | n + 1, some q, esc, p, acc, c :: cs =>
    if esc then findEnd n (some q) false p (acc ++ [c]) cs
    else if c = '\\' then findEnd n (some q) true p (acc ++ [c]) cs
    else if c = q then findEnd n none false p (acc ++ [c]) cs
    else findEnd n (some q) false p (acc ++ [c]) cs
  | n + 1, none, _, p, acc, c :: cs =>
    match c, cs with
    | '/', '*' :: rest =>
      match closeDecl rest with
      | none => (false, acc, [])
      | some (body, r) => findEnd n none false p (acc ++ '/' :: '*' :: body) r
    | _, _ =>
      if c = ';' ∧ p = 0 then (true, acc, cs)
      else if c = '\'' ∨ c = '"' then findEnd n (some c) false p (acc ++ [c]) cs
      else if c = '(' then findEnd n none false (p + 1) (acc ++ [c]) cs
      else if c = ')' then findEnd n none false (p - 1) (acc ++ [c]) cs
      else findEnd n none false p (acc ++ [c]) cs

def declEnd (l : List Char) : Bool × List Char × List Char := findEnd (l.length + 1) none false 0 [] l

theorem semicolon_ends_declaration : declEnd "fill:red;x:1".toList = (true, "fill:red".toList, "x:1".toList) := by decide
theorem quoted_semicolon_kept : (declEnd "--a:';';b:1".toList).2.1 = "--a:';'".toList := by decide
theorem paren_semicolon_kept : (declEnd "d:path(M0;0);x".toList).2.1 = "d:path(M0;0)".toList := by decide
theorem unterminated_string_invalid : (declEnd "--a:'x".toList).1 = false := by decide
theorem unclosed_paren_invalid : (declEnd "--a:f(x".toList).1 = false := by decide
theorem unterminated_comment_invalid : (declEnd "r:1/*x".toList).1 = false := by decide
theorem last_declaration_without_semicolon : declEnd "r:1".toList = (true, "r:1".toList, []) := by decide

/-- `TryFindDeclarationSeparator`: text before the first top-level `:`. -/
def findSep : Nat → Option Char → Bool → Nat → List Char → List Char → Option (List Char × List Char)
  | 0, _, _, _, _, _ => none
  | _ + 1, _, _, _, _, [] => none
  | n + 1, some q, esc, p, acc, c :: cs =>
    if esc then findSep n (some q) false p (acc ++ [c]) cs
    else if c = '\\' then findSep n (some q) true p (acc ++ [c]) cs
    else if c = q then findSep n none false p (acc ++ [c]) cs
    else findSep n (some q) false p (acc ++ [c]) cs
  | n + 1, none, _, p, acc, c :: cs =>
    match c, cs with
    | '/', '*' :: rest =>
      match closeDecl rest with
      | none => none
      | some (body, r) => findSep n none false p (acc ++ '/' :: '*' :: body) r
    | _, _ =>
      if c = ':' ∧ p = 0 then some (acc, cs)
      else if c = '\'' ∨ c = '"' then findSep n (some c) false p (acc ++ [c]) cs
      else if c = '(' then findSep n none false (p + 1) (acc ++ [c]) cs
      else if c = ')' then findSep n none false (p - 1) (acc ++ [c]) cs
      else findSep n none false p (acc ++ [c]) cs

def separator (l : List Char) : Option (List Char × List Char) := findSep (l.length + 1) none false 0 [] l

theorem first_colon_separates : separator "a:b:c".toList = some (['a'], "b:c".toList) := by decide
theorem colon_in_comment_skipped : separator "a/*:*/:b".toList = some ("a/*:*/".toList, ['b']) := by decide
theorem no_colon_no_separator : separator "abc".toList = none := by decide

/-- `NormalizeDeclarationSegment` loop: none when a comment is unterminated. -/
def normLoop : Nat → Option Char → Bool → List Char → Option (List Char) → List Char → Option (Option (List Char))
  | 0, _, _, _, b, _ => some b
  | _ + 1, _, _, _, b, [] => some b
  | n + 1, some q, esc, pre, b, c :: cs =>
    let b' := b.map (· ++ [c])
    if esc then normLoop n (some q) false (pre ++ [c]) b' cs
    else if c = '\\' then normLoop n (some q) true (pre ++ [c]) b' cs
    else if c = q then normLoop n none false (pre ++ [c]) b' cs
    else normLoop n (some q) false (pre ++ [c]) b' cs
  | n + 1, none, _, pre, b, c :: cs =>
    match c, cs with
    | '/', '*' :: rest =>
      let b0 := b.getD []
      let b1 := if b0.isEmpty && !pre.isEmpty then pre else b0
      match closeDecl rest with
      | none => none
      | some (body, r) => normLoop n none false (pre ++ '/' :: '*' :: body) (some b1) r
    | _, _ =>
      normLoop n (if c = '\'' ∨ c = '"' then some c else none) false (pre ++ [c]) (b.map (· ++ [c])) cs

def normalize (seg : List Char) : List Char :=
  let t := trim seg
  match normLoop (t.length + 1) none false [] none t with
  | some (some b) => trim b
  | _ => t

theorem trailing_comment_removed : normalize " fill /*x*/ ".toList = "fill".toList := by decide
theorem inner_comment_removed : normalize "a/*x*/b".toList = "ab".toList := by decide
theorem comment_in_string_kept : normalize "'a/*x*/b'".toList = "'a/*x*/b'".toList := by decide
theorem unterminated_comment_raw : normalize " r/*x ".toList = "r/*x".toList := by decide
theorem plain_segment_trimmed : normalize "  20px ".toList = "20px".toList := by decide
theorem adjacent_leading_comments_quirk : normalize "/*1*//*2*/r".toList = "/*1*/r".toList := by decide

/-- `TryTrimDeclarationSegment`: blank segments are rejected. -/
def trimSegment (seg : List Char) : Option (List Char) := let t := trim seg; if t.isEmpty then none else some t

theorem blank_segment_rejected : trimSegment "  \t ".toList = none := by decide
theorem segment_trimmed : trimSegment " a b ".toList = some "a b".toList := by decide

/-- `SkipIgnorableDeclarationContent`: white space, `;` and comments; none on an open comment. -/
def skipIgnorable : Nat → List Char → Option (List Char)
  | 0, l => some l
  | _ + 1, [] => some []
  | n + 1, c :: cs =>
    if c.isWhitespace ∨ c = ';' then skipIgnorable n cs
    else match c, cs with
      | '/', '*' :: rest => match closeDecl rest with
        | none => none
        | some (_, r) => skipIgnorable n r
      | _, _ => some (c :: cs)

theorem ignorable_skipped : skipIgnorable 20 " ;; /*x*/ r:1".toList = some "r:1".toList := by decide
theorem open_comment_stops_scan : skipIgnorable 20 " /*x".toList = none := by decide

/-- `TryReadDeclaration`. -/
def readDecl (l : List Char) : Option (List Char × List Char) × List Char :=
  let (ok, text, rest) := declEnd l
  if !ok then (none, rest) else
  match separator text with
  | none => (none, rest)
  | some (n, v) => let name := normalize n; (if name.isEmpty then none else some (name, normalize v), rest)

theorem declaration_read : (readDecl " r : 20px ;x".toList).1 = some (['r'], "20px".toList) := by decide
theorem nameless_declaration_rejected : (readDecl ":20px;".toList).1 = none := by decide

/-- `IsRawSvgStaticPropertyName` (lower-cased name). -/
def rawNames : List String :=
  ["cx", "cy", "d", "height", "r", "rx", "ry", "transform-box", "transform-origin", "width",
   "x", "x1", "x2", "y", "y1", "y2"]

def isRawName (lowered : String) : Bool := rawNames.contains lowered

theorem geometry_names_raw : isRawName "cx" = true ∧ isRawName "d" = true ∧ isRawName "transform-origin" = true := by
  decide
theorem paint_not_raw : isRawName "fill" = false ∧ isRawName "stroke" = false := by decide
theorem raw_name_count : rawNames.length = 16 := rfl

/-- `CreateCustomPropertyDeclarations` / `CreateRawSvgStaticPropertyDeclarations`. -/
def collect (keep : List Char → Bool) (decls : List (Option (List Char × List Char))) : List (List Char × List Char) :=
  decls.filterMap fun d => d.bind fun p => if keep p.1 then some p else none

def isCustom (n : List Char) : Bool := n.take 2 == ['-', '-']

theorem custom_properties_kept :
    collect isCustom [some ("--a".toList, ['1']), some (['r'], ['2']), none] = [("--a".toList, ['1'])] := by decide
theorem collect_sublist (keep : List Char → Bool) (ds : List (Option (List Char × List Char))) :
    (collect keep ds).length ≤ ds.length := by
  unfold collect; exact List.length_filterMap_le _ _

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs"
  let g := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs"
  [ ⟨``semicolon_ends_declaration, .impl, s, f, "L16-L86", ["styling.StylingWithCSS"], "A top-level ; ends a declaration."⟩,
    ⟨``quoted_semicolon_kept, .impl, s, f, "L16-L86", [], "Semicolons in strings do not end a declaration."⟩,
    ⟨``paren_semicolon_kept, .impl, s, f, "L16-L86", [], "Semicolons in parentheses do not end a declaration."⟩,
    ⟨``unterminated_string_invalid, .impl, s, f, "L16-L86", [], "An unterminated string invalidates the declaration."⟩,
    ⟨``unclosed_paren_invalid, .impl, s, f, "L16-L86", [], "An unclosed parenthesis invalidates the declaration."⟩,
    ⟨``unterminated_comment_invalid, .impl, s, f, "L16-L86", [], "An unterminated comment invalidates the declaration."⟩,
    ⟨``last_declaration_without_semicolon, .impl, s, f, "L16-L86", [], "The last declaration needs no semicolon."⟩,
    ⟨``first_colon_separates, .impl, s, f, "L88-L152", [], "The first top-level colon separates name and value."⟩,
    ⟨``colon_in_comment_skipped, .impl, s, f, "L88-L152", [], "Colons inside comments are skipped."⟩,
    ⟨``no_colon_no_separator, .impl, s, f, "L88-L152", [], "Without a colon there is no declaration."⟩,
    ⟨``ignorable_skipped, .impl, s, f, "L154-L180", [], "White space, semicolons and comments are skipped."⟩,
    ⟨``open_comment_stops_scan, .impl, s, f, "L154-L180", [], "An open comment stops the scan."⟩,
    ⟨``closed_decl_comment, .impl, s, f, "L187-L201", [], "Declaration comments end at */."⟩,
    ⟨``unterminated_decl_comment, .impl, s, f, "L187-L201", [], "Unterminated declaration comments fail."⟩,
    ⟨``trailing_comment_removed, .impl, s, f, "L203-L266", [], "Comments are removed from segments."⟩,
    ⟨``inner_comment_removed, .impl, s, f, "L203-L266", [], "Inner comments are removed without a space."⟩,
    ⟨``comment_in_string_kept, .impl, s, f, "L203-L266", [], "Comment-like text in strings is kept."⟩,
    ⟨``unterminated_comment_raw, .impl, s, f, "L203-L266", [], "Segments with an open comment are kept raw."⟩,
    ⟨``plain_segment_trimmed, .impl, s, f, "L203-L266", [], "Plain segments are trimmed."⟩,
    ⟨``adjacent_leading_comments_quirk, .impl, s, f, "L203-L266", [],
      "Latent quirk: back-to-back leading comments keep the first (ExCSS strips comments earlier, so unreachable)."⟩,
    ⟨``blank_segment_rejected, .impl, s, f, "L268-L303", [], "Blank segments are rejected."⟩,
    ⟨``segment_trimmed, .impl, s, f, "L268-L303", [], "Segments are trimmed on both sides."⟩,
    ⟨``custom_properties_kept, .impl, s, g, "L447-L480", [], "Only custom properties are collected."⟩,
    ⟨``collect_sublist, .memory, s, g, "L482-L515", [], "Collected declarations never outnumber the input."⟩,
    ⟨``geometry_names_raw, .impl, s, g, "L517-L535", ["styling.SVGStylingProperties"], "Geometry properties are raw static properties."⟩,
    ⟨``paint_not_raw, .impl, s, g, "L517-L535", [], "Paint properties are not raw static properties."⟩,
    ⟨``raw_name_count, .impl, s, g, "L517-L535", [], "There are sixteen raw static property names."⟩,
    ⟨``declaration_read, .impl, s, g, "L537-L557", [], "A declaration is read as trimmed name and value."⟩,
    ⟨``nameless_declaration_rejected, .impl, s, g, "L537-L557", [], "Declarations without a name are rejected."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationScanning
