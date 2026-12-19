import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs — quantified laws

  Saturating address-key capacity estimation and resource-kind classification.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart01Depth

/-- `MaxInitialAddressKeyCacheCapacity`. -/
def maxCap : Nat := 16 * 1024

/-- `AddInitialAddressKeyCapacity` (non-negative counts; the `next < capacity` overflow guard is
    unreachable for in-range values). -/
def addCap (cap add : Nat) : Nat :=
  if add = 0 ∨ cap ≥ maxCap then cap
  else if cap + add > maxCap then maxCap else cap + add

/-- Adding capacity saturates at the maximum: within range it is `min (cap + add) max`. -/
theorem add_cap_saturates (cap add : Nat) (h : cap ≤ maxCap) :
    addCap cap add = min (cap + add) maxCap := by
  unfold addCap
  split
  · rename_i hc; rcases hc with hc | hc
    · subst hc; simp [h]
    · omega
  · split <;> omega

/-- `EstimateInitialAddressKeyCapacity`: 1 for a non-document root, plus the child count, plus
    every child's child count, all added with saturation. -/
def estimate (root : Option (Bool × List Nat)) : Nat :=
  match root with
  | none => 0
  | some (isDocument, grandChildCounts) =>
    (grandChildCounts.length :: grandChildCounts).foldl addCap (if isDocument then 0 else 1)

theorem foldl_add_cap (l : List Nat) (c : Nat) (h : c ≤ maxCap) :
    l.foldl addCap c = min (c + l.sum) maxCap := by
  induction l generalizing c with
  | nil => simp [h]
  | cons a as ih =>
    simp only [List.foldl_cons, List.sum_cons]
    rw [ih _ (by rw [add_cap_saturates _ _ h]; omega), add_cap_saturates _ _ h]
    omega

/-- The estimate is the saturated node count of the first two levels: exactly
    `min (self + children + grandchildren) max`, and never above the maximum. -/
theorem estimate_is_saturated_count (isDocument : Bool) (gc : List Nat) :
    estimate (some (isDocument, gc)) =
      min ((if isDocument then 0 else 1) + gc.length + gc.sum) maxCap ∧
    estimate (some (isDocument, gc)) ≤ maxCap ∧ estimate none = 0 := by
  have h := foldl_add_cap (gc.length :: gc) (if isDocument then 0 else 1) (by split <;> decide)
  simp only [estimate, List.sum_cons] at h ⊢
  rw [h]
  exact ⟨by omega, by omega, trivial⟩

inductive ElementKind
  | clipPath | mask | filter | linearGradient | radialGradient | pattern | marker | symbol
  | otherPaintServer | other
  deriving DecidableEq

inductive ResourceKind
  | unknown | clipPath | mask | filter | gradient | pattern | marker | symbol | paintServer
  deriving DecidableEq

/-- `TryGetResourceKind`: most specific type first (gradients/patterns before paint servers). -/
def resourceKind : ElementKind → ResourceKind
  | .clipPath => .clipPath | .mask => .mask | .filter => .filter
  | .linearGradient | .radialGradient => .gradient
  | .pattern => .pattern | .marker => .marker | .symbol => .symbol
  | .otherPaintServer => .paintServer
  | .other => .unknown

theorem resource_kind_specific (k : ElementKind) :
    (resourceKind k ≠ .unknown ↔ k ≠ .other) ∧
    (resourceKind k = .gradient ↔ k = .linearGradient ∨ k = .radialGradient) ∧
    (resourceKind k = .paintServer ↔ k = .otherPaintServer) := by
  cases k <;> simp [resourceKind]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part01"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs"
  [ ⟨``estimate_is_saturated_count, .impl, s, f, "L119-L135", [], "The initial address-key capacity is the two-level node count saturated at 16K."⟩,
    ⟨``add_cap_saturates, .impl, s, f, "L137-L148", [], "Capacity additions saturate at the maximum."⟩,
    ⟨``resource_kind_specific, .impl, s, f, "L287-L303", [], "Resource kinds classify every resource element, preferring the most specific kind."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart01Depth
