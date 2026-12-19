import SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderErrorPrefix

/-!
  # src/Svg.Custom/Paths/SvgPathBuilder.cs — `CountValidSegments`: the valid prefix is kept

  Monotonicity of the first-error truncation, and the concrete vectors shared with the C# tests.
-/

namespace SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderErrorPrefixMonotone

open SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderErrorPrefix

/-- Appending path data never removes a segment that was already rendered: the segments of the
    commands before an error are always kept. -/
theorem count_monotone :
    ∀ (len : Nat) (cmd : Option Char) (l s : List Item), l.length ≤ len →
      count cmd l ≤ count cmd (l ++ s) := by
  intro len
  induction len with
  | zero =>
    intro cmd l s hl
    have : l = [] := List.eq_nil_of_length_eq_zero (by omega)
    subst this; simp [count]
  | succ len ih =>
    intro cmd l s hl
    match l with
    | [] => simp [count]
    | y :: ys =>
      simp only [List.cons_append]
      have hys : ys.length ≤ len := by simp at hl; omega
      match y with
      | .junk => simp [count]
      | .letter c =>
        rw [count.eq_def, count.eq_def]
        simp only
        split
        · simp
        · split
          · simp
          · split
            · have := ih (some c) ys s hys; omega
            · rename_i n _
              split
              · simp
              · rename_i r h1
                have hr := scan_group_shrinks c 0 n _ _ h1
                have h2 := scan_group_append c 0 (n + 1) ys s r h1
                split
                · simp_all
                · rename_i r2 h3
                  rw [h2] at h3; simp at h3; subst h3
                  have := ih (some c) r s (by omega); omega
      | .atom num fl =>
        rw [count.eq_def, count.eq_def]
        simp only
        split
        · simp
        · split
          · rename_i c _ n _
            split
            · simp
            · rename_i r h1
              have hr := scan_group_shrinks c 0 n _ _ h1
              have h2 := scan_group_append c 0 (n + 1) (.atom num fl :: ys) s r h1
              simp only [List.cons_append] at h2
              split
              · simp_all
              · rename_i r2 h3
                rw [h2] at h3; simp at h3; subst h3
                simp at hr
                have := ih (some c) r s (by omega); omega
          · simp

/-! Concrete vectors, mirrored by `tests/Svg.Model.UnitTests/SvgPathBuilderErrorProcessingTests.cs`
    (`n` a number atom, `f` an atom that lexes as a number and as a flag, `d` a non-flag digit). -/

private def L (c : Char) : Item := .letter c
private def n : Item := .atom true false
private def f : Item := .atom true true

/-- `M 10 10 L 20 20 X L 50 50` → 2, `M 10 10 L 20 20 30` → 2, `L 10 10 L 20 20` → 0,
    `M 10 10 Z 5 L 20 20` → 2, `M 10 10 Z L 20 20` → 3, `M10,10 20 20 30 30` → 3, and an arc with
    flag `6` (`a25,25 0 6 0 -25,25`) is an error after `M h` → 2. -/
theorem error_prefix_vectors :
    count none [L 'M', n, n, L 'L', n, n, L 'X', L 'L', n, n] = 2 ∧
    count none [L 'M', n, n, L 'L', n, n, n] = 2 ∧
    count none [L 'L', n, n, L 'L', n, n] = 0 ∧
    count none [L 'M', n, n, L 'Z', n, L 'L', n, n] = 2 ∧
    count none [L 'M', n, n, L 'Z', L 'L', n, n] = 3 ∧
    count none [L 'M', n, n, n, n, n, n] = 3 ∧
    count none [L 'M', n, n, L 'h', n, L 'a', n, n, f, n, f, n, n, L 'z'] = 2 ∧
    count none [L 'M', n, n, L 'h', n, L 'a', n, n, f, f, f, n, n, L 'z'] = 4 := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPathBuilder"
  let file := "src/Svg.Custom/Paths/SvgPathBuilder.cs"
  [ ⟨``count_monotone, .impl, s, file, "L107-L150",
      ["implnote.PathElementImplementationNotes#2", "paths.PathDataBNF"],
      "Appending path data never drops segments rendered before it (the valid prefix is kept)."⟩,
    ⟨``error_prefix_vectors, .impl, s, file, "L85-L93",
      ["implnote.PathElementImplementationNotes#2", "implnote.PathElementImplementationNotes#3",
       "implnote.PathElementImplementationNotes#7"],
      "Parse truncates to CountValidSegments on the unit-test vectors (unknown letter, odd args, Z then number, bad arc flag)."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderErrorPrefixMonotone
