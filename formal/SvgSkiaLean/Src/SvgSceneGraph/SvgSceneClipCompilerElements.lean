import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs — polygon/path shapes and clip children

  `TryCreatePolygonClipPath` (optional fill rule, at least three points), `TryCreatePathClipPath`
  and `TryConsumePathFillRule`, the token helpers (`IndexOfAtKeyword`, `SplitShapeTokens`,
  `TryGetFirstToken`), `TryResolvePosition` / `TryResolveLength`, `HasClipGeometry`,
  `PopulateClipChildren`, `PopulateVisualClip`, `AddVisualPathClip`, `PopulateUseClip`,
  `ApplyUseClipTransform`, `AddTextClip`, `PopulateNestedClipPath` and `GetSvgClipRule` (with
  `ToFillRule`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerElements

/-- `TryCreatePolygonClipPath`: `evenodd,` / `nonzero,` prefix, then comma-separated points. -/
def polygon (evenOdd : Option Bool) (points : List (Option (Rat × Rat))) : Option (Bool × List (Rat × Rat)) :=
  match points.filterMap id, points.all Option.isSome with
  | ps, true => if 3 ≤ ps.length then some (evenOdd.getD false, ps) else none
  | _, false => none

theorem polygon_two_points (a b : Rat × Rat) (r : Option Bool) : polygon r [some a, some b] = none := by simp [polygon]

theorem polygon_bad_point (a b : Rat × Rat) (r : Option Bool) : polygon r [some a, none, some b] = none := by simp [polygon]

theorem polygon_evenodd (a b c : Rat × Rat) : polygon (some true) [some a, some b, some c] = some (true, [a, b, c]) := by
  simp [polygon]

/-- `TryConsumePathFillRule`: a keyword followed by optional spaces and a comma. -/
def consumeRule (s : List Char) (kw : List Char) : Option (List Char) :=
  if s.take kw.length = kw then
    match (s.drop kw.length).dropWhile Char.isWhitespace with
    | ',' :: rest => some (rest.dropWhile Char.isWhitespace)
    | _ => none
  else none

theorem consume_rule_vectors : consumeRule "evenodd , 'M0 0'".toList "evenodd".toList = some "'M0 0'".toList ∧
    consumeRule "evenodd M0".toList "evenodd".toList = none := by decide

/-- `TryCreatePathClipPath`: quotes are removed; blank data gives no path. -/
def pathData (s : List Char) : Option (List Char) :=
  let d := match s with
    | q :: rest => if (q = '\'' ∨ q = '"') ∧ rest.getLast? = some q then rest.dropLast else s
    | [] => []
  if d.all Char.isWhitespace then none else some d

theorem path_data_quoted : pathData "'M0 0'".toList = some "M0 0".toList := by decide

theorem path_data_empty : pathData "''".toList = none := by decide

/-- `SplitShapeTokens`: maximal non-whitespace runs. -/
def tokens : List Char → List Char → List (List Char)
  | [], cur => if cur.isEmpty then [] else [cur]
  | c :: cs, cur => if c.isWhitespace then (if cur.isEmpty then [] else [cur]) ++ tokens cs [] else tokens cs (cur ++ [c])

theorem tokens_vector : tokens " 50%  at 1px ".toList [] = ["50%".toList, "at".toList, "1px".toList] := by decide

theorem tokens_no_empty (s : List Char) (cur : List Char) (t : List Char) (h : t ∈ tokens s cur) : t ≠ [] := by
  induction s generalizing cur with
  | nil =>
    simp only [tokens] at h
    split at h
    · simp at h
    · next hne => simp at h; subst h; simpa using hne
  | cons c cs ih =>
    simp only [tokens] at h
    split at h
    · simp only [List.mem_append] at h
      rcases h with h | h
      · split at h
        · simp at h
        · next hne => simp at h; subst h; simpa using hne
      · exact ih [] h
    · exact ih _ h

/-- `IndexOfAtKeyword`: the first `at` token (case-insensitive). -/
def atIndex (ts : List (List Char)) : Option Nat := ts.findIdx? fun t => t.map Char.toLower == "at".toList

theorem at_index_vector : atIndex (tokens "farthest-side AT 1px 2px".toList []) = some 1 := by decide

/-- `TryGetFirstToken`: the first token after a position. -/
def firstToken (s : List Char) : Option (List Char) := (tokens s []).head?

theorem first_token_blank : firstToken "   ".toList = none := by decide

/-- `TryResolvePosition`: exactly two lengths, offset from the reference box origin. -/
inductive Tok where
  | length (v : Rat)
  | keyword

def resolvePosition (left top : Rat) (ts : List Tok) : Option (Rat × Rat) :=
  match ts with
  | [.length x, .length y] => some (left + x, top + y)
  | _ => none

theorem resolve_position_lengths (l t x y : Rat) : resolvePosition l t [.length x, .length y] = some (l + x, t + y) := rfl

/-- DEFECT (to confirm): position keywords such as `center` or `left top` are not lengths, so
    `circle(50% at center)` gives no clip path; one-value positions are rejected too. -/
theorem defect_position_keywords_rejected (l t : Rat) :
    resolvePosition l t [.keyword, .keyword] = none ∧ resolvePosition l t [.length 0] = none := ⟨rfl, rfl⟩

/-- `TryResolveLength`: finite values only. -/
def resolveLength (parsed : Option Rat) (finite : Bool) : Option Rat := if finite then parsed else none

theorem resolve_length_infinite (p : Option Rat) : resolveLength p false = none := rfl

/-- `HasClipGeometry`: any clip in the clip-path chain. -/
inductive CP where
  | mk (clips : Nat) (inner : Option CP)

def hasGeometry : Option CP → Bool
  | none => false
  | some (.mk n inner) => n > 0 || hasGeometry inner

theorem has_geometry_nested : hasGeometry (some (.mk 0 (some (.mk 1 none)))) = true := by simp [hasGeometry]

theorem has_geometry_none : hasGeometry none = false := by simp [hasGeometry]

/-- `PopulateClipChildren`: only drawable visual children that pass conditional processing. -/
def clipChild (visual passes drawable : Bool) : Bool := visual && passes && drawable

theorem clip_child_hidden (v p : Bool) : clipChild v p false = false := by simp [clipChild]

/-- `PopulateVisualClip`: which element kinds contribute clips. -/
inductive Kind where
  | path
  | rect
  | circle
  | ellipse
  | line
  | polyline
  | polygon
  | use
  | text
  | image
  | group

def contributes : Kind → Bool
  | .image => false
  | .group => false
  | _ => true

theorem image_no_clip : contributes .image = false := rfl

theorem group_no_clip : contributes .group = false := rfl

/-- `AddVisualPathClip` / `AddTextClip`: missing (or empty text) paths add nothing. -/
def addClip (clips : List Nat) (path : Option Nat) : List Nat := match path with | some p => clips ++ [p] | none => clips

theorem add_clip_none (cs : List Nat) : addClip cs none = cs := rfl

theorem text_clip_added (cs : List Nat) (p : Nat) : (addClip cs (some p)).length = cs.length + 1 := by simp [addClip]

/-- `PopulateUseClip`: recursive or symbol references and failing conditions add nothing. -/
def useClip (recursive isSymbol passes : Bool) (target : Option Nat) : Option Nat :=
  if recursive || isSymbol || !passes then none else target

theorem use_clip_symbol (r p : Bool) (t : Option Nat) : useClip r true p t = none := by cases r <;> rfl

/-- `ApplyUseClipTransform`: only the clips added for the `use` are transformed. -/
def applyFrom (start : Nat) (f : Nat → Nat) (cs : List Nat) : List Nat := cs.take start ++ (cs.drop start).map f

theorem apply_from_keeps_prefix (s : Nat) (f : Nat → Nat) (cs : List Nat) : (applyFrom s f cs).take s = cs.take s := by
  simp [applyFrom, List.take_append, List.take_take]
  omega

/-- `PopulateNestedClipPath`: a reference already followed is not followed again. -/
def nested (visited : List Nat) (ref : Option Nat) : Option Nat :=
  match ref with
  | some r => if r ∈ visited then none else some r
  | none => none

theorem nested_cycle (v : List Nat) (r : Nat) (h : r ∈ v) : nested v (some r) = none := by simp [nested, h]

/-- `GetSvgClipRule` / `ToFillRule`. -/
inductive Rule where
  | nonzero
  | evenodd
  | inherit
  deriving DecidableEq

def clipRuleAttr (s : String) : Option Rule :=
  match s with
  | "nonzero" => some .nonzero
  | "evenodd" => some .evenodd
  | "inherit" => some .inherit
  | _ => none

def fillRule (clipPathRule : Option Rule) (own : Rule) : Rule :=
  match clipPathRule.getD own with
  | .evenodd => .evenodd
  | _ => .nonzero

theorem clip_rule_unknown : clipRuleAttr "EvenOdd" = none := by decide

/-- DEFECT: a `clip-rule` on the `<clipPath>` element overrides the children's own `clip-rule`
    (and `inherit` forces nonzero), although `clip-rule` is an inherited property that a child may
    set itself. -/
theorem defect_clip_path_rule_overrides_child : fillRule (some .nonzero) .evenodd = .nonzero ∧
    fillRule (some .inherit) .evenodd = .nonzero := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneClipCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs"
  let cp := ["masking.EstablishingANewClippingPath"]
  [ ⟨``polygon_two_points, .impl, s, f, "L14-L72", ["property.clip-path"], "Polygon clips need three points."⟩,
    ⟨``polygon_bad_point, .impl, s, f, "L14-L72", ["property.clip-path"], "A malformed point rejects the polygon."⟩,
    ⟨``polygon_evenodd, .impl, s, f, "L14-L72", ["property.clip-rule"], "evenodd selects the even-odd rule."⟩,
    ⟨``path_data_quoted, .impl, s, f, "L74-L99", ["property.clip-path"], "Quoted path data is unquoted."⟩,
    ⟨``path_data_empty, .impl, s, f, "L74-L99", ["property.clip-path"], "Empty path data gives no clip."⟩,
    ⟨``consume_rule_vectors, .impl, s, f, "L115-L144", ["property.clip-rule"], "Fill rule keywords need a comma."⟩,
    ⟨``at_index_vector, .impl, s, f, "L146-L167", [], "The at keyword is found case-insensitively."⟩,
    ⟨``tokens_vector, .impl, s, f, "L169-L196", [], "Shape tokens are whitespace-separated."⟩,
    ⟨``tokens_no_empty, .impl, s, f, "L169-L196", [], "Shape tokens are never empty."⟩,
    ⟨``first_token_blank, .impl, s, f, "L198-L222", [], "Blank remainders have no token."⟩,
    ⟨``resolve_position_lengths, .impl, s, f, "L224-L245", [], "Positions offset from the reference box origin."⟩,
    ⟨``defect_position_keywords_rejected, .impl, s, f, "L224-L245", [], "DEFECT: position keywords and one-value positions are rejected."⟩,
    ⟨``resolve_length_infinite, .impl, s, f, "L247-L267", [], "Non-finite lengths are rejected."⟩,
    ⟨``has_geometry_nested, .impl, s, f, "L269-L283", cp, "Nested clip paths count as geometry."⟩,
    ⟨``has_geometry_none, .impl, s, f, "L269-L283", cp, "No clip path has no geometry."⟩,
    ⟨``clip_child_hidden, .impl, s, f, "L285-L304", cp, "Undrawable children do not clip."⟩,
    ⟨``image_no_clip, .impl, s, f, "L306-L345", cp, "Images do not contribute to clip paths."⟩,
    ⟨``group_no_clip, .impl, s, f, "L306-L345", cp, "Groups do not contribute to clip paths."⟩,
    ⟨``add_clip_none, .impl, s, f, "L347-L371", cp, "Missing shape paths add no clip."⟩,
    ⟨``use_clip_symbol, .impl, s, f, "L373-L418", ["struct.UseElement"], "use of a symbol adds no clip."⟩,
    ⟨``apply_from_keeps_prefix, .impl, s, f, "L429-L441", ["struct.UseElement"], "Only the use clips are transformed."⟩,
    ⟨``text_clip_added, .impl, s, f, "L452-L477", cp, "Text adds one clip path."⟩,
    ⟨``nested_cycle, .impl, s, f, "L479-L501", cp, "Nested clip path cycles stop."⟩,
    ⟨``clip_rule_unknown, .impl, s, f, "L511-L525", ["property.clip-rule"], "clip-rule keywords are case-sensitive."⟩,
    ⟨``defect_clip_path_rule_overrides_child, .impl, s, f, "L511-L525", ["property.clip-rule"], "DEFECT: the clipPath's clip-rule overrides the children's own clip-rule."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerElements
