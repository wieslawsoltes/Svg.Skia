import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §8.3.1 Path data: the `+` notation

  In the path data grammar, `+` means one or more of the given parameter group are required;
  e.g. `lineto-argument-sequence ::= coordinate-pair+`. A `+`-repeated group of arity `n`
  therefore accepts an argument list exactly when it is non-empty and splits into whole groups.
-/

namespace SvgSkiaLean.Spec.Paths.PathDataGeneralInformation

/-- Parse `group+` where a group is `n` numbers. -/
def plusGroups (n : Nat) (args : List Rat) : Option (List (List Rat)) :=
  if args ≠ [] ∧ args.length % n = 0 then some (List.ofFn fun (i : Fin (args.length / n)) =>
    (args.drop (i.val * n)).take n) else none

theorem plus_requires_one_or_more (n : Nat) (hn : 0 < n) (args : List Rat) :
    ((plusGroups n args).isSome ↔ (args ≠ [] ∧ args.length % n = 0)) ∧
    plusGroups n [] = none ∧
    ∀ gs, plusGroups n args = some gs → 1 ≤ gs.length := by
  refine ⟨by unfold plusGroups; split <;> simp_all, by simp [plusGroups], fun gs h => ?_⟩
  unfold plusGroups at h
  split at h
  · rename_i hc
    cases h
    simp only [List.length_ofFn]
    have hl : 0 < args.length := List.length_pos_iff.mpr hc.1
    have : n ≤ args.length := by
      have := Nat.mod_add_div args.length n
      rcases Nat.eq_zero_or_pos (args.length / n) with h0 | h0
      · rw [h0, hc.2] at this; omega
      · exact Nat.le_trans (Nat.le_mul_of_pos_right n h0) (by omega)
    exact Nat.div_pos this hn
  · cases h

theorem lineto_examples :
    plusGroups 2 [20, 20] = some [[20, 20]] ∧ plusGroups 2 [20, 20, 30] = none ∧
    plusGroups 2 [1, 2, 3, 4] = some [[1, 2], [3, 4]] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:paths.html#PathDataGeneralInformation"
  [ ⟨``plus_requires_one_or_more, .spec, "Spec/Paths", a, "-", ["paths.PathDataGeneralInformation#1"],
      "A + group requires at least one complete parameter group."⟩,
    ⟨``lineto_examples, .spec, "Spec/Paths", a, "-", ["paths.PathDataGeneralInformation#1"],
      "coordinate-pair+ accepts whole pairs only, at least one."⟩ ]

end SvgSkiaLean.Spec.Paths.PathDataGeneralInformation
