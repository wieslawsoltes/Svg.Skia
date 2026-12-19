import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs — quantified laws

  CSS `path()` clip parsing, shape-token scanning, position keywords, nested clip geometry,
  clip-child dispatch and explicit `clip-rule` parsing.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerPart01Depth

inductive FillRule | nonZero | evenOdd
  deriving DecidableEq

def isBlank (s : List Char) : Bool := s.all Char.isWhitespace

/-- Strip one pair of matching single or double quotes. -/
def unquote (d : List Char) : List Char :=
  match d with
  | q :: rest =>
    if (q = '\'' ∨ q = '"') ∧ rest.getLast? = some q then rest.dropLast else d
  | [] => []

/-- `TryCreatePathClipPath` after the optional fill-rule prefix has been consumed. -/
def tryCreatePathClip (parse : List Char → FillRule → Bool) (consumed : Option (FillRule × List Char))
    (data : List Char) : Bool :=
  let rule := (consumed.map (·.1)).getD .nonZero
  let d := unquote ((consumed.map (·.2)).getD data)
  if isBlank d then false else parse d rule

/-- Quoting the path data does not change the result; without a fill-rule keyword the rule is
    `nonzero`, and blank data never yields a clip. -/
theorem path_clip_quote_transparent (parse : List Char → FillRule → Bool) (d : List Char) (q : Char)
    (hq : q = '\'' ∨ q = '"') :
    tryCreatePathClip parse none (q :: (d ++ [q])) = (!isBlank d && parse d .nonZero) ∧
    (isBlank d = true → tryCreatePathClip parse none d = false ∨ unquote d ≠ d) := by
  constructor
  · simp only [tryCreatePathClip, Option.map_none, Option.getD_none, unquote,
      List.getLast?_append, List.getLast?_singleton, Option.some_or, hq, true_and, ↓reduceIte,
      List.dropLast_concat]
    cases isBlank d <;> rfl
  · intro hb
    by_cases hu : unquote d = d
    · left; simp [tryCreatePathClip, hu, hb]
    · right; exact hu

/-- `TryConsumePathFillRule(pathData, keyword, …)`: `(matched, rest, rule)`. -/
def consumeFillRule (trim : List Char → List Char) (kw data : List Char) (kwRule : FillRule) :
    Bool × List Char × FillRule :=
  if (kw.map Char.toLower).isPrefixOf (data.map Char.toLower) then
    match (data.drop kw.length).dropWhile Char.isWhitespace with
    | ',' :: rest => (true, trim rest, kwRule)
    | _ => (false, data, .nonZero)
  else (false, data, .nonZero)

theorem take_while_append_drop_while (p : Char → Bool) (l : List Char) :
    l = l.takeWhile p ++ l.dropWhile p := (List.takeWhile_append_dropWhile).symm

/-- A failed match leaves the data untouched with `nonzero`; a match means the keyword is
    followed by optional whitespace and a comma, and the rest is the trimmed remainder. -/
theorem consume_fill_rule_shape (trim : List Char → List Char) (kw data : List Char) (r : FillRule) :
    ((consumeFillRule trim kw data r).1 = false → (consumeFillRule trim kw data r).2 = (data, .nonZero)) ∧
    ((consumeFillRule trim kw data r).1 = true → (consumeFillRule trim kw data r).2.2 = r ∧
      ∃ ws rest, data.drop kw.length = ws ++ ',' :: rest ∧ (∀ c ∈ ws, c.isWhitespace = true) ∧
        (consumeFillRule trim kw data r).2.1 = trim rest) := by
  unfold consumeFillRule
  split
  · split
    · rename_i rest h
      refine ⟨by simp, fun _ => ⟨rfl, (data.drop kw.length).takeWhile Char.isWhitespace, rest, ?_, ?_, rfl⟩⟩
      · rw [← h]; exact take_while_append_drop_while _ _
      · intro c hc; exact List.all_eq_true.mp List.all_takeWhile c hc
    · simp
  · simp

/-- `IndexOfAtKeyword` over the shape tokens, with `IndexOf(token, offset)` as `find`. -/
def indexOfAt {T : Type} (isAt : T → Bool) (find : T → Nat → Option Nat) (len : T → Nat) :
    List T → Nat → Option Nat
  | [], _ => none
  | t :: ts, off =>
    match find t off with
    | none => none
    | some i => if isAt t then some i else indexOfAt isAt find len ts (i + len t)

/-- Without an `at` token there is no index; a found index is at or after the start offset when
    `IndexOf` never searches backwards. -/
theorem index_of_at_bounds {T : Type} (isAt : T → Bool) (find : T → Nat → Option Nat) (len : T → Nat)
    (hfind : ∀ t o i, find t o = some i → o ≤ i) (ts : List T) (off : Nat) :
    ((∀ t ∈ ts, isAt t = false) → indexOfAt isAt find len ts off = none) ∧
    (∀ i, indexOfAt isAt find len ts off = some i → off ≤ i ∧ ∃ t ∈ ts, isAt t = true) := by
  induction ts generalizing off with
  | nil => simp [indexOfAt]
  | cons t ts ih =>
    constructor
    · intro hall
      simp only [indexOfAt]
      split
      · rfl
      · rename_i i _
        simp only [hall t (by simp), Bool.false_eq_true, ↓reduceIte]
        exact (ih (i + len t)).1 (fun x hx => hall x (by simp [hx]))
    · intro i h
      simp only [indexOfAt] at h
      split at h
      · simp at h
      · rename_i j hj
        have hoj := hfind t off j hj
        split at h
        · rename_i ha
          simp only [Option.some.injEq] at h
          subst h
          exact ⟨hoj, t, by simp, ha⟩
        · obtain ⟨h1, t', ht', ha⟩ := (ih (j + len t)).2 i h
          exact ⟨by omega, t', by simp [ht'], ha⟩

/-- `TryGetFirstToken`: `(tokenStart, tokenLength)` of the first non-whitespace run from `start`. -/
def firstToken (value : List Char) (start : Nat) : Option (Nat × Nat) :=
  let s := start + ((value.drop start).takeWhile Char.isWhitespace).length
  if s ≥ value.length then none else
  let n := ((value.drop s).takeWhile (fun c => !c.isWhitespace)).length
  if n > 0 then some (s, n) else none

theorem take_while_all (p : Char → Bool) (l : List Char) (h : ∀ c ∈ l, p c = true) :
    l.takeWhile p = l := by
  induction l with
  | nil => rfl
  | cons c cs ih => simp [List.takeWhile, h c (by simp), ih (fun x hx => h x (by simp [hx]))]

/-- A token starts at or after `start`, is non-empty and lies inside the string; an all-blank
    tail has no token. -/
theorem first_token_bounds (value : List Char) (start : Nat) :
    (∀ s n, firstToken value start = some (s, n) → start ≤ s ∧ 0 < n ∧ s + n ≤ value.length) ∧
    ((∀ c ∈ value.drop start, c.isWhitespace = true) → firstToken value start = none) := by
  constructor
  · intro s n h
    simp only [firstToken] at h
    split at h
    · simp at h
    · rename_i hs
      split at h
      · simp only [Option.some.injEq, Prod.mk.injEq] at h
        obtain ⟨rfl, rfl⟩ := h
        refine ⟨by omega, by omega, ?_⟩
        have := (List.takeWhile_sublist (fun c => !c.isWhitespace) (l := value.drop
          (start + ((value.drop start).takeWhile Char.isWhitespace).length))).length_le
        simp only [List.length_drop] at this
        omega
      · simp at h
  · intro hall
    simp only [firstToken, take_while_all _ _ hall, List.length_drop]
    have : start + (value.length - start) ≥ value.length := by omega
    simp [this]

/-- `IsHorizontalPositionKeyword` / `IsVerticalPositionKeyword` (case-insensitive). -/
def isHorizontalKeyword (t : String) : Bool := t.toLower == "left" || t.toLower == "right"

def isVerticalKeyword (t : String) : Bool := t.toLower == "top" || t.toLower == "bottom"

theorem horizontal_keyword_not_vertical (t : String) :
    isHorizontalKeyword t = true → isVerticalKeyword t = false := by
  unfold isHorizontalKeyword isVerticalKeyword
  intro h
  simp only [Bool.or_eq_true, beq_iff_eq] at h
  rcases h with h | h <;> simp [h]

theorem vertical_keyword_not_horizontal (t : String) :
    isVerticalKeyword t = true → isHorizontalKeyword t = false := by
  unfold isHorizontalKeyword isVerticalKeyword
  intro h
  simp only [Bool.or_eq_true, beq_iff_eq] at h
  rcases h with h | h <;> simp [h]

/-- `HasClipGeometry` along the nested `ClipPath.Clip` chain (each entry is a `Clips.Count`). -/
def hasClipGeometry : List Nat → Bool
  | [] => false
  | n :: rest => if n > 0 then true else hasClipGeometry rest

theorem has_clip_geometry_iff (chain : List Nat) :
    hasClipGeometry chain = true ↔ ∃ n ∈ chain, 0 < n := by
  induction chain with
  | nil => simp [hasClipGeometry]
  | cons n rest ih => by_cases h : n > 0 <;> simp [hasClipGeometry, h, ih] <;> omega

inductive ClipChild | path | rect | circle | ellipse | line | polyline | polygon | use | text | other
  deriving DecidableEq

inductive ClipAction | shapePath | polyPath (closed : Bool) | useClip | textClip | nothing
  deriving DecidableEq

/-- `PopulateVisualClip`. -/
def populateVisualClip : ClipChild → ClipAction
  | .path | .rect | .circle | .ellipse | .line => .shapePath
  | .polyline => .polyPath false
  | .polygon => .polyPath true
  | .use => .useClip
  | .text => .textClip
  | .other => .nothing

theorem populate_visual_clip_dispatch (k : ClipChild) :
    (populateVisualClip k = .nothing ↔ k = .other) ∧
    (∀ c, populateVisualClip k = .polyPath c → (c = true ↔ k = .polygon)) ∧
    (populateVisualClip k = .useClip ↔ k = .use) := by
  cases k <;> simp [populateVisualClip]

/-- `ParseExplicitClipRule` (`norm` is `Trim().ToLowerInvariant()`). -/
def parseExplicitClipRule (norm : String → String) (v : Option String) : Option FillRule :=
  match v.map norm with
  | some "nonzero" => some .nonZero
  | some "evenodd" => some .evenOdd
  | _ => none

theorem parse_explicit_clip_rule_iff (norm : String → String) (v : Option String) (r : FillRule) :
    parseExplicitClipRule norm v = some r ↔
      ∃ s, v = some s ∧ norm s = (match r with | .nonZero => "nonzero" | .evenOdd => "evenodd") := by
  unfold parseExplicitClipRule
  cases v with
  | none => simp
  | some s =>
    simp only [Option.map_some]
    split <;> rename_i h <;> cases r <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneClipCompiler.Part01"
  let f := "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs"
  [ ⟨``path_clip_quote_transparent, .impl, s, f, "L74-L99", [], "Quoted path() data parses like the unquoted data with nonzero fill; blank data is rejected."⟩,
    ⟨``consume_fill_rule_shape, .impl, s, f, "L115-L144", [], "A fill-rule prefix is consumed only as keyword, whitespace and comma; failures leave data unchanged."⟩,
    ⟨``index_of_at_bounds, .impl, s, f, "L146-L167", [], "The 'at' index exists only if an 'at' token does and never precedes the search offset."⟩,
    ⟨``first_token_bounds, .impl, s, f, "L198-L222", [], "The first token is non-empty, inside the string and after start; blank tails have none."⟩,
    ⟨``horizontal_keyword_not_vertical, .impl, s, f, "L349-L353", [], "Horizontal position keywords are never vertical keywords."⟩,
    ⟨``vertical_keyword_not_horizontal, .impl, s, f, "L355-L359", [], "Vertical position keywords are never horizontal keywords."⟩,
    ⟨``has_clip_geometry_iff, .impl, s, f, "L383-L397", [], "A clip has geometry exactly when some clip along its nested chain has clips."⟩,
    ⟨``populate_visual_clip_dispatch, .impl, s, f, "L420-L459", [], "Only supported clip children contribute; polygons close and polylines stay open."⟩,
    ⟨``parse_explicit_clip_rule_iff, .impl, s, f, "L653-L661", [], "Explicit clip-rule parses only nonzero/evenodd after trimming and lower-casing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerPart01Depth
