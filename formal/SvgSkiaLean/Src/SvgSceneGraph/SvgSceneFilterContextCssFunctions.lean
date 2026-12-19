import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — parsing CSS filter functions

  `TryParseCssFilterList` (all-or-nothing: one malformed item invalidates the declaration),
  `TryParseCssFilterFunction` (per-function argument rules: `blur` takes a non-negative length
  defaulting to 0; `brightness/contrast/saturate` non-negative unclamped factors; `grayscale/invert/
  opacity/sepia` non-negative factors clamped to `[0, 1]`; all factors default to 1; `hue-rotate` an
  angle defaulting to 0), `TryParseCssDropShadow` (2–3 lengths, optional colour, non-negative blur,
  colour defaults to `currentColor`). Lexing is abstracted into items/tokens.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssFunctions

/-! ## `TryParseCssFilterList` -/

/-- A lexed list item: a `url()`, a `name(args)` call (`args = none` when parentheses are unbalanced),
    or anything else (empty name, missing `(`). -/
inductive Item (U : Type)
  | url (u : U)
  | func (name : String) (args : Option String)
  | bad

inductive Step (U F : Type)
  | uri (u : U)
  | fn (f : F)

/-- The loop (`pf` = `TryParseCssFilterFunction` on the lower-cased name). -/
def parseList {U F : Type} (pf : String → String → Option F) : List (Item U) → Option (List (Step U F))
  | [] => some []
  | .url u :: rest => (parseList pf rest).map (.uri u :: ·)
  | .bad :: _ => none
  | .func _ none :: _ => none
  | .func n (some a) :: rest =>
    match pf n a with
    | none => none
    | some f => (parseList pf rest).map (.fn f :: ·)

/-- One malformed item invalidates the whole list (CSS declarations are all-or-nothing). -/
theorem bad_item_invalidates {U F : Type} (pf : String → String → Option F) (pre post : List (Item U))
    (hpre : (parseList pf pre).isSome = true) : parseList pf (pre ++ .bad :: post) = none := by
  induction pre with
  | nil => rfl
  | cons x rest ih =>
    cases x with
    | url u =>
      simp only [parseList, Option.isSome_map] at hpre
      simp [parseList, ih hpre]
    | bad => simp [parseList] at hpre
    | func n a =>
      cases a with
      | none => simp [parseList] at hpre
      | some a =>
        simp only [parseList] at hpre
        split at hpre
        · simp at hpre
        · rename_i f hf
          simp only [Option.isSome_map] at hpre
          simp only [List.cons_append, parseList, hf, ih hpre, Option.map_none]

/-- A successful parse yields one step per item, in order. -/
theorem steps_match_items {U F : Type} (pf : String → String → Option F) :
    ∀ (items : List (Item U)) (steps : List (Step U F)), parseList pf items = some steps →
      steps.length = items.length := by
  intro items
  induction items with
  | nil => intro steps h; simp [parseList] at h; simp [h]
  | cons x rest ih =>
    intro steps h
    cases x with
    | url u =>
      simp only [parseList, Option.map_eq_some_iff] at h
      obtain ⟨s, hs, rfl⟩ := h; simp [ih s hs]
    | bad => simp [parseList] at h
    | func n a =>
      cases a with
      | none => simp [parseList] at h
      | some a =>
        simp only [parseList] at h
        split at h
        · simp at h
        · simp only [Option.map_eq_some_iff] at h
          obtain ⟨s, hs, rfl⟩ := h; simp [ih s hs]

/-! ## `TryParseCssFilterFunction` -/

/-- How a function reads its argument. -/
inductive ArgRule
  | length (dflt : Rat)
  | factor (dflt : Rat) (clamp : Bool)
  | angle (dflt : Rat)
  | shadow
  deriving DecidableEq, Repr

def ruleOf (name : String) : Option ArgRule :=
  if name = "blur" then some (.length 0)
  else if name = "brightness" ∨ name = "contrast" ∨ name = "saturate" then some (.factor 1 false)
  else if name = "grayscale" ∨ name = "invert" ∨ name = "opacity" ∨ name = "sepia" then some (.factor 1 true)
  else if name = "hue-rotate" then some (.angle 0)
  else if name = "drop-shadow" then some .shadow
  else none

/-- `TryParseCssFactorOrDefault(_, dflt, allowNegative: false, clamp)` on an already-parsed value
    (`none` = blank argument). -/
def factorArg (dflt : Rat) (clamp : Bool) (v : Option Rat) : Option Rat :=
  match v with
  | none => some dflt
  | some x => if x < 0 then none else some (if clamp then (if x ≤ 1 then x else 1) else x)

/-- `blur`: a blank argument is 0; a negative length is invalid. -/
def blurArg (v : Option Rat) : Option Rat :=
  match v with
  | none => some 0
  | some x => if 0 ≤ x then some x else none

theorem rule_table :
    ruleOf "blur" = some (.length 0) ∧ ruleOf "saturate" = some (.factor 1 false) ∧
    ruleOf "brightness" = some (.factor 1 false) ∧ ruleOf "contrast" = some (.factor 1 false) ∧
    ruleOf "grayscale" = some (.factor 1 true) ∧ ruleOf "invert" = some (.factor 1 true) ∧
    ruleOf "opacity" = some (.factor 1 true) ∧ ruleOf "sepia" = some (.factor 1 true) ∧
    ruleOf "hue-rotate" = some (.angle 0) ∧ ruleOf "drop-shadow" = some .shadow ∧
    ruleOf "url" = none ∧ ruleOf "Blur" = none := by
  decide

/-- Factors are never negative; clamped functions stay in `[0, 1]`; a blank argument means 1. -/
theorem factor_range (d : Rat) (hd : 0 ≤ d) (c : Bool) (v : Option Rat) (r : Rat) (h : factorArg d c v = some r) :
    0 ≤ r ∧ (c = true → v.isSome = true → r ≤ 1) := by
  unfold factorArg at h
  split at h
  · simp only [Option.some.injEq] at h; subst h; exact ⟨hd, fun _ h => by simp at h⟩
  · split at h
    · simp at h
    · simp only [Option.some.injEq] at h; subst h
      cases c <;> simp only [ite_true, Bool.false_eq_true, ite_false] <;> (try split) <;>
        refine ⟨by grind, fun _ _ => by grind⟩

theorem negative_factor_invalid (d : Rat) (c : Bool) (x : Rat) (h : x < 0) : factorArg d c (some x) = none := by
  simp [factorArg, h]

theorem blur_arg_nonneg (v : Option Rat) (r : Rat) (h : blurArg v = some r) : 0 ≤ r := by
  unfold blurArg at h
  split at h
  · simp only [Option.some.injEq] at h; subst h; decide
  · split at h
    · simp only [Option.some.injEq] at h; subst h; assumption
    · simp at h

/-! ## `TryParseCssDropShadow` -/

/-- The token loop: up to three lengths, every other token must be a colour (the last one wins). -/
def shadowLoop {C : Type} (len : String → Option Rat) (col : String → Option C) :
    List Rat → C → List String → Option (List Rat × C)
  | ls, c, [] => some (ls, c)
  | ls, c, t :: ts =>
    match (if ls.length < 3 then len t else none) with
    | some l => shadowLoop len col (ls ++ [l]) c ts
    | none => match col t with
      | some c' => shadowLoop len col ls c' ts
      | none => none

/-- `TryParseCssDropShadow`: `[dx, dy, blur]` and the colour. -/
def dropShadow {C : Type} (len : String → Option Rat) (col : String → Option C) (current : C)
    (tokens : List String) : Option (List Rat × C) :=
  if tokens.length < 2 then none
  else match shadowLoop len col [] current tokens with
    | some (dx :: dy :: rest, c) =>
      let blur := rest.head?.getD 0
      if blur < 0 then none else some ([dx, dy, blur], c)
    | _ => none

/-- Two lengths and no colour: zero blur, `currentColor`. -/
theorem two_lengths_defaults {C : Type} (len : String → Option Rat) (col : String → Option C) (cur : C)
    (a b : String) (x y : Rat) (ha : len a = some x) (hb : len b = some y) :
    dropShadow len col cur [a, b] = some ([x, y, 0], cur) := by
  simp [dropShadow, shadowLoop, ha, hb]

/-- The blur radius of an accepted drop shadow is non-negative and it always carries three values. -/
theorem shadow_values_wellformed {C : Type} (len : String → Option Rat) (col : String → Option C) (cur : C)
    (ts : List String) (vs : List Rat) (c : C) (h : dropShadow len col cur ts = some (vs, c)) :
    ∃ dx dy b, vs = [dx, dy, b] ∧ 0 ≤ b := by
  unfold dropShadow at h
  split at h
  · simp at h
  · split at h
    · rename_i dx dy rest _ _
      simp only at h
      split at h
      · simp at h
      · rename_i hb
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        exact ⟨dx, dy, _, h.1.symm, by grind⟩
    · simp at h

/-- Fewer than two tokens is invalid. -/
theorem shadow_needs_two_tokens {C : Type} (len : String → Option Rat) (col : String → Option C) (cur : C)
    (ts : List String) (h : ts.length < 2) : dropShadow len col cur ts = none := by
  simp [dropShadow, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``bad_item_invalidates, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L16-L93", ["property.filter"],
      "One malformed item invalidates the whole CSS filter list."⟩,
    ⟨``steps_match_items, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L16-L93", ["property.filter"],
      "A parsed CSS filter list has one step per item, in order."⟩,
    ⟨``rule_table, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L95-L134", [],
      "Each CSS filter function reads its argument with its own rule and default."⟩,
    ⟨``factor_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L95-L134", [],
      "Factor arguments are non-negative and clamped functions stay within [0, 1]."⟩,
    ⟨``negative_factor_invalid, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L95-L134", [],
      "Negative factor arguments are invalid."⟩,
    ⟨``blur_arg_nonneg, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L95-L134", ["filters.feGaussianBlurElement"],
      "A CSS blur radius is non-negative (blank means 0)."⟩,
    ⟨``two_lengths_defaults, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L136-L174", [],
      "drop-shadow with two lengths has zero blur and uses currentColor."⟩,
    ⟨``shadow_values_wellformed, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L136-L174", [],
      "An accepted drop-shadow carries dx, dy and a non-negative blur."⟩,
    ⟨``shadow_needs_two_tokens, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L136-L174", [],
      "drop-shadow needs at least two tokens."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssFunctions
