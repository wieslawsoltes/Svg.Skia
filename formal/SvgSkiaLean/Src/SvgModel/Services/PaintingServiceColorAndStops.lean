import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Model/Services/PaintingService.cs — opacity, gradient stops, focal point, dashes

  * `AdjustSvgOpacity` = clamp to `[0,1]`; `CombineWithOpacity(a, o) = round(o·a)`.
  * `GetGradientStopOffset` clamps (NaN/−∞ → 0, +∞ → 1); `AdjustStopColorPos` enforces the
    SVG rule "an offset less than a previous offset is set to the largest previous offset".
  * `CorrectRadialGradientFocalPoint` pulls an outside focal point onto the circle `r − fr`.
  * `CreateDash`: odd lists are repeated, negative entries or zero sum disable dashing.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingServiceColorAndStops
open SvgSkiaLean.Core.Models.Rat

/-- `CombineWithOpacity` before rounding: `o * (a/255) * 255 = o * a`. -/
theorem combine_with_opacity_exact (o a : Rat) : o * (a / 255) * 255 = o * a := by
  have : a / 255 * 255 = a := Rat.div_mul_cancel (by decide)
  grind

/-- For clamped opacity the combined alpha never exceeds the color's own alpha. -/
theorem combine_with_opacity_bounded {o a : Rat} (h0 : 0 ≤ o) (h1 : o ≤ 1) (ha : 0 ≤ a) :
    0 ≤ o * a ∧ o * a ≤ a := by
  refine ⟨Rat.mul_nonneg h0 ha, ?_⟩
  have := Rat.mul_le_mul_of_nonneg_right h1 ha; grind

/-- `AdjustSvgOpacity` = `Math.Min(Math.Max(o, 0), 1)` lands in `[0,1]` and is idempotent. -/
theorem adjust_opacity_unit (o : Rat) : 0 ≤ clamp 0 1 o ∧ clamp 0 1 o ≤ 1 ∧ clamp 0 1 (clamp 0 1 o) = clamp 0 1 o :=
  ⟨clamp_ge 0 1 o, clamp_le (by grind) o, clamp_idem (by grind) o⟩

/-- `AdjustStopColorPos`: replace each position below the running maximum by that maximum. -/
def adjustStops : Rat → List Rat → List Rat
  | _, [] => []
  | m, p :: ps => if m < p then p :: adjustStops p ps else m :: adjustStops m ps

/-- Each adjusted position is at least the running maximum before it. -/
theorem adjust_stops_ge (m : Rat) (ps : List Rat) : ∀ q ∈ adjustStops m ps, m ≤ q := by
  induction ps generalizing m with
  | nil => simp [adjustStops]
  | cons p ps ih =>
      intro q hq
      simp only [adjustStops] at hq
      split at hq
      · rename_i h; simp only [List.mem_cons] at hq
        rcases hq with rfl | hq
        · grind
        · exact Rat.le_trans (Rat.le_of_lt h) (ih p q hq)
      · simp only [List.mem_cons] at hq
        rcases hq with rfl | hq
        · exact Rat.le_refl
        · exact ih m q hq

/-- The adjusted stop list is pairwise non-decreasing (SVG 1.1 §13.2.4). -/
theorem adjust_stops_sorted (m : Rat) (ps : List Rat) : (adjustStops m ps).Pairwise (· ≤ ·) := by
  induction ps generalizing m with
  | nil => simp [adjustStops]
  | cons p ps ih =>
      simp only [adjustStops]
      split
      · exact List.Pairwise.cons (fun q hq => adjust_stops_ge p ps q hq) (ih p)
      · exact List.Pairwise.cons (fun q hq => adjust_stops_ge m ps q hq) (ih m)

theorem adjust_stops_length (m : Rat) (ps : List Rat) : (adjustStops m ps).length = ps.length := by
  induction ps generalizing m with
  | nil => rfl
  | cons p ps ih => simp only [adjustStops]; split <;> simp [ih]

/-- Already-sorted lists are unchanged when they start above the initial maximum. -/
theorem adjust_stops_sorted_noop (m p q : Rat) (h1 : m < p) (h2 : p < q) :
    adjustStops m [p, q] = [p, q] := by
  simp [adjustStops, h1, h2]

/-- Focal correction: scaling the focal offset by `maxDistance / distance` places it exactly at
    squared distance `maxDistance²` from the centre (on the allowed circle). -/
theorem focal_point_on_circle {dx dy d m : Rat} (hd : 0 < d) (hdd : d * d = dx * dx + dy * dy) :
    (dx * (m / d)) * (dx * (m / d)) + (dy * (m / d)) * (dy * (m / d)) = m * m := by
  have hne : d ≠ 0 := by grind
  have e : (m / d) * (m / d) * (d * d) = m * m := by
    rw [Rat.div_def]
    have h := Rat.mul_inv_cancel d hne
    grind
  grind

/-- `CreateDash`: odd-length arrays are concatenated with themselves (`intervals[i + count]`). -/
def dashIntervals (xs : List Rat) : List Rat := if xs.length % 2 = 1 then xs ++ xs else xs

/-- Dashing is disabled (solid stroke) when any entry is negative or the sum is not positive. -/
def dashEnabled (xs : List Rat) : Bool := xs.all (fun x => decide (0 ≤ x)) && decide (0 < xs.sum)

theorem dash_intervals_even (xs : List Rat) : (dashIntervals xs).length % 2 = 0 := by
  unfold dashIntervals; split <;> (try simp only [List.length_append]) <;> omega

theorem dash_negative_disables (xs : List Rat) (x : Rat) (hx : x ∈ xs) (hneg : x < 0) :
    dashEnabled xs = false := by
  unfold dashEnabled
  have : xs.all (fun x => decide (0 ≤ x)) = false := by
    rw [List.all_eq_false]; exact ⟨x, hx, by simp; grind⟩
  simp [this]

theorem dash_all_zero_disables (n : Nat) : dashEnabled (List.replicate n 0) = false := by
  have hs : (List.replicate n (0 : Rat)).sum = 0 := by
    induction n with
    | zero => rfl
    | succ k ih => rw [List.replicate_succ, List.sum_cons, ih]; grind
  unfold dashEnabled; simp [hs]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  [ ⟨``combine_with_opacity_exact, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L21-L24", ["property.fill-opacity", "property.fill-opacity", "property.stroke-opacity"],
      "CombineWithOpacity multiplies alpha by opacity."⟩,
    ⟨``combine_with_opacity_bounded, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L21-L24", ["property.stroke-opacity"],
      "Combined alpha stays within [0, alpha] for clamped opacity."⟩,
    ⟨``adjust_opacity_unit, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L16-L19", ["masking.ObjectAndGroupOpacityProperties", "property.opacity", "property.opacity"],
      "AdjustSvgOpacity clamps to [0,1] idempotently."⟩,
    ⟨``adjust_stops_sorted, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L184-L199", ["pservers.GradientStops", "pservers.GradientStops", "element.stop"],
      "Adjusted gradient stop offsets are non-decreasing."⟩,
    ⟨``adjust_stops_ge, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L184-L199", ["pservers.GradientStops"],
      "Offsets below a previous offset are raised to the largest previous offset."⟩,
    ⟨``adjust_stops_length, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L184-L199", [], "Stop adjustment keeps one position per stop."⟩,
    ⟨``adjust_stops_sorted_noop, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L184-L199", [], "Sorted stops are unchanged."⟩,
    ⟨``focal_point_on_circle, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L280-L298", ["pservers.RadialGradients", "attribute.fx", "attribute.fy", "pservers.RadialGradients"],
      "Out-of-range focal points are moved exactly onto the allowed circle."⟩,
    ⟨``dash_intervals_even, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L51-L97", ["property.stroke-dasharray"],
      "Dash intervals passed to Skia always have even length."⟩,
    ⟨``dash_negative_disables, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L51-L97", ["property.stroke-dasharray"],
      "A negative dash entry disables dashing."⟩,
    ⟨``dash_all_zero_disables, .impl, s, "src/Svg.Model/Services/PaintingService.cs", "L51-L97", ["property.stroke-dasharray"],
      "All-zero dash arrays render as solid strokes."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingServiceColorAndStops
