import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `url()` and argument lexing

  `TryConsumeCssUrl` (case-insensitive `url(`, quote-aware scan to `)`, trimmed inner text with one
  pair of matching quotes removed, non-empty and parseable), `TryParseSingleCssUrlFilter` (one `url()`
  and nothing but whitespace after it), `IsOnlyCssWhitespace`, `SplitCssFilterArgs` (split at
  top-level whitespace, parentheses nest). Text is `List Char`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssUrl

def ws (c : Char) : Bool := c.isWhitespace

def trim (l : List Char) : List Char := ((l.dropWhile ws).reverse.dropWhile ws).reverse

def isQuote (c : Char) : Bool := c == '"' || c == '\''

def stripQuotes (t : List Char) : List Char :=
  match t with
  | c :: rest => if isQuote c && rest.getLast? == some c then trim rest.dropLast else t
  | [] => []

/-- The quote-aware scan after `url(`: raw inner text and the rest after `)`. -/
def scanUrl : Option Char → List Char → List Char → Option (List Char × List Char)
  | _, _, [] => none
  | some q, acc, c :: cs => scanUrl (if c = q then none else some q) (acc ++ [c]) cs
  | none, acc, c :: cs =>
    if c = '"' ∨ c = '\'' then scanUrl (some c) (acc ++ [c]) cs
    else if c = ')' then some (acc, cs)
    else scanUrl none (acc ++ [c]) cs

/-- `TryConsumeCssUrl`: `(url text, rest)`; `parse` = `Uri.TryCreate`. -/
def consumeUrl (parse : List Char → Bool) (s : List Char) : Option (List Char × List Char) :=
  let t := s.dropWhile ws
  if (t.take 4).map Char.toLower != "url(".toList then none
  else match scanUrl none [] (t.drop 4) with
    | none => none
    | some (raw, rest) =>
      let inner := stripQuotes (trim raw)
      if inner.isEmpty || !parse inner then none else some (inner, rest)

theorem scan_plain (rest : List Char) : ∀ (body acc : List Char), (∀ c ∈ body, c ≠ ')' ∧ c ≠ '"' ∧ c ≠ '\'') →
    scanUrl none acc (body ++ ')' :: rest) = some (acc ++ body, rest) := by
  intro body
  induction body with
  | nil => intro acc _; simp [scanUrl]
  | cons c cs ih =>
    intro acc h
    have hc := h c List.mem_cons_self
    have hr : ∀ x ∈ cs, x ≠ ')' ∧ x ≠ '"' ∧ x ≠ '\'' := fun x hx => h x (List.mem_cons_of_mem _ hx)
    simp only [List.cons_append, scanUrl, hc.1, hc.2.1, hc.2.2, or_self, ite_false]
    rw [ih _ hr]; simp

/-- `url(body)rest` with a plain body yields the body and leaves `rest` unconsumed. -/
theorem consume_plain_url (parse : List Char → Bool) (b0 : Char) (body rest : List Char)
    (hb : ∀ c ∈ b0 :: body, c ≠ ')' ∧ c ≠ '"' ∧ c ≠ '\'') (ht : trim (b0 :: body) = b0 :: body)
    (hp : parse (b0 :: body) = true) :
    consumeUrl parse ("url(".toList ++ (b0 :: body) ++ ')' :: rest) = some (b0 :: body, rest) := by
  have hq : isQuote b0 = false := by
    have := hb b0 List.mem_cons_self; simp [isQuote, this.2.1, this.2.2]
  have hs := scan_plain rest (b0 :: body) [] hb
  simp only [List.nil_append, List.cons_append] at hs
  have hu : ws 'u' = false := by decide
  simp [consumeUrl, hu, hs, ht, stripQuotes, hq, hp]

/-- Quotes protect `)`; matching quotes are stripped; empty or non-`url(` input is rejected. -/
theorem consume_vectors :
    consumeUrl (fun _ => true) "url(\"a)b\") x".toList = some ("a)b".toList, " x".toList) ∧
    consumeUrl (fun _ => true) "  URL( '#f' )".toList = some ("#f".toList, []) ∧
    consumeUrl (fun _ => true) "url()".toList = none ∧
    consumeUrl (fun _ => true) "uri(#f)".toList = none ∧
    consumeUrl (fun _ => true) "url(#f".toList = none := by
  decide

/-- `IsOnlyCssWhitespace(value, index)` on the suffix from `index`. -/
def onlyWs (l : List Char) : Bool := l.all ws

theorem only_ws_iff_skip_empty (l : List Char) : onlyWs l = true ↔ l.dropWhile ws = [] := by
  induction l with
  | nil => simp [onlyWs]
  | cons c cs ih =>
    simp only [onlyWs, List.all_cons, Bool.and_eq_true, List.dropWhile_cons] at *
    cases h : ws c <;> simp [ih]

/-- `TryParseSingleCssUrlFilter`. -/
def singleUrl (parse : List Char → Bool) (s : List Char) : Option (List Char) :=
  match consumeUrl parse s with
  | some (u, rest) => if onlyWs rest then some u else none
  | none => none

theorem single_url_iff (parse : List Char → Bool) (s u : List Char) :
    singleUrl parse s = some u ↔ ∃ rest, consumeUrl parse s = some (u, rest) ∧ onlyWs rest = true := by
  unfold singleUrl
  split
  · rename_i u' rest h
    constructor
    · intro h'; split at h' <;> simp_all
    · rintro ⟨r, hr, hw⟩; simp_all
  · rename_i h; simp [h]

theorem single_url_vectors :
    singleUrl (fun _ => true) "url(#a)  ".toList = some "#a".toList ∧
    singleUrl (fun _ => true) "url(#a) blur(2px)".toList = none := by
  decide

/-- `SplitCssFilterArgs`: tokens split at whitespace outside parentheses. -/
def splitArgs : Nat → List Char → List Char → List (List Char)
  | _, cur, [] => if cur.isEmpty then [] else [cur]
  | d, cur, c :: cs =>
    let d' := if c = '(' then d + 1 else if c = ')' ∧ 0 < d then d - 1 else d
    if ws c ∧ d' = 0 then (if cur.isEmpty then splitArgs d' [] cs else cur :: splitArgs d' [] cs)
    else splitArgs d' (cur ++ [c]) cs

/-- No token is empty. -/
theorem split_tokens_nonempty : ∀ (l : List Char) (d : Nat) (cur : List Char),
    ∀ t ∈ splitArgs d cur l, t ≠ [] := by
  intro l
  induction l with
  | nil =>
    intro d cur t ht
    simp only [splitArgs] at ht
    split at ht
    · simp at ht
    · rename_i h; simp only [List.mem_singleton] at ht; subst ht; simpa using h
  | cons c cs ih =>
    intro d cur t ht
    simp only [splitArgs] at ht
    generalize (if c = '(' then d + 1 else if c = ')' ∧ 0 < d then d - 1 else d) = d' at ht
    split at ht
    · split at ht
      · exact ih _ _ t ht
      · rename_i h
        rcases List.mem_cons.mp ht with rfl | ht
        · simpa using h
        · exact ih _ _ t ht
    · exact ih _ _ t ht

theorem split_vectors :
    splitArgs 0 [] "2px 3px rgb(0, 0, 0)".toList = ["2px".toList, "3px".toList, "rgb(0, 0, 0)".toList] ∧
    splitArgs 0 [] "  4px\t".toList = ["4px".toList] := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``consume_plain_url, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L447-L505", ["property.filter"],
      "url(body) yields its body and leaves the following text unconsumed."⟩,
    ⟨``consume_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L447-L505", ["property.filter"],
      "Quotes protect parentheses, matching quotes are stripped, url() and unterminated urls fail."⟩,
    ⟨``single_url_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L507-L524", ["property.filter"],
      "A single url filter is one consumed url followed only by whitespace."⟩,
    ⟨``single_url_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L507-L524", ["property.filter"],
      "A url followed by another function is not a single url filter."⟩,
    ⟨``only_ws_iff_skip_empty, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L459-L472", [],
      "IsOnlyCssWhitespace holds exactly when skipping whitespace reaches the end."⟩,
    ⟨``split_tokens_nonempty, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L408-L449", [],
      "SplitCssFilterArgs never yields an empty token."⟩,
    ⟨``split_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L408-L449", [],
      "Arguments split at top-level whitespace while parenthesised groups stay whole."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssUrl
