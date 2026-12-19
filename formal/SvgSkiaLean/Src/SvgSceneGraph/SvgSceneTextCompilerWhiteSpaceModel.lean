import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part21.cs — white-space model and wrapped length groups

  `TryGetNextWrappedTextLengthGroup` (skip invalid source indexes, then group the consecutive
  runs of one style source), `CreateWrappedTextLengthRunText`,
  `IsValidWrappedTextLengthSourceIndex`, the white-space model (`GetInlineSizeWhiteSpace`,
  `GetInlineSizeWhiteSpaceModel`, `ParseWhiteSpaceCollapse`, `ParseTextWrapMode`,
  `ParseWhiteSpaceTrim`) and the run-list predicates `AllowsInlineSizeWrapping` /
  `PreservesLineEdgeWhitespace`. Keyword tokens arrive trimmed and lower-cased
  (`Trim().ToLowerInvariant()`); style sources are identified by `Nat`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWhiteSpaceModel

/-- `IsValidWrappedTextLengthSourceIndex`. -/
def validIndex (i : Int) (count : Nat) : Bool := decide (0 ≤ i) && decide (i < count)

theorem valid_index_bounds (i : Int) (n : Nat) (h : validIndex i n = true) : ∃ k : Nat, i = k ∧ k < n := by
  simp only [validIndex, Bool.and_eq_true, decide_eq_true_eq] at h
  exact ⟨i.toNat, by omega, by omega⟩

/-- The grouping loop of `TryGetNextWrappedTextLengthGroup` after the first valid run: runs are
    the style of a valid source (`some s`) or invalid (`none`). Returns `(consumed, rendered)`. -/
def group (st : Nat) : List (Option Nat) → Nat × Nat
  | [] => (0, 0)
  | none :: rs => let r := group st rs; (r.1 + 1, r.2)
  | some s :: rs => if s ≠ st then (0, 0) else let r := group st rs; (r.1 + 1, r.2 + 1)

/-- A group holds only runs of its style (or skipped invalid runs), counts at most the runs it
    consumes, and stops exactly at the next run of another style. -/
theorem group_spec (st : Nat) : ∀ rs : List (Option Nat),
    (group st rs).2 ≤ (group st rs).1 ∧ (∀ o ∈ rs.take (group st rs).1, o = none ∨ o = some st) ∧
      (∀ s, (rs.drop (group st rs).1).head? = some (some s) → s ≠ st)
  | [] => by simp [group]
  | none :: rs => by
    obtain ⟨h1, h2, h3⟩ := group_spec st rs
    refine ⟨by simp [group]; omega, ?_, ?_⟩
    · simp only [group, List.take_succ_cons, List.mem_cons, forall_eq_or_imp]; exact ⟨by simp, h2⟩
    · simpa [group] using h3
  | some s :: rs => by
    by_cases hs : s = st
    · subst hs
      obtain ⟨h1, h2, h3⟩ := group_spec s rs
      refine ⟨by simp [group]; omega, ?_, ?_⟩
      · simp only [group, ne_eq, not_true_eq_false, ite_false, List.take_succ_cons, List.mem_cons,
          forall_eq_or_imp]; exact ⟨by simp, h2⟩
      · simpa [group] using h3
    · simp [group, hs]

theorem group_consumed_le (st : Nat) : ∀ rs : List (Option Nat), (group st rs).1 ≤ rs.length
  | [] => by simp [group]
  | none :: rs => by have := group_consumed_le st rs; simp [group]; omega
  | some t :: rs => by
    have := group_consumed_le st rs
    by_cases ht : t = st <;> simp [group, ht] <;> omega

/-- The number of leading invalid runs. -/
def skipCount (rs : List (Option Nat)) : Nat := (rs.takeWhile (· = none)).length

/-- `TryGetNextWrappedTextLengthGroup`: skip invalid runs, then group by the first style. -/
def nextGroup (rs : List (Option Nat)) : Option (Nat × Nat × Nat) :=
  match rs.drop (skipCount rs) with
  | some st :: _ =>
    if (group st (rs.drop (skipCount rs))).2 > 0 then
      some (skipCount rs, skipCount rs + (group st (rs.drop (skipCount rs))).1, st)
    else none
  | _ => none

theorem next_group_progress (rs : List (Option Nat)) (a b st : Nat) (h : nextGroup rs = some (a, b, st)) :
    a < b ∧ b ≤ rs.length := by
  unfold nextGroup at h
  split at h
  · rename_i s rest heq
    split at h
    · simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl, rfl⟩ := h
      rename_i hpos
      have h1 := (group_spec s (rs.drop (skipCount rs))).1
      have h2 := group_consumed_le s (rs.drop (skipCount rs))
      simp only [List.length_drop] at h2
      constructor <;> omega
    · simp at h
  · simp at h

theorem next_group_vector :
    nextGroup [none, some 1, none, some 1, some 2] = some (1, 4, 1) ∧ nextGroup [none, none] = none := by decide

/-- `CreateWrappedTextLengthRunText`: the code points of the valid runs in `[start, end)`. -/
def runText (cps : List String) (idx : List Int) : String :=
  String.join (idx.filterMap fun i => if validIndex i cps.length then cps[i.toNat]? else none)

theorem run_text_vector : runText ["a", "b", "c"] [2, -1, 0, 7] = "ca" := by decide +kernel

/-- `ParseWhiteSpaceCollapse`. -/
inductive Collapse | collapse | preserve | preserveBreaks | breakSpaces | preserveSpaces | discard
  deriving DecidableEq, Repr

def parseCollapse : Option String → Collapse
  | some "preserve" => .preserve
  | some "preserve-breaks" => .preserveBreaks
  | some "break-spaces" => .breakSpaces
  | some "preserve-spaces" => .preserveSpaces
  | some "discard" => .discard
  | _ => .collapse

theorem parse_collapse_default : parseCollapse none = .collapse ∧ parseCollapse (some "pre") = .collapse ∧
    parseCollapse (some "break-spaces") = .breakSpaces := by decide

/-- `ParseTextWrapMode`: only `nowrap` disables wrapping. -/
def parseWrap (v : Option String) : Bool := v != some "nowrap"

theorem parse_wrap_iff (v : Option String) : parseWrap v = false ↔ v = some "nowrap" := by
  simp [parseWrap]

/-- `ParseWhiteSpaceTrim` flags `(before, after, inner)`, OR-ed over the tokens. -/
def trimFlag : String → Bool × Bool × Bool
  | "discard-before" => (true, false, false)
  | "discard-after" => (false, true, false)
  | "discard-inner" => (false, false, true)
  | _ => (false, false, false)

def orFlags (a b : Bool × Bool × Bool) : Bool × Bool × Bool := (a.1 || b.1, a.2.1 || b.2.1, a.2.2 || b.2.2)

def parseTrim (tokens : List String) : Bool × Bool × Bool := tokens.foldl (fun acc t => orFlags acc (trimFlag t)) (false, false, false)

theorem fold_or (ts : List String) : ∀ acc, ts.foldl (fun acc t => orFlags acc (trimFlag t)) acc = orFlags acc (parseTrim ts) := by
  induction ts with
  | nil => intro acc; simp [parseTrim, orFlags]
  | cons t ts ih =>
    intro acc
    simp only [List.foldl_cons, parseTrim] at *
    rw [ih, ih (orFlags _ _)]
    simp only [orFlags]; cases acc.1 <;> cases acc.2.1 <;> cases acc.2.2 <;> simp

/-- The trim flags are a set union: token order does not matter. -/
theorem parse_trim_append (a b : List String) : parseTrim (a ++ b) = orFlags (parseTrim a) (parseTrim b) := by
  simp only [parseTrim, List.foldl_append]
  exact fold_or b _

theorem parse_trim_vector : parseTrim ["discard-after", "bogus", "discard-before"] = (true, true, false) := by decide

/-- `GetInlineSizeWhiteSpace`: the computed value when declared, else the attribute. -/
def inlineWhiteSpace {W : Type} (declared : Bool) (computed : Option W) (attr : W) : W :=
  if declared then computed.getD attr else attr

theorem inline_white_space_undeclared {W : Type} (c : Option W) (a : W) : inlineWhiteSpace false c a = a := rfl

/-- `GetInlineSizeWhiteSpaceModel`: legacy mapping unless the longhands are declared. -/
def whiteSpaceModel {W M : Type} (declared : Bool) (legacy : W → M) (longhands : M) (ws : W) : M :=
  if declared then longhands else legacy ws

theorem white_space_model_legacy {W M : Type} (l : W → M) (m : M) (w : W) : whiteSpaceModel false l m w = l w := rfl

/-- `AllowsInlineSizeWrapping` for a root and its runs. -/
def allowsWrap (root : Bool) (runs : List Bool) : Bool := root && runs.all id

theorem allows_wrap_root (rs : List Bool) : allowsWrap false rs = false ∧ allowsWrap true [] = true := ⟨rfl, rfl⟩

/-- `PreservesLineEdgeWhitespace` over prepared runs. -/
def preservesEdge (runs : List Bool) : Bool := runs.any id

theorem preserves_edge_append (a b : List Bool) : preservesEdge (a ++ b) = (preservesEdge a || preservesEdge b) := by
  simp [preservesEdge]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part21.cs"
  let ws := ["text.WhiteSpace"]
  [ ⟨``next_group_progress, .impl, s, f, "L21-L70", ["attribute.textLength"], "TryGetNextWrappedTextLengthGroup always advances within the line."⟩,
    ⟨``group_spec, .impl, s, f, "L21-L70", ["attribute.textLength"], "Wrapped textLength groups are maximal runs of one style source."⟩,
    ⟨``run_text_vector, .impl, s, f, "L72-L122", [], "CreateWrappedTextLengthRunText concatenates the valid code points."⟩,
    ⟨``valid_index_bounds, .impl, s, f, "L124-L127", [], "A valid source index is a natural number below the code point count."⟩,
    ⟨``allows_wrap_root, .impl, s, f, "L129-L145", ws, "Wrapping needs the root and every run to allow it."⟩,
    ⟨``inline_white_space_undeclared, .impl, s, f, "L152-L158", ws, "Without a declaration the white-space attribute is used."⟩,
    ⟨``white_space_model_legacy, .impl, s, f, "L160-L172", ws, "Undeclared white space uses the legacy model."⟩,
    ⟨``preserves_edge_append, .impl, s, f, "L184-L195", ws, "Line-edge white space is preserved if any run preserves it."⟩,
    ⟨``parse_collapse_default, .impl, s, f, "L197-L208", ws, "ParseWhiteSpaceCollapse defaults to collapse."⟩,
    ⟨``parse_wrap_iff, .impl, s, f, "L210-L215", ws, "Only nowrap disables wrapping."⟩,
    ⟨``parse_trim_append, .impl, s, f, "L217-L238", ws, "white-space-trim flags combine as a set union."⟩,
    ⟨``parse_trim_vector, .impl, s, f, "L217-L238", ws, "Unknown white-space-trim tokens are ignored."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWhiteSpaceModel
