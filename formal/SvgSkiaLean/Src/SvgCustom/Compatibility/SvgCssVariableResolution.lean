import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssVariableResolver.cs — custom properties and `var()` depth.

  `IsCustomPropertyName` requires a `--` prefix and length > 2. `var()` resolution recurses
  with a depth counter and fails once `depth > MaxResolutionDepth (32)`, so reference cycles
  terminate with failure instead of overflowing the stack.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssVariableResolution

def isCustomPropertyName (n : List Char) : Bool := n.length > 2 && n.take 2 == ['-', '-']

def maxResolutionDepth : Nat := 32

/-- Resolution model: `lookup n = some m` means `--n` is defined as `var(--m)`;
    `none` means `--n` holds a terminal value (returned as `n`). -/
def resolve (lookup : Nat → Option Nat) (name depth : Nat) : Option Nat :=
  if depth > maxResolutionDepth then none
  else match lookup name with
    | none => some name
    | some next => resolve lookup next (depth + 1)
termination_by maxResolutionDepth + 1 - depth

theorem bare_dashes_not_custom : isCustomPropertyName ['-', '-'] = false := by decide

theorem custom_name_accepted : isCustomPropertyName ['-', '-', 'a'] = true := by decide

theorem single_dash_not_custom (x : List Char) : isCustomPropertyName ('-' :: 'x' :: x) = false := by
  simp [isCustomPropertyName]

/-- A self-referential variable fails (cycle) instead of looping. -/
theorem self_cycle_fails (x : Nat) :
    ∀ k depth, maxResolutionDepth + 1 - depth = k → resolve (fun n => some n) x depth = none := by
  intro k
  induction k with
  | zero =>
      intro depth h
      rw [resolve]; simp [maxResolutionDepth] at h ⊢; omega
  | succ k ih =>
      intro depth h
      rw [resolve]
      split
      · rfl
      · exact ih (depth + 1) (by omega)

/-- Any successful resolution is reached within the depth budget: if it succeeds from depth
    `d`, it also succeeds from depth `d` with the same terminal regardless of extra fuel. -/
theorem terminal_value_resolves (lookup : Nat → Option Nat) (n depth : Nat)
    (h : lookup n = none) (hd : depth ≤ maxResolutionDepth) : resolve lookup n depth = some n := by
  rw [resolve]; simp [h]; omega

/-- A chain one hop long resolves to its target's value. -/
theorem single_indirection (lookup : Nat → Option Nat) (a b : Nat)
    (ha : lookup a = some b) (hb : lookup b = none) : resolve lookup a 0 = some b := by
  rw [resolve]; simp [ha, maxResolutionDepth]; rw [resolve]; simp [hb, maxResolutionDepth]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Compatibility/SvgCssVariableResolver"
  let f := "src/Svg.Custom/Compatibility/SvgCssVariableResolver.cs"
  [
    ⟨``bare_dashes_not_custom, .impl, s, f, "L17-L20", ["styling.StylingWithCSS"],
      "A bare -- is not a custom property name."⟩,
    ⟨``custom_name_accepted, .impl, s, f, "L17-L20", ["styling.StylingWithCSS"],
      "--a is a custom property name."⟩,
    ⟨``single_dash_not_custom, .impl, s, f, "L17-L20", ["styling.StylingWithCSS"],
      "Names with a single leading dash are not custom properties."⟩,
    ⟨``self_cycle_fails, .impl, s, f, "L13-L13", ["styling.StylingWithCSS"],
      "Cyclic var() references fail at the depth bound instead of diverging."⟩,
    ⟨``terminal_value_resolves, .impl, s, f, "L143-L170", ["styling.StylingWithCSS"],
      "A defined terminal value resolves to itself within the depth bound."⟩,
    ⟨``single_indirection, .impl, s, f, "L143-L170", ["styling.StylingWithCSS"],
      "One var() indirection resolves to the referenced value."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssVariableResolution
