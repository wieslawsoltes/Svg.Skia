import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — function and argument lexing for CSS colours

  `TryFindCssFunctionEnd` (quote/escape-aware matching parenthesis), `TryGetCssFunctionContent`
  (`name(content)` spanning the whole value, name or alias case-insensitive, non-empty content),
  `SplitTopLevelCssArguments` (split at a separator outside quotes and parentheses),
  `SplitCssColorSpaceTokens` (split at top-level whitespace, `/` is a token of its own).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssLexing

def ws (c : Char) : Bool := c.isWhitespace

def trim (l : List Char) : List Char := ((l.dropWhile ws).reverse.dropWhile ws).reverse

/-- `TryFindCssFunctionEnd` scanning from the opening parenthesis (state: quote, escape, depth).
    Returns the index of the matching `)`. -/
def findEnd : Option Char → Bool → Int → Nat → List Char → Option Nat
  | _, _, _, _, [] => none
  | some q, esc, d, i, c :: cs =>
    if esc then findEnd (some q) false d (i + 1) cs
    else if c = '\\' then findEnd (some q) true d (i + 1) cs
    else if c = q then findEnd none false d (i + 1) cs
    else findEnd (some q) false d (i + 1) cs
  | none, _, d, i, c :: cs =>
    if c = '"' ∨ c = '\'' then findEnd (some c) false d (i + 1) cs
    else if c = '(' then findEnd none false (d + 1) (i + 1) cs
    else if c = ')' then (if d - 1 = 0 then some i else if d - 1 < 0 then none else findEnd none false (d - 1) (i + 1) cs)
    else findEnd none false d (i + 1) cs

theorem find_end_is_close_paren : ∀ (l : List Char) (q : Option Char) (e : Bool) (d : Int) (i j : Nat),
    findEnd q e d i l = some j → i ≤ j ∧ l[j - i]? = some ')' := by
  intro l
  induction l with
  | nil => intro q e d i j h; simp [findEnd] at h
  | cons c cs ih =>
    intro q e d i j h
    have step : ∀ q' e' d', findEnd q' e' d' (i + 1) cs = some j → i ≤ j ∧ (c :: cs)[j - i]? = some ')' := by
      intro q' e' d' h'
      obtain ⟨h1, h2⟩ := ih q' e' d' (i + 1) j h'
      refine ⟨by omega, ?_⟩
      have : j - i = (j - (i + 1)) + 1 := by omega
      rw [this]; simpa using h2
    cases q with
    | some q =>
      simp only [findEnd] at h
      split at h
      · exact step _ _ _ h
      · split at h
        · exact step _ _ _ h
        · split at h <;> exact step _ _ _ h
    | none =>
      simp only [findEnd] at h
      split at h
      · exact step _ _ _ h
      · split at h
        · exact step _ _ _ h
        · split at h
          · rename_i hc
            split at h
            · simp only [Option.some.injEq] at h; subst h; simp [hc]
            · split at h
              · simp at h
              · exact step _ _ _ h
          · exact step _ _ _ h

theorem find_end_vectors :
    findEnd none false 0 0 "(a(b)c)".toList = some 6 ∧
    findEnd none false 0 0 "(a')'b)".toList = some 6 ∧
    findEnd none false 0 0 "(\"\\\")\")".toList = some 6 ∧
    findEnd none false 0 0 "(a".toList = none := by
  decide

/-- `TryGetCssFunctionContent`. -/
def functionContent (s : List Char) (name alias : String) : Option (List Char) :=
  match s.idxOf? '(' with
  | none => none
  | some o =>
    if o = 0 then none
    else match findEnd none false 0 o (s.drop o) with
      | none => none
      | some c =>
        if c + 1 ≠ s.length then none
        else
          let fn := (trim (s.take o)).map Char.toLower
          if fn ≠ name.toList.map Char.toLower ∧ fn ≠ alias.toList.map Char.toLower then none
          else
            let content := trim ((s.drop (o + 1)).take (c - o - 1))
            if content.isEmpty then none else some content

theorem function_content_nonempty (s : List Char) (n a : String) (c : List Char)
    (h : functionContent s n a = some c) : c ≠ [] := by
  simp only [functionContent] at h
  repeat' split at h
  all_goals (try simp only [reduceCtorEq] at h)
  rename_i hne
  simp only [Option.some.injEq] at h
  subst h
  simpa using hne

theorem function_content_vectors :
    functionContent "rgba( 1, 2, 3 )".toList "rgb" "rgba" = some "1, 2, 3".toList ∧
    functionContent "RGB(1 2 3)".toList "rgb" "rgba" = some "1 2 3".toList ∧
    functionContent "rgb(1 2 3) x".toList "rgb" "rgba" = none ∧
    functionContent "hsl()".toList "hsl" "hsla" = none ∧
    functionContent "(1 2 3)".toList "rgb" "rgba" = none := by
  decide

/-- `SplitTopLevelCssArguments`: parts are trimmed; the last part is always emitted. -/
def splitTop (sep : Char) : Option Char → Nat → List Char → List Char → List (List Char)
  | _, _, cur, [] => [trim cur]
  | some q, d, cur, c :: cs => splitTop sep (if c = q then none else some q) d (cur ++ [c]) cs
  | none, d, cur, c :: cs =>
    if c = '"' ∨ c = '\'' then splitTop sep (some c) d (cur ++ [c]) cs
    else if c = '(' then splitTop sep none (d + 1) (cur ++ [c]) cs
    else if c = ')' ∧ 0 < d then splitTop sep none (d - 1) (cur ++ [c]) cs
    else if c = sep ∧ d = 0 then trim cur :: splitTop sep none d [] cs
    else splitTop sep none d (cur ++ [c]) cs

theorem split_top_nonempty (sep : Char) : ∀ (l : List Char) (q : Option Char) (d : Nat) (cur : List Char),
    splitTop sep q d cur l ≠ [] := by
  intro l
  induction l with
  | nil => intro q d cur; simp [splitTop]
  | cons c cs ih =>
    intro q d cur
    cases q with
    | some q => exact ih _ _ _
    | none =>
      simp only [splitTop]
      repeat' split
      all_goals first | exact ih _ _ _ | simp

theorem split_top_vectors :
    splitTop ',' none 0 [] "1, rgb(1,2), '3,4'".toList = ["1".toList, "rgb(1,2)".toList, "'3,4'".toList] ∧
    splitTop ',' none 0 [] "a".toList = ["a".toList] := by
  decide

/-- `SplitCssColorSpaceTokens`. -/
def splitSpace : Nat → List Char → List Char → List (List Char)
  | _, cur, [] => if cur.isEmpty then [] else [cur]
  | d, cur, c :: cs =>
    let d' := if c = '(' then d + 1 else if c = ')' ∧ 0 < d then d - 1 else d
    if (ws c ∨ c = '/') ∧ d' = 0 then
      (if cur.isEmpty then [] else [cur]) ++ (if c = '/' then ["/".toList] else []) ++ splitSpace d' [] cs
    else splitSpace d' (cur ++ [c]) cs

theorem split_space_tokens_nonempty : ∀ (l : List Char) (d : Nat) (cur : List Char),
    ∀ t ∈ splitSpace d cur l, t ≠ [] := by
  intro l
  induction l with
  | nil =>
    intro d cur t ht
    simp only [splitSpace] at ht
    split at ht
    · simp at ht
    · rename_i h; simp only [List.mem_singleton] at ht; subst ht; simpa using h
  | cons c cs ih =>
    intro d cur t ht
    simp only [splitSpace] at ht
    generalize (if c = '(' then d + 1 else if c = ')' ∧ 0 < d then d - 1 else d) = d' at ht
    split at ht
    · simp only [List.mem_append] at ht
      rcases ht with (ht | ht) | ht
      · split at ht
        · simp at ht
        · rename_i h; simp only [List.mem_singleton] at ht; subst ht; simpa using h
      · split at ht
        · simp only [List.mem_singleton] at ht; subst ht; simp
        · simp at ht
      · exact ih _ _ t ht
    · exact ih _ _ t ht

theorem split_space_vectors :
    splitSpace 0 [] "255 0 0 / 50%".toList = ["255".toList, "0".toList, "0".toList, "/".toList, "50%".toList] ∧
    splitSpace 0 [] "1 2 3/0.5".toList = ["1".toList, "2".toList, "3".toList, "/".toList, "0.5".toList] ∧
    splitSpace 0 [] "calc(1 / 2) 3".toList = ["calc(1 / 2)".toList, "3".toList] := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``find_end_is_close_paren, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L521-L577", [],
      "TryFindCssFunctionEnd reports the index of a closing parenthesis."⟩,
    ⟨``find_end_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L521-L577", [],
      "Nested, quoted and escaped parentheses are skipped; an unclosed function fails."⟩,
    ⟨``function_content_nonempty, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L499-L519", [],
      "TryGetCssFunctionContent only succeeds with non-empty content."⟩,
    ⟨``function_content_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L499-L519", [],
      "name(content) must span the whole value; the name or alias matches case-insensitively."⟩,
    ⟨``split_top_nonempty, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L66-L112", [],
      "SplitTopLevelCssArguments always yields at least one part."⟩,
    ⟨``split_top_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L66-L112", [],
      "Separators inside parentheses or quotes do not split arguments."⟩,
    ⟨``split_space_tokens_nonempty, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L114-L159", [],
      "SplitCssColorSpaceTokens yields no empty token."⟩,
    ⟨``split_space_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L114-L159", [],
      "A top-level slash is its own token; slashes inside calc() are kept."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssLexing
