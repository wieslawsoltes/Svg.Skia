import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.11 `feComponentTransfer` (`feFuncR/G/B/A`)

  Transfer functions on a component `C ∈ [0, 1]` (non-premultiplied):
  * `identity`: `C' = C`; a missing `feFuncX` behaves as identity;
  * `table` (`v0..vn`): for `C < 1`, `k = ⌊C·n⌋`, `C' = vk + (C - k/n)·n·(vk+1 - vk)`; `C = 1 ↦ vn`;
    an empty table is the identity;
  * `discrete` (`v0..vn-1`): `C' = v⌊C·n⌋`, `C = 1 ↦ vn-1`;
  * `linear`: `slope·C + intercept` (defaults 1, 0);
  * `gamma`: `amplitude·C^exponent + offset` (defaults 1, 1, 0; the exponent is modelled as a
    natural number for exact evaluation).
-/

namespace SvgSkiaLean.Spec.Filters.ComponentTransfer

inductive TransferFn
  | identity
  | table (vs : List Rat)
  | discrete (vs : List Rat)
  | linear (slope intercept : Rat)
  | gamma (amplitude : Rat) (exponent : Nat) (offset : Rat)

def tableFn (vs : List Rat) (c : Rat) : Rat :=
  match vs with
  | [] => c
  | [v] => v
  | _ =>
    let n := vs.length - 1
    if 1 ≤ c then vs.getD n 0
    else
      let k := (c * n).floor.toNat
      vs.getD k 0 + (c - k / n) * n * (vs.getD (k + 1) 0 - vs.getD k 0)

def discreteFn (vs : List Rat) (c : Rat) : Rat :=
  match vs with
  | [] => c
  | _ =>
    let n := vs.length
    if 1 ≤ c then vs.getD (n - 1) 0 else vs.getD (c * n).floor.toNat 0

def apply : TransferFn → Rat → Rat
  | .identity, c => c
  | .table vs, c => tableFn vs c
  | .discrete vs, c => discreteFn vs c
  | .linear s i, c => s * c + i
  | .gamma a e o, c => a * c ^ e + o

/-- `SVG_FECOMPONENTTRANSFER_TYPE_*` codes. -/
def TransferFn.code : TransferFn → Nat
  | .identity => 1 | .table _ => 2 | .discrete _ => 3 | .linear .. => 4 | .gamma .. => 5

/-- Defaults are the identity: empty `tableValues`, `linear(1, 0)`, `gamma(1, 1, 0)`. -/
theorem defaults_identity (c : Rat) :
    apply (.table []) c = c ∧ apply (.discrete []) c = c ∧ apply (.linear 1 0) c = c ∧
    apply (.gamma 1 1 0) c = c := by
  simp only [apply, tableFn, discreteFn]; refine ⟨trivial, trivial, ?_, ?_⟩ <;> grind

theorem floor_small (x : Rat) (h0 : 0 ≤ x) (h1 : x < 1) : x.floor.toNat = 0 := by
  have a := (Rat.le_floor_iff (x := 0) (a := x)).mpr (by simpa using h0)
  have b := (Rat.floor_lt_iff (a := x) (x := 1)).mpr (by simpa using h1)
  omega

/-- A two-entry table `[a, b]` is the linear ramp `a + C·(b - a)` on `[0, 1]`; in particular
    `[0, 1]` is the identity and `[1, 0]` inverts. -/
theorem two_entry_table (a b c : Rat) (h0 : 0 ≤ c) (h1 : c ≤ 1) :
    tableFn [a, b] c = a + c * (b - a) := by
  simp only [tableFn, List.length_cons, List.length_nil]
  by_cases hc : 1 ≤ c
  · have : c = 1 := by grind
    subst this; simp
    grind
  · simp only [hc, ite_false]
    have hk : (c * ((0 + 1 + 1 - 1 : Nat) : Rat)).floor.toNat = 0 := by
      apply floor_small <;> simp <;> grind
    rw [hk]; simp; grind

theorem table_inversion (c : Rat) (h0 : 0 ≤ c) (h1 : c ≤ 1) :
    tableFn [0, 1] c = c ∧ tableFn [1, 0] c = 1 - c := by
  rw [two_entry_table _ _ _ h0 h1, two_entry_table _ _ _ h0 h1]; constructor <;> grind

/-- `table` hits the end values: `C = 0 ↦ v0`, `C = 1 ↦ vn`. -/
theorem table_endpoints (v0 v1 v2 : Rat) :
    tableFn [v0, v1, v2] 0 = v0 ∧ tableFn [v0, v1, v2] 1 = v2 := by
  simp only [tableFn, List.length_cons, List.length_nil]
  constructor
  · have : ¬ (1 : Rat) ≤ 0 := by grind
    simp only [this, ite_false]
    have hk : ((0 : Rat) * ((0 + 1 + 1 + 1 - 1 : Nat) : Rat)).floor.toNat = 0 := by
      apply floor_small <;> simp <;> grind
    rw [hk]; simp; grind
  · simp

/-- `discrete` is a step function: on `[0, 1/2)` a 2-step table gives `v0`, at 1 it gives `vn-1`. -/
theorem discrete_steps (a b c : Rat) (h0 : 0 ≤ c) (h1 : c < 1 / 2) :
    discreteFn [a, b] c = a ∧ discreteFn [a, b] 1 = b := by
  simp only [discreteFn, List.length_cons, List.length_nil]
  constructor
  · have hc : ¬ (1 ≤ c) := by grind
    simp only [hc, ite_false]
    have : (c * ((0 + 1 + 1 : Nat) : Rat)).floor.toNat = 0 := by
      apply floor_small <;> simp <;> grind
    rw [this]; simp
  · simp

theorem transfer_codes :
    [TransferFn.identity, .table [], .discrete [], .linear 1 0, .gamma 1 1 0].map TransferFn.code =
      [1, 2, 3, 4, 5] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#feComponentTransferElement"
  let ids := ["filters.feComponentTransferElement", "element.feComponentTransfer",
    "element.feFuncR", "element.feFuncG", "element.feFuncB", "element.feFuncA",
    "attribute.tableValues", "attribute.type"]
  [ ⟨``defaults_identity, .spec, s, a, "-",
      ids ++ ["filters.feComponentTransferElement#1", "attribute.slope", "attribute.intercept", "attribute.amplitude",
        "attribute.exponent", "attribute.offset"],
      "Empty tables, linear(1,0) and gamma(1,1,0) are identity transfer functions."⟩,
    ⟨``two_entry_table, .spec, s, a, "-", ids,
      "A two-entry table is the linear ramp between its values."⟩,
    ⟨``table_inversion, .spec, s, a, "-", ids, "tableValues 0 1 is identity, 1 0 inverts."⟩,
    ⟨``table_endpoints, .spec, s, a, "-", ids, "table maps 0 to v0 and 1 to vn."⟩,
    ⟨``discrete_steps, .spec, s, a, "-", ids, "discrete is a step function ending at vn-1."⟩,
    ⟨``transfer_codes, .spec, s, "spec:filters.html#InterfaceSVGComponentTransferFunctionElement",
      "-", ["filters.InterfaceSVGComponentTransferFunctionElement",
        "filters.InterfaceSVGFEComponentTransferElement", "filters.InterfaceSVGFEFuncRElement",
        "filters.InterfaceSVGFEFuncGElement", "filters.InterfaceSVGFEFuncBElement",
        "filters.InterfaceSVGFEFuncAElement"],
      "SVG_FECOMPONENTTRANSFER_TYPE_* codes are 1..5."⟩ ]

end SvgSkiaLean.Spec.Filters.ComponentTransfer
