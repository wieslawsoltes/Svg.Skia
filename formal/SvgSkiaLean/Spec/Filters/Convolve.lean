import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # SVG 1.1 §15.13 `feConvolveMatrix` and §15.20 `feMorphology`

  `COLOR(X,Y) = (Σ_{I<orderY} Σ_{J<orderX} SRC(X-targetX+J, Y-targetY+I) ·
                  K[orderX-J-1, orderY-I-1]) / divisor + bias·ALPHA(X,Y)`
  (the kernel is rotated by 180°, i.e. a true convolution). Defaults: `order = 3`,
  `targetX = ⌊orderX/2⌋`, `divisor = Σ K` or `1` if that sum is 0 (an explicit 0 is an error),
  `bias = 0`. `edgeMode` extends the image by duplicating, wrapping or zero padding.
  `feMorphology`: `erode` / `dilate` take the min / max over the `(2r+1)` window.
-/

namespace SvgSkiaLean.Spec.Filters.Convolve
open SvgSkiaLean.Core.Models.Rat

def sumRange (n : Nat) (f : Nat → Rat) : Rat := ((List.range n).map f).sum

structure Kernel where
  orderX : Nat
  orderY : Nat
  /-- `K[col, row]` read from the row-major `kernelMatrix`. -/
  k : Nat → Nat → Rat

def Kernel.sum (K : Kernel) : Rat := sumRange K.orderY (fun i => sumRange K.orderX (fun j => K.k j i))

/-- Default divisor. -/
def defaultDivisor (K : Kernel) : Rat := if K.sum = 0 then 1 else K.sum

def defaultTarget (order : Nat) : Nat := order / 2

def convolve (K : Kernel) (tx ty : Int) (divisor bias : Rat) (src alpha : Int → Int → Rat)
    (x y : Int) : Rat :=
  sumRange K.orderY (fun i => sumRange K.orderX (fun j =>
    src (x - tx + j) (y - ty + i) * K.k (K.orderX - j - 1) (K.orderY - i - 1))) / divisor +
  bias * alpha x y

theorem default_target_in_range (o : Nat) (h : 0 < o) : defaultTarget o < o ∧ defaultTarget 3 = 1 :=
  ⟨Nat.div_lt_self h (by decide), rfl⟩

theorem default_divisor_nonzero (K : Kernel) : defaultDivisor K ≠ 0 := by
  unfold defaultDivisor; split <;> grind

/-- The 3×3 neighbourhood of the specification's worked example. -/
def exampleImage (x y : Int) : Rat :=
  match x, y with
  | 0, 0 => 0 | 1, 0 => 20 | 2, 0 => 40
  | 0, 1 => 100 | 1, 1 => 120 | 2, 1 => 140
  | 0, 2 => 200 | 1, 2 => 220 | 2, 2 => 240
  | _, _ => 0

/-- The specification's worked example: kernel `1..9` (row-major) over the neighbourhood
    `0 20 40 / 100 120 140 / 200 220 240` with the default divisor `45` gives
    `(9·0 + 8·20 + … + 1·240) / 45 = 3480/45`. -/
theorem worked_example :
    let K : Kernel := ⟨3, 3, fun c r => (3 * r + c + 1 : Nat)⟩
    convolve K 1 1 (defaultDivisor K) 0 exampleImage (fun _ _ => 1) 1 1 = 3480 / 45 := by
  simp only [convolve, defaultDivisor, Kernel.sum, sumRange, List.range, List.range.loop,
    List.map_cons, List.map_nil, List.sum_cons, List.sum_nil]
  simp (config := {decide := true}) [exampleImage]
  grind

/-- A centred delta kernel (`3×3`, `1` in the middle, default target) is the identity. -/
theorem delta_kernel_identity (src : Int → Int → Rat) (x y : Int) :
    let K : Kernel := ⟨3, 3, fun c r => if c = 1 ∧ r = 1 then 1 else 0⟩
    convolve K 1 1 1 0 src (fun _ _ => 1) x y = src x y := by
  simp only [convolve, sumRange, List.range, List.range.loop, List.map_cons, List.map_nil,
    List.sum_cons, List.sum_nil]
  simp
  grind

/-- `edgeMode` for a row of width `w`. -/
inductive EdgeMode | duplicate | wrap | none
  deriving Repr, DecidableEq

def edgeSample (m : EdgeMode) (w : Int) (f : Int → Rat) (x : Int) : Rat :=
  if 0 ≤ x ∧ x < w then f x
  else match m with
    | .duplicate => f (if x < 0 then 0 else w - 1)
    | .wrap => f (x % w)
    | .none => 0

theorem edge_mode_rules (f : Int → Rat) (w x : Int) (hx : 0 ≤ x ∧ x < w) :
    edgeSample .duplicate w f x = f x ∧ edgeSample .wrap w f x = f x ∧ edgeSample .none w f x = f x ∧
    edgeSample .duplicate w f (-1) = f 0 ∧ edgeSample .none w f w = 0 ∧
    edgeSample .wrap w f (x + w) = f x := by
  have h3 : ¬ (0 ≤ x + w ∧ x + w < w) := by omega
  have h4 : (x + w) % w = x := by
    rw [Int.add_emod_right]; exact Int.emod_eq_of_lt hx.1 hx.2
  simp [edgeSample, hx, h3, h4]

def foldMin (init : Rat) (xs : List Rat) : Rat := xs.foldl rmin init
def foldMax (init : Rat) (xs : List Rat) : Rat := xs.foldl rmax init

/-- One-dimensional morphology window `[x - r, x + r]`. -/
def window (f : Int → Rat) (x : Int) (r : Nat) : List Rat :=
  (List.range (2 * r + 1)).map (fun (i : Nat) => f (x - (r : Int) + (i : Int)))

def erode (f : Int → Rat) (r : Nat) (x : Int) : Rat := foldMin (f x) (window f x r)
def dilate (f : Int → Rat) (r : Nat) (x : Int) : Rat := foldMax (f x) (window f x r)

theorem fold_min_le (init : Rat) (xs : List Rat) : foldMin init xs ≤ init := by
  induction xs generalizing init with
  | nil => simp [foldMin]
  | cons a as ih =>
    simp only [foldMin, List.foldl_cons] at *
    exact Rat.le_trans (ih _) (rmin_le_left _ _)

theorem le_fold_max (init : Rat) (xs : List Rat) : init ≤ foldMax init xs := by
  induction xs generalizing init with
  | nil => simp [foldMax]
  | cons a as ih =>
    simp only [foldMax, List.foldl_cons] at *
    exact Rat.le_trans (le_rmax_left _ _) (ih _)

/-- Erosion never brightens and dilation never darkens a pixel. -/
theorem erode_le_dilate (f : Int → Rat) (r : Nat) (x : Int) :
    erode f r x ≤ f x ∧ f x ≤ dilate f r x := ⟨fold_min_le _ _, le_fold_max _ _⟩

theorem fold_min_const (c : Rat) (n : Nat) : foldMin c (List.replicate n c) = c := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [foldMin, List.replicate_succ, List.foldl_cons, rmin_self] at *; exact ih

/-- A constant image is unchanged by erosion. -/
theorem erode_constant (c : Rat) (r : Nat) (x : Int) : erode (fun _ => c) r x = c := by
  simp only [erode, window]
  have : (List.range (2 * r + 1)).map (fun (_ : Nat) => c) = List.replicate (2 * r + 1) c := by
    rw [List.map_eq_replicate_iff.mpr (fun _ _ => rfl), List.length_range]
  rw [this]; exact fold_min_const c _

/-- Radius rules: negative is an error, zero yields transparent black (unlike feGaussianBlur,
    whose zero `stdDeviation` passes the input through). -/
def morphologyRadiusStatus (r : Rat) : Option Bool := if r < 0 then none else some (decide (0 < r))

theorem morphology_radius_status :
    morphologyRadiusStatus (-1) = none ∧ morphologyRadiusStatus 0 = some false := by
  simp only [morphologyRadiusStatus]; constructor <;> (repeat' split) <;> simp_all <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let c := "spec:filters.html#feConvolveMatrixElement"
  let ids := ["filters.feConvolveMatrixElement", "element.feConvolveMatrix", "attribute.order",
    "attribute.kernelMatrix", "attribute.divisor", "attribute.bias", "attribute.targetX",
    "attribute.targetY", "filters.InterfaceSVGFEConvolveMatrixElement"]
  let m := ["filters.feMorphologyElement", "element.feMorphology", "attribute.radius",
    "attribute.operator", "filters.InterfaceSVGFEMorphologyElement"]
  [ ⟨``default_target_in_range, .spec, s, c, "-", ids, "Default targetX = floor(orderX/2) is in range."⟩,
    ⟨``default_divisor_nonzero, .spec, s, c, "-", ids,
      "Default divisor is the kernel sum, or 1 when the sum is 0."⟩,
    ⟨``worked_example, .spec, s, c, "-", ids,
      "The specification's worked convolution example (kernel rotated by 180 degrees)."⟩,
    ⟨``delta_kernel_identity, .spec, s, c, "-", ids ++ ["attribute.preserveAlpha"],
      "A centred delta kernel is the identity."⟩,
    ⟨``edge_mode_rules, .spec, s, c, "-",
      ["filters.feConvolveMatrixElement", "attribute.edgeMode", "attribute.kernelUnitLength"],
      "edgeMode duplicate/wrap/none extend the image by clamping, wrapping or zero."⟩,
    ⟨``erode_le_dilate, .spec, s, "spec:filters.html#feMorphologyElement", "-", m,
      "Erosion never brightens, dilation never darkens."⟩,
    ⟨``erode_constant, .spec, s, "spec:filters.html#feMorphologyElement", "-", m,
      "Morphology leaves constant images unchanged."⟩,
    ⟨``morphology_radius_status, .spec, s, "spec:filters.html#feMorphologyElement", "-", m,
      "Morphology radius: negative error, zero gives transparent black."⟩ ]

end SvgSkiaLean.Spec.Filters.Convolve
