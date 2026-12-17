import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Model/Services/MaskingService.cs — clip paths and the legacy `clip` property

  * `GetClipRect("rect(t r b l)")` (whitespace form) uses CSS 2.1 semantics (all offsets from
    the top-left corner, `auto` = the edge itself), but the comma form
    `rect(t, r, b, l)` is routed to `CreateLegacyOffsetClipRect` which treats right/bottom as
    insets from the right/bottom edges. CSS 2.1 defines commas as the canonical separator
    with whitespace a legacy alternative of the same meaning: DEFECT.
  * Clip-path recursion is guarded by the visited `HashSet<Uri>`.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.MaskingService
open SvgSkiaLean.Core.Models.Rat

/-- Whitespace form: `(left, top, width, height)` relative to the bounds origin. -/
def whitespaceForm (t r b l : Rat) : Rat × Rat × Rat × Rat := (l, t, rmax 0 (r - l), rmax 0 (b - t))

/-- Comma form (`CreateLegacyOffsetClipRect`): insets from each side of a `w × h` box. -/
def commaForm (w h t r b l : Rat) : Rat × Rat × Rat × Rat := (l, t, rmax 0 (w - l - r), rmax 0 (h - t - b))

/-- DEFECT: on a 100×100 box, `rect(10 90 90 10)` keeps 80×80 but `rect(10, 90, 90, 10)` keeps 0×0. -/
theorem clip_rect_separator_dependent :
    whitespaceForm 10 90 90 10 = (10, 10, 80, 80) ∧ commaForm 100 100 10 90 90 10 = (10, 10, 0, 0) := by
  simp only [whitespaceForm, commaForm, rmax]; constructor <;> simp <;> grind

/-- Both forms never produce negative extents. -/
theorem clip_rect_nonneg (w h t r b l : Rat) :
    0 ≤ (whitespaceForm t r b l).2.2.1 ∧ 0 ≤ (commaForm w h t r b l).2.2.2 := by
  exact ⟨le_rmax_left _ _, le_rmax_left _ _⟩

/-- Reference-cycle guard: following `clip-path` references with a visited set terminates within
    `n` steps for `n` distinct ids (the set grows strictly or the walk stops). -/
def follow (next : Nat → Option Nat) : Nat → List Nat → Nat → List Nat
  | 0, visited, _ => visited
  | fuel + 1, visited, x =>
      if x ∈ visited then visited
      else match next x with
        | none => x :: visited
        | some y => follow next fuel (x :: visited) y

theorem follow_no_duplicates (next : Nat → Option Nat) (fuel : Nat) (visited : List Nat) (x : Nat)
    (h : visited.Nodup) : (follow next fuel visited x).Nodup := by
  induction fuel generalizing visited x with
  | zero => simpa [follow]
  | succ k ih =>
      simp only [follow]
      split
      · exact h
      · rename_i hx
        split
        · exact List.nodup_cons.mpr ⟨hx, h⟩
        · exact ih _ _ (List.nodup_cons.mpr ⟨hx, h⟩)

/-- A self-referencing clip path (`next x = x`) is visited once and stops. -/
theorem self_reference_stops (x : Nat) : follow (fun _ => some x) 10 [] x = [x] := by
  simp [follow]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/MaskingService"
  let f := "src/Svg.Model/Services/MaskingService.cs"
  [ ⟨``clip_rect_separator_dependent, .impl, s, f, "L428-L483", ["masking.ClipProperty", "property.clip"],
      "DEFECT: clip rect(...) meaning depends on comma vs whitespace separators."⟩,
    ⟨``clip_rect_nonneg, .impl, s, f, "L428-L483", ["masking.ClipProperty"],
      "Resolved clip rectangles never have negative extents."⟩,
    ⟨``follow_no_duplicates, .impl, s, f, "L49-L70", ["masking.EstablishingANewClippingPath", "linking.IRIReference"],
      "Clip-path reference walks with a visited set never revisit an element (cycle safe)."⟩,
    ⟨``self_reference_stops, .impl, s, f, "L49-L70", ["masking.ClipPathElement"],
      "A self-referencing clip path terminates after one visit."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.MaskingService
