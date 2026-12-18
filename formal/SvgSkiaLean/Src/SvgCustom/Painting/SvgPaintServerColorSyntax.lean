import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgPaintServerFactory.cs — CSS colour function syntax

  The paint parser accepts CSS colour functions (`rgb()`/`rgba()`, `hsl()`/`hsla()`, `hwb()`) in
  `fill`/`stroke`/`stop-color` values (SVG 1.1 §11.2 paint, §4.2 `<color>`, extended by CSS
  Color 4 syntax). A function ends at the matching `)` outside quotes (with `\` escapes);
  arguments split at top-level commas (legacy syntax, 3 or 4 parts and no `/`) or at
  whitespace with an optional single `/ alpha` after exactly three components.

  Strings are character lists; examples are evaluated by `decide`.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorSyntax

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

def trim (s : Str) : Str := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

/-! ## TryFindCssFunctionEnd (L445-L501) -/

/-- Scan from the opening parenthesis; `q` is the open quote, `esc` a pending escape. -/
def findEndAux : Str → Nat → Option Char → Bool → Int → Option Nat
  | [], _, _, _, _ => none
  | c :: cs, i, some q, esc, d =>
    if esc then findEndAux cs (i + 1) (some q) false d
    else if c = '\\' then findEndAux cs (i + 1) (some q) true d
    else if c = q then findEndAux cs (i + 1) none false d
    else findEndAux cs (i + 1) (some q) false d
  | c :: cs, i, none, esc, d =>
    if c = '"' ∨ c = '\'' then findEndAux cs (i + 1) (some c) false d
    else if c = '(' then findEndAux cs (i + 1) none esc (d + 1)
    else if c = ')' then (if d - 1 = 0 then some i else if d - 1 < 0 then none else findEndAux cs (i + 1) none esc (d - 1))
    else findEndAux cs (i + 1) none esc d

def findFunctionEnd (s : Str) (o : Nat) : Option Nat := findEndAux (s.drop o) o none false 0

theorem function_end_examples :
    findFunctionEnd "f(a(b)c)".toList 1 = some 7 ∧ findFunctionEnd "f(\")\")".toList 1 = some 5 ∧
    findFunctionEnd "f(a".toList 1 = none := by decide

/-! ## TryGetCssFunctionContent (L418-L443) and IsFunctionAt (L282-L292) -/

def functionContent (s name : Str) : Option Str :=
  match s.idxOf? '(' with
  | none => none
  | some 0 => none
  | some o =>
    match findFunctionEnd s o with
    | some e =>
      if e + 1 ≠ s.length then none
      else if lower (trim (s.take o)) != lower name then none
      else
        let c := trim ((s.drop (o + 1)).take (e - o - 1))
        if c.isEmpty then none else some c
    | none => none

def functionContentAlias (s name alias : Str) : Option Str :=
  match functionContent s name with
  | some c => some c
  | none => functionContent s alias

theorem function_content_examples :
    functionContent "RGB( 1, 2, 3 )".toList "rgb".toList = some "1, 2, 3".toList ∧
    functionContent "rgb()".toList "rgb".toList = none ∧
    functionContent "rgb(1) x".toList "rgb".toList = none := by decide

theorem function_content_alias_example :
    functionContentAlias "rgba(1 2 3)".toList "rgb".toList "rgba".toList = some "1 2 3".toList := by decide

def isFunctionAt (s : Str) (i : Nat) (name : Str) : Bool :=
  if i + name.length ≥ s.length then false
  else lower ((s.drop i).take name.length) == lower name && s[i + name.length]? == some '('

theorem is_function_at_examples :
    isFunctionAt "red icc-color(x)".toList 4 "icc-color".toList = true ∧
    isFunctionAt "icc-color".toList 0 "icc-color".toList = false := by decide

/-! ## SplitTopLevelCssArguments (L566-L612), ContainsTopLevelSolidus (L661-L703) -/

def splitAux (sep : Char) : Str → Option Char → Nat → Str → List Str → List Str
  | [], _, _, cur, acc => acc ++ [trim cur]
  | c :: cs, some q, d, cur, acc =>
    splitAux sep cs (if c = q then none else some q) d (cur ++ [c]) acc
  | c :: cs, none, d, cur, acc =>
    if c = '"' ∨ c = '\'' then splitAux sep cs (some c) d (cur ++ [c]) acc
    else if c = '(' then splitAux sep cs none (d + 1) (cur ++ [c]) acc
    else if c = ')' ∧ 0 < d then splitAux sep cs none (d - 1) (cur ++ [c]) acc
    else if c = sep ∧ d = 0 then splitAux sep cs none d [] (acc ++ [trim cur])
    else splitAux sep cs none d (cur ++ [c]) acc

def splitTopLevel (s : Str) (sep : Char) : List Str := splitAux sep s none 0 [] []

theorem split_top_level_examples :
    splitTopLevel "1, f(2,3), '4,5'".toList ',' = ["1".toList, "f(2,3)".toList, "'4,5'".toList] ∧
    splitTopLevel "".toList ',' = [[]] := by decide

def solidusAux : Str → Option Char → Nat → Bool
  | [], _, _ => false
  | c :: cs, some q, d => solidusAux cs (if c = q then none else some q) d
  | c :: cs, none, d =>
    if c = '"' ∨ c = '\'' then solidusAux cs (some c) d
    else if c = '(' then solidusAux cs none (d + 1)
    else if c = ')' ∧ 0 < d then solidusAux cs none (d - 1)
    else if c = '/' ∧ d = 0 then true
    else solidusAux cs none d

def containsSolidus (s : Str) : Bool := solidusAux s none 0

theorem solidus_examples :
    containsSolidus "0 / 1".toList = true ∧ containsSolidus "calc(1/2)".toList = false ∧
    containsSolidus "'/'".toList = false := by decide

/-! ## SplitCssColorSpaceTokens (L614-L659) -/

def spaceAux : Str → Nat → Str → List Str → List Str
  | [], _, cur, acc => if cur.isEmpty then acc else acc ++ [cur]
  | c :: cs, d, cur, acc =>
    let d' := if c = '(' then d + 1 else if c = ')' ∧ 0 < d then d - 1 else d
    if (c.isWhitespace ∨ c = '/') ∧ d' = 0 then
      let acc := if cur.isEmpty then acc else acc ++ [cur]
      spaceAux cs d' [] (if c = '/' then acc ++ ["/".toList] else acc)
    else spaceAux cs d' (cur ++ [c]) acc

def spaceTokens (s : Str) : List Str := spaceAux s 0 [] []

theorem space_tokens_examples :
    spaceTokens "255 0  0/50%".toList = ["255".toList, "0".toList, "0".toList, "/".toList, "50%".toList] ∧
    spaceTokens "calc(1 + 2) 3".toList = ["calc(1 + 2)".toList, "3".toList] := by decide

/-! ## TrySplitCssColorComponents (L503-L557) -/

def splitComponents (s : Str) (allowComma : Bool) : Option (List Str × Option Str) :=
  let parts := splitTopLevel s ','
  if 1 < parts.length then
    if !allowComma || (parts.length != 3 && parts.length != 4) || parts.any containsSolidus then none
    else some (parts.take 3, parts[3]?)
  else
    let toks := spaceTokens s
    if toks.contains "/".toList then
      if toks.idxOf "/".toList = 3 && toks.length = 5 then some (toks.take 3, toks[4]?) else none
    else if toks.length = 3 then some (toks, none) else none

theorem split_components_examples :
    splitComponents "255 0 0 / 50%".toList false = some (["255".toList, "0".toList, "0".toList], some "50%".toList) ∧
    splitComponents "1, 2, 3, 0.5".toList true = some (["1".toList, "2".toList, "3".toList], some "0.5".toList) ∧
    splitComponents "1, 2, 3".toList false = none ∧ splitComponents "1, 2 / 3, 4".toList true = none ∧
    splitComponents "1 2 / 3 4".toList true = none ∧ splitComponents "1 2".toList true = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPaintServerFactory"
  let f := "src/Svg.Custom/Painting/SvgPaintServerFactory.cs"
  [ ⟨``is_function_at_examples, .impl, s, f, "L282-L292", ["types.BasicDataTypes"], "A function name needs its parenthesis."⟩,
    ⟨``function_content_examples, .impl, s, f, "L418-L437", ["types.BasicDataTypes"], "Function content is trimmed and non-empty."⟩,
    ⟨``function_content_alias_example, .impl, s, f, "L439-L443", ["types.BasicDataTypes"], "Aliases are tried second."⟩,
    ⟨``function_end_examples, .impl, s, f, "L445-L501", ["types.BasicDataTypes"], "Quoted parentheses are skipped."⟩,
    ⟨``split_components_examples, .impl, s, f, "L503-L557", ["types.BasicDataTypes"], "Legacy and modern component syntax."⟩,
    ⟨``split_top_level_examples, .impl, s, f, "L566-L612", ["types.BasicDataTypes"], "Only top-level separators split."⟩,
    ⟨``space_tokens_examples, .impl, s, f, "L614-L659", ["types.BasicDataTypes"], "Whitespace and slash tokens."⟩,
    ⟨``solidus_examples, .impl, s, f, "L661-L703", ["types.BasicDataTypes"], "Only top-level slashes count."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorSyntax
