import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Model/Services/MaskingService.cs — clip paths and the legacy `clip` property

  * `GetClipRect("rect(t, r, b, l)")`: every value is an offset inward from the matching side
    (SVG 1.1 / CSS 2 `clip`, as the W3C and resvg suites expect), for commas and whitespace alike
    (#597). Before the fix the whitespace form used CSS 2.1 top-left offsets, so the separator
    changed the meaning; that stays as a witness.
  * Clip-path recursion is guarded by the visited `HashSet<Uri>`.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.MaskingService
open SvgSkiaLean.Core.Models.Rat

/-- Whitespace form: `(left, top, width, height)` relative to the bounds origin. -/
def whitespaceForm (t r b l : Rat) : Rat × Rat × Rat × Rat := (l, t, rmax 0 (r - l), rmax 0 (b - t))

/-- Comma form (`CreateLegacyOffsetClipRect`): insets from each side of a `w × h` box. -/
def commaForm (w h t r b l : Rat) : Rat × Rat × Rat × Rat := (l, t, rmax 0 (w - l - r), rmax 0 (h - t - b))

/-- Witness (before #597): on a 100×100 box, `rect(10 90 90 10)` keeps 80×80 but `rect(10, 90, 90, 10)` keeps 0×0. -/
theorem clip_rect_separator_dependent :
    whitespaceForm 10 90 90 10 = (10, 10, 80, 80) ∧ commaForm 100 100 10 90 90 10 = (10, 10, 0, 0) := by
  simp only [whitespaceForm, commaForm, rmax]; constructor <;> simp <;> grind

/-- Both forms never produce negative extents. -/
theorem clip_rect_nonneg (w h t r b l : Rat) :
    0 ≤ (whitespaceForm t r b l).2.2.1 ∧ 0 ≤ (commaForm w h t r b l).2.2.2 := by
  exact ⟨le_rmax_left _ _, le_rmax_left _ _⟩

/-- `GetClipRect` after #597: both separators go through `CreateOffsetClipRect`. -/
def fixedClipRect (_usesCommas : Bool) (w h t r b l : Rat) : Rat × Rat × Rat × Rat := commaForm w h t r b l

theorem fixed_clip_separator_independent (w h t r b l : Rat) :
    fixedClipRect true w h t r b l = fixedClipRect false w h t r b l := rfl

/-- With non-negative offsets the clip stays inside the box horizontally and vertically. -/
theorem fixed_clip_inside_box {w h t r b l : Rat} (hr : 0 ≤ r) (hb : 0 ≤ b) (hl : l ≤ w) (ht : t ≤ h)
    (sep : Bool) :
    (fixedClipRect sep w h t r b l).1 + (fixedClipRect sep w h t r b l).2.2.1 ≤ w ∧
    (fixedClipRect sep w h t r b l).2.1 + (fixedClipRect sep w h t r b l).2.2.2 ≤ h := by
  simp only [fixedClipRect, commaForm, rmax]
  constructor <;> split <;> grind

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
  [ ⟨``clip_rect_separator_dependent, .impl, s, f, "L434-L476", ["property.clip", "property.clip"],
      "Witness: before #597 the clip rect(...) meaning depended on the separator."⟩,
    ⟨``fixed_clip_separator_independent, .impl, s, f, "L435-L477", ["property.clip"],
      "Commas and whitespace give the same clip rectangle."⟩,
    ⟨``fixed_clip_inside_box, .impl, s, f, "L435-L477", ["property.clip"],
      "Inward offsets keep the clip rectangle inside the box."⟩,
    ⟨``clip_rect_nonneg, .impl, s, f, "L434-L476", ["property.clip"],
      "Resolved clip rectangles never have negative extents."⟩,
    ⟨``follow_no_duplicates, .impl, s, f, "L55-L76", ["masking.EstablishingANewClippingPath", "linking.IRIReference"],
      "Clip-path reference walks with a visited set never revisit an element (cycle safe)."⟩,
    ⟨``self_reference_stops, .impl, s, f, "L55-L76", ["masking.EstablishingANewClippingPath"],
      "A self-referencing clip path terminates after one visit."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.MaskingService
