import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — CSS lengths, factors, angles, math functions

  `TryParseCssLengthOrDefault`, `TryParseCssLength`, `IsCssLengthValue`, `TryParseCssLengthToken`,
  `TryParseCssFactorOrDefault`, `TryParseCssFactorToken`, `TryParseCssAngleOrDefault`,
  `TryParseCssAngleToken`, `TryEvaluateCssMath`, `StartsWithCssMathFunction`,
  `InterpolateColorMatrices`. Number parsing (`float.TryParse`) and unit conversion are abstract;
  angles are carried in turns (`rad` has no rational turn value and stays symbolic).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssUnits

inductive Kind
  | number
  | length
  | angle
  deriving DecidableEq, Repr

structure CalcValue where
  value : Rat
  kind : Kind
  deriving DecidableEq, Repr

/-- `IsCssLengthValue`: a length, or the number zero (`|v| ≤ float.Epsilon`, i.e. `0` for floats
    that are not subnormal). -/
def isLength (v : CalcValue) : Bool := v.kind == .length || (v.kind == .number && v.value == 0)

theorem is_length_iff (v : CalcValue) : isLength v = true ↔ v.kind = .length ∨ (v.kind = .number ∧ v.value = 0) := by
  simp [isLength]

/-- `TryParseCssLengthToken`: a plain number, else a unit that is neither `%` nor empty. -/
inductive UnitTok
  | pct (v : Rat)
  | empty
  | dim (device : Option Rat)

def lengthToken (num : Option Rat) (unit : UnitTok) : Option CalcValue :=
  match num with
  | some n => some ⟨n, .number⟩
  | none => match unit with
    | .dim (some d) => some ⟨d, .length⟩
    | _ => none

/-- Percentages are never filter lengths. -/
theorem percentage_not_length (v : Rat) : lengthToken none (.pct v) = none := rfl

/-- `TryParseCssLength`: math function first; a math-looking value that fails is invalid. -/
def parseLength (mathVal : Option CalcValue) (startsMath : Bool) (token : Option CalcValue) (allowUnitless : Bool) :
    Option Rat :=
  match mathVal with
  | some c => if allowUnitless || isLength c then some c.value else none
  | none => if startsMath then none else
    match token with
    | some t => if allowUnitless || isLength t then some t.value else none
    | none => none

/-- Under CSS rules a non-zero unitless number is not a length; attribute rules accept it. -/
theorem unitless_rules (n : Rat) (hn : n ≠ 0) :
    parseLength none false (some ⟨n, .number⟩) false = none ∧
    parseLength none false (some ⟨n, .number⟩) true = some n ∧
    parseLength none false (some ⟨0, .number⟩) false = some 0 := by
  simp [parseLength, isLength, hn]

/-- A value that starts like `calc(`/`min(`/… but does not evaluate is invalid (no token fallback). -/
theorem failed_math_invalid (t : Option CalcValue) (b : Bool) : parseLength none true t b = none := rfl

/-- `TryParseCssLengthOrDefault`. -/
def lengthOrDefault (blank : Bool) (dflt : Rat) (parsed : Option Rat) : Option Rat :=
  if blank then some dflt else parsed

theorem length_or_default_blank (d : Rat) (p : Option Rat) : lengthOrDefault true d p = some d ∧
    lengthOrDefault false d p = p := ⟨rfl, rfl⟩

/-- `TryParseCssFactorToken`: `n%` is `n / 100`. -/
def factorToken (num : Option Rat) (percent : Bool) : Option CalcValue :=
  num.map fun n => ⟨if percent then n / 100 else n, .number⟩

theorem percent_factor (n : Rat) : factorToken (some n) true = some ⟨n / 100, .number⟩ ∧
    factorToken (some n) false = some ⟨n, .number⟩ := ⟨rfl, rfl⟩

/-- `TryParseCssFactorOrDefault`. -/
def factorOrDefault (blank : Bool) (dflt : Rat) (allowNegative clamp : Bool) (mathVal : Option CalcValue)
    (startsMath : Bool) (token : Option CalcValue) : Option Rat :=
  if blank then some dflt else
  let fin (f : Rat) : Option Rat :=
    if !allowNegative && f < 0 then none
    else some (if clamp then (if f ≤ 0 then 0 else if 1 ≤ f then 1 else f) else f)
  match mathVal with
  | some c => fin c.value
  | none => if startsMath then none else
    match token with
    | some t => fin t.value
    | none => none

theorem factor_clamped (b an : Bool) (d : Rat) (c : Option CalcValue) (sm : Bool) (t : Option CalcValue) (r : Rat)
    (hb : b = false) (h : factorOrDefault b d an true c sm t = some r) : 0 ≤ r ∧ r ≤ 1 := by
  subst hb
  simp only [factorOrDefault, Bool.false_eq_true, ite_false] at h
  repeat' split at h
  all_goals (try simp only [Option.some.injEq, reduceCtorEq] at h)
  all_goals (first | (subst h; grind) | grind)

/-- Angle units, checked in this order: `deg`, `grad`, `rad`, `turn`. -/
inductive AngleUnit
  | deg | grad | rad | turn | none
  deriving DecidableEq, Repr

def endsWithCI (l : List Char) (suf : List Char) : Bool :=
  (l.reverse.take suf.length).map Char.toLower == suf.reverse

def angleUnit (l : List Char) : AngleUnit :=
  if endsWithCI l "deg".toList then .deg else if endsWithCI l "grad".toList then .grad
  else if endsWithCI l "rad".toList then .rad else if endsWithCI l "turn".toList then .turn else .none

/-- `grad` is recognised before `rad` (so `100grad` is not read as radians). -/
theorem grad_before_rad (s : List Char) : angleUnit (s ++ "grad".toList) = .grad := by
  simp [angleUnit, endsWithCI]

/-- Turns per unit (`rad` has no rational value). -/
def turnsPer : AngleUnit → Option Rat
  | .deg => some (1 / 360) | .grad => some (1 / 400) | .turn => some 1 | .rad => none | .none => some (1 / 360)

/-- `TryParseCssAngleOrDefault`: a unitless number is read as degrees. -/
theorem angle_unit_vectors :
    turnsPer (angleUnit "90deg".toList) = some (1 / 360) ∧ angleUnit "100GRAD".toList = .grad ∧
    angleUnit "1.5rad".toList = .rad ∧ angleUnit "0.25turn".toList = .turn ∧
    angleUnit "45".toList = .none ∧
    (90 : Rat) * (1 / 360) = 100 * (1 / 400) ∧ (100 : Rat) * (1 / 400) = (1 / 4) * 1 := by
  decide +kernel

/-- `StartsWithCssMathFunction` (on the left-trimmed text). -/
def startsMath (l : List Char) : Bool :=
  let t := (l.dropWhile Char.isWhitespace).map Char.toLower
  t.take 5 == "calc(".toList || t.take 4 == "min(".toList || t.take 4 == "max(".toList ||
    t.take 6 == "clamp(".toList

theorem starts_math_prefix (s : List Char) :
    startsMath ("calc(".toList ++ s) = true ∧ startsMath ("MAX(".toList ++ s) = true := by
  simp [startsMath]

/-- `TryEvaluateCssMath`: the calc parser runs only on math-looking values. -/
def evaluateMath (l : List Char) (parser : List Char → Option CalcValue) : Option CalcValue :=
  if startsMath l then parser l else none

theorem evaluate_requires_math (l : List Char) (p : List Char → Option CalcValue) (v : CalcValue)
    (h : evaluateMath l p = some v) : startsMath l = true ∧ p l = some v := by
  unfold evaluateMath at h; split at h <;> simp_all

/-- `InterpolateColorMatrices`: `from + (to - from) * amount`, entrywise. -/
def interpolate (a b : List Rat) (t : Rat) : List Rat := List.zipWith (fun x y => x + (y - x) * t) a b

theorem interpolate_endpoints (a b : List Rat) (h : a.length = b.length) :
    interpolate a b 0 = a ∧ interpolate a b 1 = b := by
  induction a generalizing b with
  | nil => cases b <;> simp_all [interpolate]
  | cons x xs ih =>
    cases b with
    | nil => simp at h
    | cons y ys =>
      obtain ⟨h0, h1⟩ := ih ys (by simpa using h)
      simp only [interpolate] at h0 h1 ⊢
      simp only [List.zipWith_cons_cons, h0, h1, List.cons.injEq, and_true]
      constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``is_length_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L218-L222", [],
      "IsCssLengthValue accepts lengths and the number zero."⟩,
    ⟨``percentage_not_length, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L224-L255", [],
      "Percentages are not CSS filter lengths."⟩,
    ⟨``unitless_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L193-L216", [],
      "Non-zero unitless numbers are lengths only under attribute rules; zero always is."⟩,
    ⟨``failed_math_invalid, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L193-L216", [],
      "A math function that does not evaluate makes the length invalid."⟩,
    ⟨``length_or_default_blank, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L182-L191", [],
      "A blank length argument takes the default."⟩,
    ⟨``percent_factor, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L308-L330", [],
      "A percentage factor is divided by 100."⟩,
    ⟨``factor_clamped, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L257-L306", [],
      "Clamped factor arguments lie in [0, 1]."⟩,
    ⟨``grad_before_rad, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L367-L406", [],
      "The grad suffix is recognised before rad."⟩,
    ⟨``angle_unit_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L332-L365", [],
      "deg, grad, rad and turn suffixes are recognised; 90deg = 100grad = 0.25turn; unitless means degrees."⟩,
    ⟨``starts_math_prefix, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L421-L428", [],
      "calc( and MAX( prefixes start a CSS math function (case-insensitive)."⟩,
    ⟨``evaluate_requires_math, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part03.cs", "L408-L419", [],
      "TryEvaluateCssMath only evaluates values that start with a math function."⟩,
    ⟨``interpolate_endpoints, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L16-L25", [],
      "InterpolateColorMatrices yields the source matrix at 0 and the target matrix at 1."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssUnits
