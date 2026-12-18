import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `CssCalcParser` arithmetic and lexing

  `TryUnifyAdditiveKinds` (equal kinds, or a unitless zero adopts the other kind), `TryAdd`,
  `TryMultiply` (one side must be a number; division only by a non-zero number),
  `TryParseExtremumFunction` (fold of `min`/`max` over unified kinds), `TryParseClampFunction`
  (`max(MIN, min(VAL, MAX))`), and the character-level `StartsWithFunction`, `SkipWhitespace`,
  `TryConsumeFunctionStart`. Values are rationals, so the `IsFinite` checks always hold.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCalcArith

inductive Kind
  | number
  | length
  | angle
  deriving DecidableEq, Repr

structure CV where
  value : Rat
  kind : Kind
  deriving DecidableEq, Repr

/-- `TryUnifyAdditiveKinds`. -/
def unify (l r : CV) : Option Kind :=
  if l.kind = r.kind then some l.kind
  else if l.kind = .number ∧ l.value = 0 then some r.kind
  else if r.kind = .number ∧ r.value = 0 then some l.kind
  else none

theorem unify_same (l r : CV) (h : l.kind = r.kind) : unify l r = some l.kind := by simp [unify, h]

theorem unify_picks_operand_kind (l r : CV) (k : Kind) (h : unify l r = some k) : k = l.kind ∨ k = r.kind := by
  unfold unify at h
  repeat' split at h
  all_goals simp_all

/-- Two different dimensions never unify (only a unitless zero is absorbed). -/
theorem unify_rejects_mixed (l r : CV) (h : l.kind ≠ r.kind) (hl : l.kind ≠ .number) (hr : r.kind ≠ .number) :
    unify l r = none := by
  simp [unify, h, hl, hr]

/-- `TryAdd` (`plus` = `op == '+'`). -/
def tryAdd (l r : CV) (plus : Bool) : Option CV :=
  (unify l r).map fun k => ⟨if plus then l.value + r.value else l.value - r.value, k⟩

theorem add_same_kind (a b : Rat) (k : Kind) :
    tryAdd ⟨a, k⟩ ⟨b, k⟩ true = some ⟨a + b, k⟩ ∧ tryAdd ⟨a, k⟩ ⟨b, k⟩ false = some ⟨a - b, k⟩ := by
  simp [tryAdd, unify]

/-- `TryMultiply` (`div` = `op == '/'`). -/
def tryMul (l r : CV) (div : Bool) : Option CV :=
  if div then (if r.kind ≠ .number ∨ r.value = 0 then none else some ⟨l.value / r.value, l.kind⟩)
  else if l.kind = .number then some ⟨l.value * r.value, r.kind⟩
  else if r.kind = .number then some ⟨l.value * r.value, l.kind⟩
  else none

/-- Division is only by a non-zero number and keeps the dividend's kind. -/
theorem divide_rules (l r : CV) (v : CV) (h : tryMul l r true = some v) :
    r.kind = .number ∧ r.value ≠ 0 ∧ v = ⟨l.value / r.value, l.kind⟩ := by
  unfold tryMul at h
  simp only [ite_true] at h
  split at h
  · simp at h
  · rename_i hc
    simp only [not_or, Classical.not_not] at hc
    simp only [Option.some.injEq] at h
    exact ⟨hc.1, hc.2, h.symm⟩

/-- A product of two dimensions (e.g. `px * px`) is invalid; scaling keeps the dimension. -/
theorem multiply_rules (a b : Rat) (k1 k2 : Kind) (h1 : k1 ≠ .number) (h2 : k2 ≠ .number) :
    tryMul ⟨a, k1⟩ ⟨b, k2⟩ false = none ∧ tryMul ⟨a, .number⟩ ⟨b, k2⟩ false = some ⟨a * b, k2⟩ ∧
    tryMul ⟨a, k1⟩ ⟨b, .number⟩ false = some ⟨a * b, k1⟩ := by
  simp [tryMul, h1, h2]

/-- The `min`/`max` fold of `TryParseExtremumFunction`. -/
def foldExt (sel : Rat → Rat → Rat) : CV → List CV → Option CV
  | acc, [] => some acc
  | acc, x :: xs =>
    match unify acc x with
    | none => none
    | some k => foldExt sel ⟨sel acc.value x.value, k⟩ xs

def minR (a b : Rat) : Rat := if a ≤ b then a else b
def maxR (a b : Rat) : Rat := if a ≤ b then b else a

/-- `min(...)` is a lower bound of all its arguments. -/
theorem fold_min_le : ∀ (xs : List CV) (acc v : CV), foldExt minR acc xs = some v →
    v.value ≤ acc.value ∧ ∀ x ∈ xs, v.value ≤ x.value := by
  intro xs
  induction xs with
  | nil => intro acc v h; simp only [foldExt, Option.some.injEq] at h; subst h; simp
  | cons x xs ih =>
    intro acc v h
    simp only [foldExt] at h
    split at h
    · simp at h
    · obtain ⟨h1, h2⟩ := ih _ _ h
      simp only [minR] at h1
      refine ⟨by split at h1 <;> grind, fun y hy => ?_⟩
      rcases List.mem_cons.mp hy with rfl | hy
      · split at h1 <;> grind
      · exact h2 y hy

/-- `max(...)` is an upper bound of all its arguments. -/
theorem fold_max_ge : ∀ (xs : List CV) (acc v : CV), foldExt maxR acc xs = some v →
    acc.value ≤ v.value ∧ ∀ x ∈ xs, x.value ≤ v.value := by
  intro xs
  induction xs with
  | nil => intro acc v h; simp only [foldExt, Option.some.injEq] at h; subst h; simp
  | cons x xs ih =>
    intro acc v h
    simp only [foldExt] at h
    split at h
    · simp at h
    · obtain ⟨h1, h2⟩ := ih _ _ h
      simp only [maxR] at h1
      refine ⟨by split at h1 <;> grind, fun y hy => ?_⟩
      rcases List.mem_cons.mp hy with rfl | hy
      · split at h1 <;> grind
      · exact h2 y hy

/-- `TryParseClampFunction` on its three parsed arguments. -/
def clampV (a b c : CV) : Option CV :=
  match unify a b with
  | none => none
  | some k1 => (unify ⟨b.value, k1⟩ c).map fun k => ⟨maxR a.value (minR b.value c.value), k⟩

theorem clamp_between (a b c v : CV) (hac : a.value ≤ c.value) (h : clampV a b c = some v) :
    a.value ≤ v.value ∧ v.value ≤ c.value := by
  unfold clampV at h
  split at h
  · simp at h
  · simp only [Option.map_eq_some_iff] at h
    obtain ⟨k, -, rfl⟩ := h
    simp only [maxR, minR]
    split <;> (try split) <;> grind

/-! ## Character level -/

/-- `StartsWithFunction(name)`: the name (any case) immediately followed by `(`. -/
def startsFn (name : String) (l : List Char) : Bool :=
  (l.take name.toList.length).map Char.toLower == name.toList ∧ l[name.toList.length]? == some '('

/-- `SkipWhitespace`. -/
def skipWs (l : List Char) : List Char := l.dropWhile Char.isWhitespace

/-- `TryConsumeFunctionStart(name)`: the text after `name(`. -/
def consumeFnStart (name : String) (l : List Char) : Option (List Char) :=
  let t := skipWs l
  if startsFn name t then some (t.drop (name.toList.length + 1)) else none

theorem consume_fn_start_prefix (s : List Char) :
    consumeFnStart "calc" ("calc(".toList ++ s) = some s ∧ consumeFnStart "min" ("MIN(".toList ++ s) = some s := by
  simp [consumeFnStart, skipWs, startsFn]

theorem starts_fn_vectors :
    startsFn "calc" "calc (1px)".toList = false ∧ startsFn "max" "Max(1,2)".toList = true ∧
    startsFn "clamp" "clam(".toList = false := by
  decide

theorem skip_ws_no_leading (l : List Char) (c : Char) (h : (skipWs l).head? = some c) : c.isWhitespace = false := by
  induction l with
  | nil => simp [skipWs] at h
  | cons x xs ih =>
    simp only [skipWs, List.dropWhile_cons] at h
    split at h
    · exact ih h
    · rename_i hx; simp only [List.head?_cons, Option.some.injEq] at h; subst h; simpa using hx

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``unify_same, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L414-L436", [], "Equal kinds always unify."⟩,
    ⟨``unify_picks_operand_kind, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L414-L436", [], "A unified kind is one of the operands' kinds."⟩,
    ⟨``unify_rejects_mixed, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L414-L436", [], "Two different dimensions never unify."⟩,
    ⟨``add_same_kind, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L373-L383", [], "TryAdd adds or subtracts values of one kind."⟩,
    ⟨``divide_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L385-L412", [], "Division is only by a non-zero number and keeps the dividend's kind."⟩,
    ⟨``multiply_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L385-L412", [], "Multiplying two dimensions is invalid; scaling keeps the dimension."⟩,
    ⟨``fold_min_le, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L260-L286", [], "min() is a lower bound of all its arguments."⟩,
    ⟨``fold_max_ge, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L260-L286", [], "max() is an upper bound of all its arguments."⟩,
    ⟨``clamp_between, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L288-L305", [], "clamp(MIN, VAL, MAX) lies between MIN and MAX when MIN <= MAX."⟩,
    ⟨``consume_fn_start_prefix, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L346-L356", [], "TryConsumeFunctionStart consumes name( case-insensitively."⟩,
    ⟨``starts_fn_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L358-L363", [], "A function name must be immediately followed by an opening parenthesis."⟩,
    ⟨``skip_ws_no_leading, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L365-L371", [], "SkipWhitespace stops at a non-whitespace character."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCalcArith
