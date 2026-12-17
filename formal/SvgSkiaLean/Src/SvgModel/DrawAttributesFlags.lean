import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/DrawAttributes.cs — `DrawAttributes.Has` flag test.

  `Has(attributes, flag) = (attributes & flag) == flag`: every bit of `flag` is set.
  `ignoreAttributes.Has(X)` is how the compiler and renderer skip opacity/filter/clip/mask.
-/

namespace SvgSkiaLean.Src.SvgModel.DrawAttributesFlags

def has (attributes flag : Nat) : Bool := (attributes &&& flag) == flag

theorem has_none (a : Nat) : has a 0 = true := by simp [has]

theorem has_self (a : Nat) : has a a = true := by simp [has]

/-- Adding a flag makes it present. -/
theorem has_after_or (a f : Nat) : has (a ||| f) f = true := by
  simp only [has, beq_iff_eq]
  apply Nat.eq_of_testBit_eq; intro i
  simp only [Nat.testBit_and, Nat.testBit_or]
  cases a.testBit i <;> cases f.testBit i <;> rfl

/-- Adding other flags never removes a present one. -/
theorem has_monotone (a b f : Nat) (h : has a f = true) : has (a ||| b) f = true := by
  simp only [has, beq_iff_eq] at h ⊢
  apply Nat.eq_of_testBit_eq; intro i
  have hi := congrArg (fun x => x.testBit i) h
  simp only [Nat.testBit_and, Nat.testBit_or] at hi ⊢
  cases ha : a.testBit i <;> cases hb : b.testBit i <;> cases hf : f.testBit i <;> simp_all

/-- Testing a combined flag requires both parts. -/
theorem has_combined (a f g : Nat) (hf : has a f = true) (hg : has a g = true) : has a (f ||| g) = true := by
  simp only [has, beq_iff_eq] at hf hg ⊢
  apply Nat.eq_of_testBit_eq; intro i
  have h1 := congrArg (fun x => x.testBit i) hf
  have h2 := congrArg (fun x => x.testBit i) hg
  simp only [Nat.testBit_and, Nat.testBit_or] at h1 h2 ⊢
  cases ha : a.testBit i <;> cases hf' : f.testBit i <;> cases hg' : g.testBit i <;> simp_all

/-- The individual attribute flags are distinct single bits (Opacity=4, Filter=8, ClipPath=16, Mask=32). -/
theorem flags_independent : has 4 8 = false ∧ has 8 16 = false ∧ has 16 32 = false ∧ has (4 ||| 32) 8 = false := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/DrawAttributes"
  let f := "src/Svg.Model/DrawAttributes.cs"
  [
    ⟨``has_none, .impl, s, f, "L25-L26", [], "Every attribute set has None."⟩,
    ⟨``has_self, .impl, s, f, "L25-L26", [], "A flag set has itself."⟩,
    ⟨``has_after_or, .impl, s, f, "L25-L26", [], "A flag added with | is present."⟩,
    ⟨``has_monotone, .impl, s, f, "L25-L26", [], "Adding flags never removes a present flag."⟩,
    ⟨``has_combined, .impl, s, f, "L25-L26", [], "A combined flag is present when both parts are."⟩,
    ⟨``flags_independent, .impl, s, f, "L7-L20", [], "Ignoring one attribute never ignores another."⟩ ]

end SvgSkiaLean.Src.SvgModel.DrawAttributesFlags
