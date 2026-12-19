import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.3 Real number precision: high-quality viewers

  Conforming High-Quality SVG Viewers must use at least double precision (53-bit significand)
  for intermediate calculations such as coordinate transformations. Rounding a non-negative
  integer to a `p`-bit significand is exact below `2^p`; a double-precision pipeline thus keeps
  every integer coordinate below `2^53` exact, where single precision (24 bits) already loses
  `2^24 + 1`.
-/

namespace SvgSkiaLean.Spec.Types.Precision

def bits (n : Nat) : Nat := if n = 0 then 0 else n.log2 + 1

/-- Round toward zero to a `p`-bit significand. -/
def roundToBits (p n : Nat) : Nat :=
  if bits n ≤ p then n else n / 2 ^ (bits n - p) * 2 ^ (bits n - p)

def singleBits : Nat := 24
def doubleBits : Nat := 53

/-- Precision requirement for intermediate calculations. -/
def hqConforms (p : Nat) : Bool := doubleBits ≤ p

theorem exact_below_power (p n : Nat) (h : n < 2 ^ p) : roundToBits p n = n := by
  unfold roundToBits bits
  by_cases hn : n = 0
  · simp [hn]
  · have := (Nat.log2_lt hn).mpr h
    have h2 : n.log2 + 1 ≤ p := by omega
    simp [hn, h2]

theorem hq_double_precision (p n : Nat) (hp : hqConforms p = true) (hn : n < 2 ^ 53) :
    roundToBits p n = n := by
  have hp' : 53 ≤ p := of_decide_eq_true hp
  exact exact_below_power p n (Nat.lt_of_lt_of_le hn (Nat.pow_le_pow_right (by decide) hp'))

theorem single_precision_insufficient :
    roundToBits singleBits (2 ^ 24 + 1) = 2 ^ 24 ∧ roundToBits doubleBits (2 ^ 24 + 1) = 2 ^ 24 + 1 ∧
    hqConforms singleBits = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:types.html#Precision"
  [ ⟨``hq_double_precision, .spec, "Spec/Types", a, "-", ["types.Precision#1"],
      "A double-precision pipeline keeps every integer coordinate below 2^53 exact."⟩,
    ⟨``single_precision_insufficient, .spec, "Spec/Types", a, "-", ["types.Precision#1"],
      "Single precision loses 2^24+1, so it does not meet the high-quality requirement."⟩ ]

end SvgSkiaLean.Spec.Types.Precision
