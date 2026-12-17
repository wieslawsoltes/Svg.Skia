import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §11.4 `stroke-dasharray` and `stroke-dashoffset`

  * an odd-length list is repeated to even length (`5,3,2` ≡ `5,3,2,5,3,2`);
  * a negative value is an error; a zero sum renders as `none` (solid);
  * `stroke-dashoffset` (may be negative) is the distance into the pattern to start;
  * the dash pattern is periodic with period `sum(dasharray)`.
  `dashOn ds off d` tells whether the point at distance `d` along the path is inside a dash.
-/

namespace SvgSkiaLean.Spec.Painting.Dashes
open SvgSkiaLean.Spec.Types.Numbers

inductive DashResult | solid | error | pattern (ds : List Rat)
  deriving Repr, DecidableEq

/-- Effective dash array of a `stroke-dasharray` value (`[]` = `none`). -/
def effectiveDashes (ds : List Rat) : DashResult :=
  if ds.isEmpty then .solid
  else if ds.any (· < 0) then .error
  else if ds.sum = 0 then .solid
  else .pattern (if ds.length % 2 = 1 then ds ++ ds else ds)

/-- `x mod P` for `P > 0`, valued in `[0, P)`. -/
def phase (P x : Rat) : Rat := x - P * ((x / P).floor : Rat)

/-- Walk the pattern: alternate dash (`on = true`) / gap entries. -/
def inDashAux : List Rat → Rat → Bool → Bool
  | [], _, _ => false
  | l :: ls, x, on => if x < l then on else inDashAux ls (x - l) (!on)

/-- Is distance `d` along the path inside a dash, for pattern `ds` and offset `off`? -/
def dashOn (ds : List Rat) (off d : Rat) : Bool := inDashAux ds (phase ds.sum (d + off)) true

theorem odd_list_repeated :
    effectiveDashes [5, 3, 2] = .pattern [5, 3, 2, 5, 3, 2] ∧
    effectiveDashes [5, 3] = .pattern [5, 3] := by
  simp only [effectiveDashes, List.isEmpty_cons, List.any_cons, List.any_nil, List.sum_cons,
    List.sum_nil, List.length_cons, List.length_nil, List.cons_append, List.nil_append]
  constructor <;> (repeat' split) <;> first | rfl | grind

/-- Every effective pattern has an even number of entries. -/
theorem effective_pattern_even (ds es : List Rat) (h : effectiveDashes ds = .pattern es) :
    es.length % 2 = 0 := by
  unfold effectiveDashes at h
  repeat' split at h
  all_goals (try cases h)
  all_goals (rename_i h1 ; first | (simp only [List.length_append]; omega) | omega)

/-- Negative entries are errors; an all-zero array renders solid. -/
theorem negative_and_zero_rules (a : Rat) (ha : a < 0) :
    effectiveDashes [a, 1] = .error ∧ effectiveDashes [0, 0] = .solid ∧
    effectiveDashes [] = .solid := by
  refine ⟨?_, ?_, rfl⟩
  · simp [effectiveDashes, ha]
  · simp only [effectiveDashes, List.isEmpty_cons, List.any_cons, List.any_nil, List.sum_cons,
      List.sum_nil]
    (repeat' split) <;> first | rfl | grind

/-- The phase lies in `[0, P)`. -/
theorem phase_range (P x : Rat) (hP : 0 < P) : 0 ≤ phase P x ∧ phase P x < P := by
  simp only [phase]
  have h1 := Rat.floor_le (x / P)
  have h2 := Rat.lt_floor_add_one (x / P)
  have e : x / P * P = x := Rat.div_mul_cancel (Rat.ne_of_gt hP)
  have m1 := Rat.mul_le_mul_of_nonneg_left h1 (Rat.le_of_lt hP)
  have m2 := Rat.mul_lt_mul_of_pos_left h2 hP
  simp only [Rat.intCast_add, Rat.intCast_one] at m2
  constructor <;> grind

/-- The phase is `P`-periodic. -/
theorem phase_periodic (P x : Rat) (hP : 0 < P) : phase P (x + P) = phase P x := by
  simp only [phase]
  have e : (x + P) / P = x / P + 1 := by
    have : P / P = 1 := by grind
    grind
  rw [e, Rat.floor_add_one]
  simp only [Rat.intCast_add, Rat.intCast_one]
  grind

/-- Dashing is periodic with period `sum(dasharray)`. -/
theorem dash_periodic (ds : List Rat) (off d : Rat) (hP : 0 < ds.sum) :
    dashOn ds off (d + ds.sum) = dashOn ds off d := by
  simp only [dashOn]
  have : d + ds.sum + off = (d + off) + ds.sum := by grind
  rw [this, phase_periodic _ _ hP]

/-- `stroke-dashoffset` shifts the pattern start: offset `o` at `d` = offset `0` at `d + o`. -/
theorem dash_offset_shift (ds : List Rat) (o d : Rat) : dashOn ds o d = dashOn ds 0 (d + o) := by
  simp only [dashOn]; congr 2; grind

/-- With zero offset the path starts inside the first dash (if it is non-empty). -/
theorem starts_with_dash (l : Rat) (ls : List Rat) (hl : 0 < l) :
    dashOn (l :: ls) 0 0 = true := by
  simp only [dashOn, List.sum_cons]
  have hp : phase (l + ls.sum) (0 + 0) = 0 := by
    simp only [phase]
    have : (0 + 0 : Rat) / (l + ls.sum) = ((0 : Int) : Rat) := by grind
    rw [this, Rat.floor_intCast]; grind
  rw [hp]; simp [inDashAux, hl]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let a := "spec:painting.html#StrokeProperties"
  let ids := ["painting.StrokeProperties", "property.stroke-dasharray"]
  [ ⟨``odd_list_repeated, .spec, s, a, "-", ids,
      "An odd-length dasharray is repeated: 5,3,2 = 5,3,2,5,3,2."⟩,
    ⟨``effective_pattern_even, .spec, s, a, "-", ids,
      "Every effective dash pattern has even length."⟩,
    ⟨``negative_and_zero_rules, .spec, s, a, "-", ids,
      "Negative dash values are errors; a zero-sum or empty array renders solid."⟩,
    ⟨``phase_range, .spec, s, a, "-", ids ++ ["property.stroke-dashoffset"],
      "The pattern phase lies in [0, sum)."⟩,
    ⟨``phase_periodic, .spec, s, a, "-", ids ++ ["property.stroke-dashoffset"],
      "The pattern phase is periodic in the pattern length."⟩,
    ⟨``dash_periodic, .spec, s, a, "-", ids,
      "Dashing repeats with period sum(dasharray)."⟩,
    ⟨``dash_offset_shift, .spec, s, a, "-", ["property.stroke-dashoffset"],
      "stroke-dashoffset (possibly negative) shifts the pattern start."⟩,
    ⟨``starts_with_dash, .spec, s, a, "-", ids,
      "With zero offset a stroke begins with the first dash."⟩ ]

end SvgSkiaLean.Spec.Painting.Dashes
