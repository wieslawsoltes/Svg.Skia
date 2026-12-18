import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part06.cs — values and transform arithmetic

  The `values`/`from`/`to`/`by` resolution of SMIL animation (SVG 1.1 §19.2.9, SMIL 3 §3.6.2),
  `animateTransform` number lists (expected arity, defaults, implicit uniform scale, by-addition,
  zero values), `accumulate="sum"` (§19.2.10) and the discrete value lookup (§19.2.9 `calcMode`).
  Numbers are `Int` (the laws are about the structure, not float rounding).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerTransformValues

inductive TType | translate | scale | rotate | skewX | skewY
  deriving DecidableEq, Repr

/-! ## Transform number lists -/

/-- `GetExpectedTransformValueCount`. -/
def expectedCount (t : TType) (fromLen toLen : Nat) : Nat :=
  match t with
  | .rotate | .translate | .scale => max 1 (max fromLen toLen)
  | _ => 1

theorem expected_count_bounds (t : TType) (a b : Nat) :
    1 ≤ expectedCount t a b ∧ (t = .translate ∨ t = .scale ∨ t = .rotate → a ≤ expectedCount t a b ∧ b ≤ expectedCount t a b) := by
  cases t <;> simp [expectedCount] <;> omega

/-- `GetDefaultTransformValue`: missing scale components default to 1, except that a single
    scale value is uniform (`scale(s)` = `scale(s, s)`); missing translate/rotate components are 0. -/
def defaultValue (t : TType) (index : Nat) (source : List Int) : Int :=
  match t with
  | .scale => if source.length = 1 ∧ index = 1 then source.headD 0 else 1
  | _ => 0

theorem uniform_scale_default (s : Int) : defaultValue .scale 1 [s] = s := by simp [defaultValue]

theorem translate_default_zero (i : Nat) (src : List Int) : defaultValue .translate i src = 0 := rfl

/-- `GetImplicitTransformByValue`: a single `by` scale value is uniform too. -/
def implicitBy (t : TType) (index : Nat) (by_ : List Int) : Int :=
  if t = .scale ∧ by_.length = 1 ∧ index = 1 then by_.headD 0 else 0

theorem implicit_by_uniform (s : Int) : implicitBy .scale 1 [s] = s := by simp [implicitBy]

theorem implicit_by_otherwise_zero (t : TType) (i : Nat) (b : List Int) (h : t ≠ .scale) : implicitBy t i b = 0 := by
  simp [implicitBy, h]

/-- `TryAddTransformValue`: component-wise `base + by` over the expected arity. -/
def addTransform (t : TType) (base by_ : List Int) : Option (List Int) :=
  if base.isEmpty ∨ by_.isEmpty then none
  else some ((List.range (expectedCount t base.length by_.length)).map fun i =>
    base.getD i (defaultValue t i base) + by_.getD i (implicitBy t i by_))

theorem add_transform_needs_operands (t : TType) (b : List Int) : addTransform t [] b = none ∧ addTransform t b [] = none := by
  simp [addTransform]

theorem add_transform_length (t : TType) (base by_ : List Int) (r : List Int) (h : addTransform t base by_ = some r) :
    r.length = expectedCount t base.length by_.length := by
  unfold addTransform at h; split at h
  · simp at h
  · simp at h; subst h; simp

/-- `translate(10) by translate(5, 7)` = `translate(15, 7)`. -/
theorem add_translate_example : addTransform .translate [10] [5, 7] = some [15, 7] := by decide

/-- `scale(2) by scale(3)` = `scale(5, 5)` (both uniform). -/
theorem add_scale_uniform_example : addTransform .scale [2] [3] = some [5] ∧ addTransform .scale [2] [3, 4] = some [5, 6] := by decide

/-- `CreateZeroTransformValue` / `GetZeroTransformValue`: one zero per `by` component (at least one). -/
def zeroValue (byCount : Nat) : List Int := List.replicate (max 1 byCount) 0

theorem zero_value_shape (n : Nat) : (zeroValue n).length = max 1 n ∧ ∀ x ∈ zeroValue n, x = 0 := by
  simp [zeroValue, List.mem_replicate]

/-! ## Parsing dispatch -/

/-- `GetTransformFunctionName`. -/
def functionName : TType → String
  | .translate => "translate" | .scale => "scale" | .rotate => "rotate" | .skewX => "skewX" | .skewY => "skewY"

theorem function_name_injective (a b : TType) (h : functionName a = functionName b) : a = b := by
  cases a <;> cases b <;> simp_all [functionName] <;> contradiction

/-- `ParseTransformNumbers`: blank → `[]`; with `(` the matching function, then the first
    function, then the plain number list. -/
def parseNumbers (blank hasParen : Bool) (matching first plain : Option (List Int)) : List Int :=
  if blank then []
  else if hasParen then
    match matching with
    | some v => v
    | none => match first with | some v => v | none => plain.getD []
  else plain.getD []

theorem parse_blank (hp : Bool) (m f p : Option (List Int)) : parseNumbers true hp m f p = [] := rfl

theorem parse_matching_first (m : List Int) (f p : Option (List Int)) : parseNumbers false true (some m) f p = m := rfl

theorem parse_without_function (m f p : Option (List Int)) : parseNumbers false false m f p = p.getD [] := rfl

/-- `TryParseTransformFunctionNumbers` / `TryParseFirstTransformFunctionNumbers` succeed only with
    at least one number. -/
def functionResult (values : List Int) : Option (List Int) := if values.isEmpty then none else some values

theorem function_result_nonempty (v r : List Int) (h : functionResult v = some r) : r ≠ [] := by
  unfold functionResult at h; split at h <;> simp_all

/-- `ContainsOnlyWhitespace` over `[start, end)`. -/
def onlyWhitespace (s : List Char) (start stop : Nat) : Bool := ((s.drop start).take (stop - start)).all Char.isWhitespace

theorem empty_range_whitespace (s : List Char) (i : Nat) : onlyWhitespace s i i = true := by simp [onlyWhitespace]

/-! ## Value resolution -/

/-- `ResolveAnimationValues`; `add` is the type-specific addition used for `by`. -/
def resolveValues (values : List String) (from_ base to by_ : Option String) (zeroBy : Option String)
    (add : String → String → Option String) : List String :=
  if values ≠ [] then values
  else
    let first : List String := match from_ with
      | some f => [f]
      | none => match base with | some b => [b] | none => zeroBy.toList
    match to with
    | some t => first ++ [t]
    | none =>
      match by_ with
      | some b =>
        match first.getLast? <|> base with
        | some s => match add s b with | some r => first ++ [r] | none => first
        | none => first
      | none => first

theorem values_attribute_wins (vs : List String) (h : vs ≠ []) (f b t y z : Option String) (add : String → String → Option String) :
    resolveValues vs f b t y z add = vs := by simp [resolveValues, h]

theorem from_to_pair (f t : String) (b y z : Option String) (add : String → String → Option String) :
    resolveValues [] (some f) b (some t) y z add = [f, t] := by simp [resolveValues]

theorem to_animation_starts_at_base (b t : String) (y z : Option String) (add : String → String → Option String) :
    resolveValues [] none (some b) (some t) y z add = [b, t] := by simp [resolveValues]

theorem by_animation_adds (b y r : String) (z : Option String) (add : String → String → Option String) (h : add b y = some r) :
    resolveValues [] none (some b) none (some y) z add = [b, r] := by simp [resolveValues, h]

/-- `UsesImplicitBaseValue`. -/
def usesImplicitBase (valuesBlank fromBlank baseBlank : Bool) : Bool := valuesBlank && fromBlank && !baseBlank

theorem implicit_base_needs_base (v f : Bool) : usesImplicitBase v f true = false := by cases v <;> cases f <;> rfl

/-! ## Accumulation and discrete values -/

/-- `TryApplyAccumulation` (numeric case): `value + k · (end − start)` for iteration `k`. -/
def accumulate (sum : Bool) (k : Int) (values : List Int) (value : Int) : Int :=
  if !sum ∨ k ≤ 0 ∨ values.isEmpty then value
  else value + k * (values.getLastD 0 - values.headD 0)

theorem first_iteration_unchanged (s : Bool) (vs : List Int) (v : Int) : accumulate s 0 vs v = v := by
  simp [accumulate]

theorem no_accumulate_unchanged (k : Int) (vs : List Int) (v : Int) : accumulate false k vs v = v := by
  simp [accumulate]

theorem accumulate_linear (k : Int) (a b v : Int) (hk : 0 < k) : accumulate true k [a, b] v = v + k * (b - a) := by
  simp [accumulate]; omega

/-- `TryApplyTransformAccumulation`: component-wise `current + k · delta`, padded to the longer list. -/
def accumulateTransform (k : Int) (current delta : List Int) : List Int :=
  (List.range (max current.length delta.length)).map fun i => current.getD i 0 + delta.getD i 0 * k

theorem accumulate_transform_length (k : Int) (c d : List Int) :
    (accumulateTransform k c d).length = max c.length d.length := by simp [accumulateTransform]

/-- `ResolveDiscreteValue` without `keyTimes`: index `⌊p · n⌋` clamped to `[0, n)`. -/
def discreteIndex (n : Nat) (scaledFloor : Int) : Nat := min (n - 1) scaledFloor.toNat

theorem discrete_index_in_range (n : Nat) (f : Int) (h : 0 < n) : discreteIndex n f < n := by
  simp [discreteIndex]; omega

theorem discrete_start (n : Nat) : discreteIndex n 0 = 0 := by simp [discreteIndex]

/-- With `keyTimes`: the last value whose key time is ≤ progress (else the first). -/
def keyTimeIndex (keyTimes : List Nat) (progress : Nat) : Nat :=
  ((List.range keyTimes.length).reverse.find? fun i => keyTimes.getD i 0 ≤ progress).getD 0

theorem key_time_index_in_range (kt : List Nat) (p : Nat) (h : 0 < kt.length) : keyTimeIndex kt p < kt.length := by
  unfold keyTimeIndex
  cases hf : (List.range kt.length).reverse.find? (fun i => kt.getD i 0 ≤ p) with
  | none => simpa using h
  | some i =>
    have := List.mem_of_find?_eq_some hf
    simp at this; simpa using this

theorem key_time_example : keyTimeIndex [0, 5, 8] 6 = 1 ∧ keyTimeIndex [0, 5, 8] 9 = 2 ∧ keyTimeIndex [0, 5, 8] 0 = 0 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs"
  [ ⟨``expected_count_bounds, .impl, s, f, "L16-L25", ["animate.AnimateTransformElement"],
      "The expected transform arity is at least 1 and covers both operand lists."⟩,
    ⟨``uniform_scale_default, .impl, s, f, "L27-L50", ["animate.AnimateTransformElement"],
      "A single scale value is uniform when the second component is defaulted."⟩,
    ⟨``translate_default_zero, .impl, s, f, "L27-L50", ["animate.AnimateTransformElement"],
      "Missing translate components default to 0."⟩,
    ⟨``parse_blank, .impl, s, f, "L62-L84", ["animate.AnimateTransformElement"],
      "Blank transform values parse to no numbers."⟩,
    ⟨``parse_matching_first, .impl, s, f, "L62-L84", ["animate.AnimateTransformElement"],
      "A transform function of the animated type is preferred."⟩,
    ⟨``parse_without_function, .impl, s, f, "L62-L84", ["animate.AnimateTransformElement"],
      "Without a function, the value is a plain number list."⟩,
    ⟨``function_name_injective, .impl, s, f, "L86-L97", ["animate.AnimateTransformElement"],
      "Each transform type has its own function name."⟩,
    ⟨``function_result_nonempty, .impl, s, f, "L99-L140", ["animate.AnimateTransformElement"],
      "Function-number parsing succeeds only with at least one number."⟩,
    ⟨``empty_range_whitespace, .impl, s, f, "L163-L174", [],
      "An empty character range is whitespace-only."⟩,
    ⟨``values_attribute_wins, .impl, s, f, "L176-L226", ["animate.ValueAttributes"],
      "A values list overrides from/to/by."⟩,
    ⟨``from_to_pair, .impl, s, f, "L176-L226", ["animate.ValueAttributes"],
      "from/to resolves to [from, to]."⟩,
    ⟨``to_animation_starts_at_base, .impl, s, f, "L176-L226", ["animate.ValueAttributes#1"],
      "A to-animation starts at the base value."⟩,
    ⟨``by_animation_adds, .impl, s, f, "L176-L226", ["animate.ValueAttributes#2"],
      "A by-animation ends at base + by."⟩,
    ⟨``add_transform_needs_operands, .impl, s, f, "L228-L253", ["animate.AnimateTransformElement"],
      "Transform addition needs both operands."⟩,
    ⟨``add_transform_length, .impl, s, f, "L228-L253", ["animate.AnimateTransformElement"],
      "Transform addition yields the expected arity."⟩,
    ⟨``add_translate_example, .impl, s, f, "L228-L253", ["animate.AnimateTransformElement"],
      "translate(10) + translate(5, 7) = translate(15, 7)."⟩,
    ⟨``add_scale_uniform_example, .impl, s, f, "L228-L253", ["animate.AnimateTransformElement"],
      "Uniform scales add as uniform scales."⟩,
    ⟨``implicit_by_uniform, .impl, s, f, "L255-L263", ["animate.AnimateTransformElement"],
      "A single by-scale value is uniform."⟩,
    ⟨``implicit_by_otherwise_zero, .impl, s, f, "L255-L263", [],
      "Other missing by components are 0."⟩,
    ⟨``zero_value_shape, .impl, s, f, "L265-L285", ["animate.AnimateTransformElement"],
      "The zero transform value has one zero per by component."⟩,
    ⟨``implicit_base_needs_base, .impl, s, f, "L287-L292", [],
      "The implicit base value is used only when a base value exists."⟩,
    ⟨``first_iteration_unchanged, .impl, s, f, "L294-L338", ["animate.AdditionAttributes"],
      "Accumulation does not change the first iteration."⟩,
    ⟨``no_accumulate_unchanged, .impl, s, f, "L294-L338", ["animate.AdditionAttributes"],
      "accumulate=none leaves the value unchanged."⟩,
    ⟨``accumulate_linear, .impl, s, f, "L294-L338", ["animate.AdditionAttributes"],
      "accumulate=sum adds k times the end-start delta."⟩,
    ⟨``accumulate_transform_length, .impl, s, f, "L340-L374", ["animate.AdditionAttributes"],
      "Transform accumulation pads to the longer component list."⟩,
    ⟨``discrete_index_in_range, .impl, s, f, "L376-L404", ["animate.AnimationAttributesAndProperties"],
      "Discrete animation picks a valid value index."⟩,
    ⟨``discrete_start, .impl, s, f, "L376-L404", [],
      "Discrete animation starts at the first value."⟩,
    ⟨``key_time_index_in_range, .impl, s, f, "L376-L404", ["animate.AnimationAttributesAndProperties"],
      "Discrete keyTimes lookup picks a valid value index."⟩,
    ⟨``key_time_example, .impl, s, f, "L376-L404", [],
      "Discrete keyTimes select the last key time not after the progress."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerTransformValues
