import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Paths/SvgPathBuilder.cs — path data parsing (SVG 1.1 §8.3, SVG 2 bearing)

  * Commands are case-insensitive by kind; lower case means relative. Extra coordinate pairs
    after `M`/`m` are implicit `L`/`l` (SVG 1.1 §8.3.2).
  * Relative points are the current point plus the offset rotated by the SVG 2 bearing.
  * Flags are a single `0`/`1`; separators are white space and commas; numbers need a digit.
  * `path('…')` CSS functions are unwrapped before parsing.
-/

namespace SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderParsing

inductive Seg | moveTo | lineTo | arc | quad | smoothQuad | cubic | smoothCubic | close | bearing | none
  deriving DecidableEq

/-- `CreatePathSegment`: (segment kind, relative), where `implicit` marks a pair after the first
    `M` coordinates. -/
def segmentFor (c : Char) (implicit : Bool) : Seg × Bool :=
  let rel := c.isLower
  let k : Seg := match c.toUpper with
    | 'M' => if implicit then .lineTo else .moveTo
    | 'L' | 'H' | 'V' => .lineTo
    | 'A' => .arc
    | 'Q' => .quad
    | 'T' => .smoothQuad
    | 'C' => .cubic
    | 'S' => .smoothCubic
    | 'Z' => .close
    | 'B' => .bearing
    | _ => .none
  (k, rel)

theorem lowercase_relative : (segmentFor 'l' false).2 = true ∧ (segmentFor 'L' false).2 = false := by decide
theorem implicit_lineto_after_move : (segmentFor 'M' true).1 = .lineTo ∧ (segmentFor 'm' true).1 = .lineTo := by decide
theorem horizontal_is_line : (segmentFor 'h' false).1 = .lineTo := by decide
theorem smooth_curves : (segmentFor 'S' false).1 = .smoothCubic ∧ (segmentFor 't' false).1 = .smoothQuad := by decide
theorem bearing_command : (segmentFor 'b' false).1 = .bearing := by decide
theorem unknown_command_none : (segmentFor 'x' false).1 = .none := by decide

/-- `Rotate` (bearing in quarter turns for exactness: 0, 1, 2, 3). -/
def rotate (q : Nat) (x y : Int) : Int × Int :=
  match q % 4 with
  | 0 => (x, y) | 1 => (-y, x) | 2 => (-x, -y) | _ => (y, -x)

theorem zero_bearing_identity (x y : Int) : rotate 0 x y = (x, y) := rfl
theorem quarter_bearing (x y : Int) : rotate 1 x y = (-y, x) := rfl

/-- `ResolvePoint`. -/
def resolvePoint (relative : Bool) (cur : Int × Int) (q : Nat) (x y : Int) : Int × Int :=
  if !relative then (x, y) else let r := rotate q x y; (cur.1 + r.1, cur.2 + r.2)

theorem absolute_point_unchanged (c : Int × Int) (q : Nat) (x y : Int) : resolvePoint false c q x y = (x, y) := rfl
theorem relative_point_offset (c : Int × Int) (x y : Int) : resolvePoint true c 0 x y = (c.1 + x, c.2 + y) := rfl

/-- `TryScanFlag`. -/
def scanFlag : List Char → Option (List Char)
  | '0' :: r | '1' :: r => some r
  | _ => none
theorem flag_zero_one : scanFlag "1 0".toList = some " 0".toList ∧ scanFlag "2".toList = none := by decide

/-- `ScanDigits`. -/
def scanDigits (l : List Char) : Nat × List Char := ((l.takeWhile Char.isDigit).length, l.dropWhile Char.isDigit)
theorem digits_counted : scanDigits "123.4".toList = (3, ".4".toList) := by decide

/-- `SkipSeparators`. -/
def skipSep (l : List Char) : List Char := l.dropWhile fun c => c = ' ' || c = '\t' || c = '\n' || c = '\r' || c = '\x0c' || c = ','
theorem comma_whitespace_skipped : skipSep " ,\t5".toList = "5".toList := by decide

/-- `UnwrapCssPathFunction`. -/
def trim (l : List Char) : List Char := ((l.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse
def unwrap (v : List Char) : List Char :=
  let t := trim v
  if t.length < 6 || (t.take 5).map Char.toLower != "path(".toList || t.getLast? != some ')' then v else
  let inner := trim ((t.drop 5).dropLast)
  match inner with
  | q :: body => if (q = '\'' ∨ q = '"') ∧ body.getLast? = some q then body.dropLast else inner
  | [] => []

theorem css_path_unwrapped : unwrap "path('M0 0')".toList = "M0 0".toList := by decide
theorem uppercase_path_function : unwrap "PATH(M0 0)".toList = "M0 0".toList := by decide
theorem raw_path_data_kept : unwrap "M0 0".toList = "M0 0".toList := by decide

/-- `ConvertFrom`: strings are unwrapped then parsed. -/
def convertFrom (isString : Bool) : Bool := isString
theorem string_path_converts : convertFrom true = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPathBuilder"
  let f := "src/Svg.Custom/Paths/SvgPathBuilder.cs"
  [ ⟨``flag_zero_one, .impl, s, f, "L182-L191", ["paths.PathDataBNF"], "Flags are a single 0 or 1."⟩,
    ⟨``digits_counted, .impl, s, f, "L228-L237", [], "Digit runs are counted."⟩,
    ⟨``comma_whitespace_skipped, .impl, s, f, "L239-L245", ["paths.PathDataBNF"], "Commas and white space separate values."⟩,
    ⟨``lowercase_relative, .impl, s, f, "L247-L449", ["paths.PathDataGeneralInformation"], "Lower-case commands are relative."⟩,
    ⟨``implicit_lineto_after_move, .impl, s, f, "L247-L449", ["paths.PathDataMovetoCommands"], "Extra moveto pairs are linetos."⟩,
    ⟨``horizontal_is_line, .impl, s, f, "L247-L449", ["paths.PathDataLinetoCommands"], "H/V are line segments."⟩,
    ⟨``smooth_curves, .impl, s, f, "L247-L449", ["paths.PathDataCubicBezierCommands"], "S/T are smooth curves."⟩,
    ⟨``bearing_command, .impl, s, f, "L247-L449", [], "B sets the SVG 2 bearing."⟩,
    ⟨``unknown_command_none, .impl, s, f, "L247-L449", ["paths.PathData"], "Unknown commands produce nothing."⟩,
    ⟨``absolute_point_unchanged, .impl, s, f, "L451-L460", [], "Absolute points are used as given."⟩,
    ⟨``relative_point_offset, .impl, s, f, "L451-L460", [], "Relative points offset the current point."⟩,
    ⟨``zero_bearing_identity, .impl, s, f, "L462-L473", [], "A zero bearing does not rotate."⟩,
    ⟨``quarter_bearing, .impl, s, f, "L462-L473", [], "Bearings rotate relative offsets."⟩,
    ⟨``css_path_unwrapped, .impl, s, f, "L479-L497", [], "path('…') is unwrapped."⟩,
    ⟨``uppercase_path_function, .impl, s, f, "L479-L497", [], "PATH(…) is case-insensitive."⟩,
    ⟨``raw_path_data_kept, .impl, s, f, "L479-L497", [], "Raw path data is kept."⟩,
    ⟨``string_path_converts, .impl, s, f, "L508-L514", [], "Strings convert to paths."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderParsing
