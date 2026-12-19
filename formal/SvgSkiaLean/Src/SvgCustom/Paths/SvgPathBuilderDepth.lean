import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Paths/SvgPathBuilder.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderDepth

/-- `TryScanFlag`: arc flags are a single `0` or `1`. -/
def scanFlag : List Char → Option (List Char)
  | c :: r => if c = '0' ∨ c = '1' then some r else none
  | [] => none

theorem scan_flag_spec (c : Char) (r : List Char) : (scanFlag (c :: r)).isSome ↔ c = '0' ∨ c = '1' := by
  by_cases h : c = '0' ∨ c = '1' <;> simp [scanFlag, h]

/-- `SkipSeparators`. -/
def isSep (c : Char) : Bool := c = ' ' || c = '\t' || c = '\n' || c = '\r' || c = '\x0C' || c = ','

theorem skip_separators_spec (l : List Char) :
    l.dropWhile isSep <:+ l ∧ ∀ c, (l.dropWhile isSep).head? = some c → isSep c = false := by
  refine ⟨List.dropWhile_suffix _, ?_⟩
  induction l with
  | nil => simp
  | cons x r ih =>
    intro c hc
    by_cases hx : isSep x = true
    · simp only [List.dropWhile, hx] at hc; exact ih c hc
    · simp only [List.dropWhile, hx] at hc; simp at hc; subst hc; simpa using hx

/-- `CreatePathSegment` for `M`: the first pair is a moveto, extra pairs are implicit linetos. -/
inductive Seg | move (x y : Rat) | line (x y : Rat) deriving DecidableEq

def moveSegments : List (Rat × Rat) → List Seg
  | [] => []
  | (x, y) :: r => .move x y :: r.map fun p => .line p.1 p.2

theorem move_segments_spec (pairs : List (Rat × Rat)) :
    (moveSegments pairs).length = pairs.length ∧
    ∀ s ∈ (moveSegments pairs).drop 1, ∃ x y, s = .line x y := by
  cases pairs with
  | nil => simp [moveSegments]
  | cons p r =>
    obtain ⟨x, y⟩ := p
    refine ⟨by simp [moveSegments], ?_⟩
    intro s hs; simp [moveSegments] at hs
    obtain ⟨a, b, _, rfl⟩ := hs; exact ⟨a, b, rfl⟩

/-- Relative linetos advance the current point by each delta. -/
def relLines (cur : Rat × Rat) : List (Rat × Rat) → Rat × Rat
  | [] => cur
  | (dx, dy) :: r => relLines (cur.1 + dx, cur.2 + dy) r

theorem rel_lines_sum (cur : Rat × Rat) (ds : List (Rat × Rat)) :
    relLines cur ds = (cur.1 + (ds.map Prod.fst).sum, cur.2 + (ds.map Prod.snd).sum) := by
  induction ds generalizing cur with
  | nil =>
    simp only [relLines, List.map_nil, List.sum_nil]
    obtain ⟨a, b⟩ := cur
    simp only [Prod.mk.injEq]
    constructor <;> grind
  | cons d r ih =>
    obtain ⟨dx, dy⟩ := d
    simp only [relLines, ih, List.map_cons, List.sum_cons, Prod.mk.injEq]
    constructor <;> grind

/-- `Z` returns to the figure start. -/
structure Ctx where
  current : Rat × Rat
  figureStart : Rat × Rat

def closePath (c : Ctx) : Ctx := { c with current := c.figureStart }

theorem close_path_spec (c : Ctx) : (closePath c).current = c.figureStart ∧ closePath (closePath c) = closePath c := by
  simp [closePath]

/-- `UnwrapCssPathFunction`. -/
def unquote : List Char → List Char
  | q :: r => if (q = '"' ∨ q = '\'') ∧ r.getLast? = some q then r.dropLast else q :: r
  | [] => []

def unwrapPath (isPathFn : Bool) (inner value : List Char) : List Char := if isPathFn then unquote inner else value

theorem unwrap_path_spec (x : List Char) (q : Char) (hq : q = '"' ∨ q = '\'') (v : List Char) :
    unwrapPath true (q :: (x ++ [q])) v = x ∧ unwrapPath false x v = v := by
  have hl : (x ++ [q]).getLast? = some q := by simp
  simp [unwrapPath, unquote, hq, hl]

/-- `ConvertFrom`: strings are parsed (after unwrapping `path()`), other values go to the base converter. -/
def convertFrom {P : Type} (value : Option String) (parse : String → P) (base : Unit → Option P) : Option P :=
  match value with
  | some s => some (parse s)
  | none => base ()

theorem convert_from_spec {P : Type} (s : String) (parse : String → P) (base : Unit → Option P) :
    convertFrom (some s) parse base = some (parse s) ∧ convertFrom none parse base = base () := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPathBuilder"
  let f := "src/Svg.Custom/Paths/SvgPathBuilder.cs"
  [ ⟨``scan_flag_spec, .impl, s, f, "L182-L191", [], "Arc flags accept exactly '0' and '1'."⟩,
    ⟨``skip_separators_spec, .impl, s, f, "L239-L245", [], "Separator skipping stops at the first non-separator."⟩,
    ⟨``move_segments_spec, .impl, s, f, "L247-L449", [], "Extra moveto coordinate pairs become implicit linetos."⟩,
    ⟨``rel_lines_sum, .impl, s, f, "L247-L449", [], "Relative linetos move the current point by the sum of the deltas."⟩,
    ⟨``close_path_spec, .impl, s, f, "L247-L449", [], "closepath returns the current point to the figure start."⟩,
    ⟨``unwrap_path_spec, .impl, s, f, "L479-L497", [], "path(\"...\") is unwrapped; other values are unchanged."⟩,
    ⟨``convert_from_spec, .impl, s, f, "L508-L514", [], "Strings are parsed as path data; other values use the base converter."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderDepth
