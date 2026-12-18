import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextColorMatrix

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs — component transfer, general theorems

  `SvgSceneFilterContextColorMatrix.lean` models the `feComponentTransfer` functions with sample
  entries. These theorems hold for every table and every channel value:

  * `Discrete` always reads an entry inside a non-empty table (the index is clamped to `n - 1`),
    always writes a byte, and a one-entry table maps every input to that entry;
  * `Linear` with slope 1 and intercept 0 is the identity on bytes, and every transfer output is a
    byte.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextTransferGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextColorMatrix

/-- The discrete index is always inside a non-empty table. -/
theorem discrete_index_lt (vs : List Rat) (hne : vs ≠ []) (i : Nat) :
    min (((i : Rat) / 255 * vs.length).floor.toNat) (vs.length - 1) < vs.length := by
  have : 0 < vs.length := List.length_pos_iff.mpr hne
  omega

/-- `Discrete` writes a byte for every table and input. -/
theorem discrete_range (vs : List Rat) (i : Nat) : 0 ≤ discrete vs i ∧ discrete vs i ≤ 255 :=
  byte_range _

/-- A one-entry table maps every input to that entry. -/
theorem discrete_single (v : Rat) (i : Nat) : discrete [v] i = byteOf (255 * v) := by
  unfold discrete
  simp

/-- `Linear` with slope 1 and intercept 0 is the identity on bytes. -/
theorem linear_identity (i : Nat) (hi : i ≤ 255) : linear 1 0 i = i := by
  unfold linear byteOf
  simp only [Rat.one_mul, Rat.mul_zero, Rat.add_zero]
  have h0 : ¬ ((i : Rat) < 0) := Rat.not_lt.mpr (Rat.natCast_nonneg)
  have h1 : ¬ ((255 : Rat) < i) := Rat.not_lt.mpr (by exact_mod_cast hi)
  simp only [h0, h1, ite_false]
  have : ((i : Nat) : Rat) = ((i : Int) : Rat) := rfl
  rw [this, Rat.floor_intCast]

/-- `Linear` writes a byte for every slope, intercept and input. -/
theorem linear_range (s o : Rat) (i : Nat) : 0 ≤ linear s o i ∧ linear s o i ≤ 255 := byte_range _

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  let f := "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs"
  let r := ["filters.feComponentTransferElement"]
  [ ⟨``discrete_index_lt, .impl, s, f, "L141-L160", r,
      "Discrete always reads an entry inside a non-empty table."⟩,
    ⟨``discrete_range, .impl, s, f, "L141-L160", r, "Discrete writes a byte for every table and input."⟩,
    ⟨``discrete_single, .impl, s, f, "L141-L160", r, "A one-entry discrete table is constant."⟩,
    ⟨``linear_identity, .impl, s, f, "L162-L173", r, "Linear with slope 1, intercept 0 is the identity on bytes."⟩,
    ⟨``linear_range, .impl, s, f, "L162-L173", r, "Linear writes a byte for every input."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextTransferGeneral
