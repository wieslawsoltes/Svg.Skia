import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCalcArith

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `CssCalcParser` recursive descent

  `TryParse` (whole input consumed), `TryParseExpression` (`term (('+'|'-') term)*`),
  `TryParseTerm` (`primary (('*'|'/') primary)*`), `TryParsePrimary` (leading signs),
  `TryParsePrimaryCore` (parentheses, `calc()`, `min()`, `max()`, `clamp()`, value tokens),
  `TryParseFunctionArguments` (comma-separated, non-empty). The model runs over a lexed token
  list (the value-token scan is the injected token parser) with a fuel bound standing for
  `SvgProcessingLimits`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCalcParser

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCalcArith

inductive Fn
  | calc | min | max | clamp
  deriving DecidableEq, Repr

inductive Tok
  | num (v : CV)
  | plus | minus | times | slash | lp | rp | comma
  | fn (f : Fn)
  deriving DecidableEq, Repr

mutual
def pExpr : Nat → List Tok → Option (CV × List Tok)
  | 0, _ => none
  | n + 1, ts =>
    match pTerm n ts with
    | none => none
    | some (v, rest) => pExprLoop n v rest

def pExprLoop : Nat → CV → List Tok → Option (CV × List Tok)
  | 0, _, _ => none
  | n + 1, acc, .plus :: ts =>
    match pTerm n ts with
    | none => none
    | some (r, rest) => match tryAdd acc r true with
      | none => none
      | some v => pExprLoop n v rest
  | n + 1, acc, .minus :: ts =>
    match pTerm n ts with
    | none => none
    | some (r, rest) => match tryAdd acc r false with
      | none => none
      | some v => pExprLoop n v rest
  | _ + 1, acc, ts => some (acc, ts)

def pTerm : Nat → List Tok → Option (CV × List Tok)
  | 0, _ => none
  | n + 1, ts =>
    match pPrimary n ts with
    | none => none
    | some (v, rest) => pTermLoop n v rest

def pTermLoop : Nat → CV → List Tok → Option (CV × List Tok)
  | 0, _, _ => none
  | n + 1, acc, .times :: ts =>
    match pPrimary n ts with
    | none => none
    | some (r, rest) => match tryMul acc r false with
      | none => none
      | some v => pTermLoop n v rest
  | n + 1, acc, .slash :: ts =>
    match pPrimary n ts with
    | none => none
    | some (r, rest) => match tryMul acc r true with
      | none => none
      | some v => pTermLoop n v rest
  | _ + 1, acc, ts => some (acc, ts)

def pPrimary : Nat → List Tok → Option (CV × List Tok)
  | 0, _ => none
  | n + 1, .plus :: ts => pPrimary n ts
  | n + 1, .minus :: ts => (pPrimary n ts).map fun p => (⟨-p.1.value, p.1.kind⟩, p.2)
  | n + 1, ts => pCore n ts

def pCore : Nat → List Tok → Option (CV × List Tok)
  | 0, _ => none
  | n + 1, .lp :: ts =>
    match pExpr n ts with
    | some (v, .rp :: rest) => some (v, rest)
    | _ => none
  | n + 1, .fn .calc :: ts =>
    match pExpr n ts with
    | some (v, .rp :: rest) => some (v, rest)
    | _ => none
  | n + 1, .fn .min :: ts =>
    match pArgs n ts with
    | some (a :: as, rest) => (foldExt minR a as).map (·, rest)
    | _ => none
  | n + 1, .fn .max :: ts =>
    match pArgs n ts with
    | some (a :: as, rest) => (foldExt maxR a as).map (·, rest)
    | _ => none
  | n + 1, .fn .clamp :: ts =>
    match pArgs n ts with
    | some ([a, b, c], rest) => (clampV a b c).map (·, rest)
    | _ => none
  | _ + 1, .num v :: ts => some (v, ts)
  | _ + 1, _ => none

def pArgs : Nat → List Tok → Option (List CV × List Tok)
  | 0, _ => none
  | _ + 1, [] => none
  | _ + 1, .rp :: _ => none
  | n + 1, ts =>
    match pExpr n ts with
    | some (v, .comma :: rest) => (pArgs n rest).map fun p => (v :: p.1, p.2)
    | some (v, .rp :: rest) => some ([v], rest)
    | _ => none
end

/-- `TryParse`: an expression that consumes the whole input. -/
def parse (fuel : Nat) (ts : List Tok) : Option CV :=
  match pExpr fuel ts with
  | some (v, []) => some v
  | _ => none

/-- Trailing input makes the whole math function invalid. -/
theorem trailing_input_rejected (fuel : Nat) (ts : List Tok) (v : CV) (t : Tok) (rest : List Tok)
    (h : pExpr fuel ts = some (v, t :: rest)) : parse fuel ts = none := by
  simp [parse, h]

theorem parse_complete (fuel : Nat) (ts : List Tok) (v : CV) (h : parse fuel ts = some v) :
    pExpr fuel ts = some (v, []) := by
  unfold parse at h
  split at h
  · simp only [Option.some.injEq] at h; subst h; assumption
  · simp at h

/-- A term not followed by `+`/`-` is the whole expression (the loop stops at any other token). -/
theorem expr_single_term (m : Nat) (ts rest : List Tok) (v : CV) (h : pTerm (m + 1) ts = some (v, rest))
    (hr : ∀ r, rest ≠ .plus :: r ∧ rest ≠ .minus :: r) : pExpr (m + 2) ts = some (v, rest) := by
  simp only [pExpr, h]
  cases rest with
  | nil => simp [pExprLoop]
  | cons t r =>
    cases t <;> simp_all [pExprLoop]

/-- A primary not followed by `*`/`/` is the whole term. -/
theorem term_single_primary (m : Nat) (ts rest : List Tok) (v : CV) (h : pPrimary (m + 1) ts = some (v, rest))
    (hr : ∀ r, rest ≠ .times :: r ∧ rest ≠ .slash :: r) : pTerm (m + 2) ts = some (v, rest) := by
  simp only [pTerm, h]
  cases rest with
  | nil => simp [pTermLoop]
  | cons t r =>
    cases t <;> simp_all [pTermLoop]

/-- A leading `-` negates the operand and keeps its kind; `- -x` is `x`. -/
theorem unary_minus (n : Nat) (ts r : List Tok) (v : CV) (h : pPrimary (n + 1) (.minus :: ts) = some (v, r)) :
    ∃ w, pPrimary n ts = some (w, r) ∧ v = ⟨-w.value, w.kind⟩ := by
  simp only [pPrimary, Option.map_eq_some_iff] at h
  obtain ⟨⟨w, r'⟩, hw, he⟩ := h
  simp only [Prod.mk.injEq] at he
  obtain ⟨rfl, rfl⟩ := he
  exact ⟨w, hw, rfl⟩

/-- A value token is returned as is; a parenthesised group is its inner expression. -/
theorem core_token_and_group (n : Nat) (v w : CV) (ts rest : List Tok) (h : pExpr n ts = some (w, .rp :: rest)) :
    pCore (n + 1) (.num v :: ts) = some (v, ts) ∧ pCore (n + 1) (.lp :: ts) = some (w, rest) ∧
    pCore (n + 1) (.fn .calc :: ts) = some (w, rest) := by
  simp [pCore, h]

/-- An unclosed group or `calc(` is invalid. -/
theorem core_unclosed (n : Nat) (ts : List Tok) (w : CV) (h : pExpr n ts = some (w, [])) :
    pCore (n + 1) (.lp :: ts) = none ∧ pCore (n + 1) (.fn .calc :: ts) = none := by
  simp [pCore, h]

/-- Argument lists are never empty, and `f()` / a trailing comma is invalid. -/
theorem args_nonempty : ∀ (n : Nat) (ts : List Tok) (as : List CV) (r : List Tok),
    pArgs n ts = some (as, r) → as ≠ [] := by
  intro n ts as r h
  cases n with
  | zero => simp [pArgs] at h
  | succ m =>
    unfold pArgs at h
    split at h
    · simp at h
    · simp at h
    · simp at h
    · split at h
      · simp only [Option.map_eq_some_iff] at h
        obtain ⟨_, _, he⟩ := h
        simp only [Prod.mk.injEq] at he
        rw [← he.1]; simp
      · simp only [Option.some.injEq, Prod.mk.injEq] at h
        rw [← h.1]; simp
      · simp at h

theorem empty_args_invalid (n : Nat) (ts : List Tok) : pArgs (n + 1) (.rp :: ts) = none := by
  simp [pArgs]

/-- `calc(1px + 2px * 3)` = `7px`; `min(4px, 2px)` = `2px`; `clamp(1px, 5px, 3px)` = `3px`;
    `calc(1px * 2px)` and `calc(1px / 0)` are invalid; `-(2px)` = `-2px`. -/
theorem calc_vectors :
    parse 30 [.fn .calc, .num ⟨1, .length⟩, .plus, .num ⟨2, .length⟩, .times, .num ⟨3, .number⟩, .rp] =
      some ⟨7, .length⟩ ∧
    parse 30 [.fn .min, .num ⟨4, .length⟩, .comma, .num ⟨2, .length⟩, .rp] = some ⟨2, .length⟩ ∧
    parse 30 [.fn .clamp, .num ⟨1, .length⟩, .comma, .num ⟨5, .length⟩, .comma, .num ⟨3, .length⟩, .rp] =
      some ⟨3, .length⟩ ∧
    parse 30 [.fn .calc, .num ⟨1, .length⟩, .times, .num ⟨2, .length⟩, .rp] = none ∧
    parse 30 [.fn .calc, .num ⟨1, .length⟩, .slash, .num ⟨0, .number⟩, .rp] = none ∧
    parse 30 [.minus, .lp, .num ⟨2, .length⟩, .rp] = some ⟨-2, .length⟩ := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``trailing_input_rejected, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L68-L78", [], "Trailing input makes a CSS math function invalid."⟩,
    ⟨``parse_complete, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L68-L78", [], "A parsed CSS math value consumed the whole input."⟩,
    ⟨``expr_single_term, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L80-L106", [], "A term not followed by + or - is the whole expression."⟩,
    ⟨``term_single_primary, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L108-L134", [], "A primary not followed by * or / is the whole term."⟩,
    ⟨``unary_minus, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L136-L170", [], "A leading minus negates the operand and keeps its kind."⟩,
    ⟨``core_token_and_group, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L172-L258", [], "Value tokens, parenthesised groups and calc() evaluate to their contents."⟩,
    ⟨``core_unclosed, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L172-L258", [], "Unclosed groups and calc() are invalid."⟩,
    ⟨``args_nonempty, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L307-L344", [], "Parsed math function argument lists are never empty."⟩,
    ⟨``empty_args_invalid, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L307-L344", [], "An empty argument list is invalid."⟩,
    ⟨``calc_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L172-L258", [], "calc/min/clamp evaluate with CSS precedence; px*px and division by zero are invalid."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCalcParser
