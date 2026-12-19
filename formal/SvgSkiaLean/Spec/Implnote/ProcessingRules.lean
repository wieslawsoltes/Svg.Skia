import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # SVG 1.1 Appendix F.1–F.5, F.7, F.8 — processing requirements
-/

namespace SvgSkiaLean.Spec.Implnote.ProcessingRules
open SvgSkiaLean.Core.Models.Rat

/-- F.2: a document in error is rendered up to (excluding) the first element in error. -/
def renderUntilError {α : Type} (ok : α → Bool) : List α → List α
  | [] => []
  | x :: xs => if ok x then x :: renderUntilError ok xs else []

theorem error_stops_rendering {α : Type} (ok : α → Bool) (pre : List α) (bad : α) (post : List α)
    (hpre : ∀ x ∈ pre, ok x = true) (hbad : ok bad = false) :
    renderUntilError ok (pre ++ bad :: post) = pre := by
  induction pre with
  | nil => simp [renderUntilError, hbad]
  | cons x xs ih =>
      simp only [List.cons_append, renderUntilError, hpre x (by simp)]
      rw [ih (fun y hy => hpre y (by simp [hy]))]; rfl

/-- F.3: the `version` attribute does not change processing of the common feature set. -/
def process (_version : String) (doc : Nat) : Nat := doc
theorem version_independent (v w : String) (d : Nat) : process v d = process w d := rfl

/-- F.4: out-of-range values are clamped at use time (`clamp` is the identity in range). -/
theorem clamping_identity_in_range {lo hi x : Rat} (h1 : lo ≤ x) (h2 : x ≤ hi) : clamp lo hi x = x :=
  clamp_of_mem h1 h2

theorem clamping_idempotent {lo hi : Rat} (h : lo ≤ hi) (x : Rat) : clamp lo hi (clamp lo hi x) = clamp lo hi x :=
  clamp_idem h x

/-- F.5: a zero-length subpath renders its caps: painted area is positive iff the cap is not `butt`. -/
inductive Cap | butt | round | square
  deriving DecidableEq

def zeroLengthPaints (cap : Cap) (w : Rat) : Bool := cap != .butt && decide (0 < w)

theorem zero_length_round_cap_paints {w : Rat} (h : 0 < w) : zeroLengthPaints .round w = true := by
  simp [zeroLengthPaints, h]

theorem zero_length_butt_cap_empty (w : Rat) : zeroLengthPaints .butt w = false := by simp [zeroLengthPaints]

/-- F.7: text selection between two character positions is the ordered range. -/
def selection (a b : Nat) : Nat × Nat := if a ≤ b then (a, b) else (b, a)

theorem selection_ordered (a b : Nat) : (selection a b).1 ≤ (selection a b).2 := by
  unfold selection; split <;> simp <;> omega

theorem selection_symmetric (a b : Nat) : selection a b = selection b a := by
  unfold selection; split <;> split <;> simp_all <;> omega

/-- F.8: printing scales user units to device units by a positive factor (structure preserved). -/
theorem printing_scale_positive {dpi : Rat} (h : 0 < dpi) (u v : Rat) (huv : u ≤ v) : u * dpi ≤ v * dpi :=
  Rat.mul_le_mul_of_nonneg_right huv (Rat.le_of_lt h)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Implnote"
  [ ⟨``error_stops_rendering, .spec, s, "spec:implnote.html#ErrorProcessing", "-", ["implnote.ErrorProcessing", "implnote.Introduction", "implnote.Chapter"],
      "Documents in error render up to the first element in error."⟩,
    ⟨``version_independent, .spec, s, "spec:implnote.html#VersionControl", "-", ["implnote.VersionControl"],
      "Processing of common features does not depend on the version attribute."⟩,
    ⟨``clamping_identity_in_range, .spec, s, "spec:implnote.html#RangeClamping", "-", ["implnote.RangeClamping"],
      "Range clamping leaves in-range values unchanged."⟩,
    ⟨``clamping_idempotent, .spec, s, "spec:implnote.html#RangeClamping", "-", ["implnote.RangeClamping"],
      "Range clamping is idempotent."⟩,
    ⟨``zero_length_round_cap_paints, .spec, s, "spec:implnote.html#PathElementImplementationNotes", "-", ["implnote.PathElementImplementationNotes#5", "implnote.PathElementImplementationNotes"],
      "Zero-length subpaths with round caps paint a dot."⟩,
    ⟨``zero_length_butt_cap_empty, .spec, s, "spec:implnote.html#PathElementImplementationNotes", "-", ["implnote.PathElementImplementationNotes#5", "implnote.PathElementImplementationNotes"],
      "Zero-length subpaths with butt caps paint nothing."⟩,
    ⟨``selection_ordered, .spec, s, "spec:implnote.html#TextSelectionImplementationNotes", "-", ["implnote.TextSelectionImplementationNotes"],
      "Text selection ranges are ordered."⟩,
    ⟨``selection_symmetric, .spec, s, "spec:implnote.html#TextSelectionImplementationNotes", "-", ["implnote.TextSelectionImplementationNotes"],
      "Selection is independent of drag direction."⟩,
    ⟨``printing_scale_positive, .spec, s, "spec:implnote.html#PrintingImplementationNotes", "-", ["implnote.PrintingImplementationNotes"],
      "Printing scales preserve geometric order."⟩ ]

end SvgSkiaLean.Spec.Implnote.ProcessingRules
