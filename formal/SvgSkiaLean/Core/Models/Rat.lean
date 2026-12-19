/-!
  # SvgSkiaLean.Core.Models.Rat

  Exact rational helpers. All geometry in the suite is modelled over `Rat` so that
  algebraic identities (matrix associativity, inverse correctness, viewBox mapping)
  are proved exactly; IEEE-754 divergence is handled separately in `FloatModel`.
-/

namespace SvgSkiaLean.Core.Models.Rat

def rmin (a b : Rat) : Rat := if a ≤ b then a else b
def rmax (a b : Rat) : Rat := if a ≤ b then b else a

theorem rmin_le_left (a b : Rat) : rmin a b ≤ a := by
  unfold rmin; split <;> grind

theorem rmin_le_right (a b : Rat) : rmin a b ≤ b := by
  unfold rmin; split <;> grind

theorem le_rmax_left (a b : Rat) : a ≤ rmax a b := by
  unfold rmax; split <;> grind

theorem le_rmax_right (a b : Rat) : b ≤ rmax a b := by
  unfold rmax; split <;> grind

theorem rmin_comm (a b : Rat) : rmin a b = rmin b a := by
  unfold rmin; split <;> split <;> grind

theorem rmax_comm (a b : Rat) : rmax a b = rmax b a := by
  unfold rmax; split <;> split <;> grind

theorem rmin_assoc (a b c : Rat) : rmin (rmin a b) c = rmin a (rmin b c) := by
  unfold rmin; repeat' split <;> grind

theorem rmax_assoc (a b c : Rat) : rmax (rmax a b) c = rmax a (rmax b c) := by
  unfold rmax; repeat' split <;> grind

theorem rmin_self (a : Rat) : rmin a a = a := by unfold rmin; simp
theorem rmax_self (a : Rat) : rmax a a = a := by unfold rmax; simp

theorem rmin_le_rmax (a b : Rat) : rmin a b ≤ rmax a b := by
  unfold rmin rmax; split <;> grind

/-- Clamp to `[lo, hi]`. -/
def clamp (lo hi x : Rat) : Rat := rmax lo (rmin hi x)

theorem clamp_ge (lo hi x : Rat) : lo ≤ clamp lo hi x := le_rmax_left _ _

theorem clamp_le {lo hi : Rat} (h : lo ≤ hi) (x : Rat) : clamp lo hi x ≤ hi := by
  unfold clamp rmax rmin; repeat' split <;> grind

theorem clamp_idem {lo hi : Rat} (h : lo ≤ hi) (x : Rat) :
    clamp lo hi (clamp lo hi x) = clamp lo hi x := by
  unfold clamp rmax rmin; repeat' split <;> grind

theorem clamp_of_mem {lo hi x : Rat} (h1 : lo ≤ x) (h2 : x ≤ hi) : clamp lo hi x = x := by
  unfold clamp rmax rmin; repeat' split <;> grind

end SvgSkiaLean.Core.Models.Rat
