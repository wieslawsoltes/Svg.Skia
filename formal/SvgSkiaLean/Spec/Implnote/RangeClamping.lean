import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §F.4 Clamping values restricted to a range

  Range checks are deferred until presentation: composited contributions may leave the range
  temporarily, only the final value is clamped (opacity to `[0, 1]`). Clamping early can give a
  different, wrong result.
-/

namespace SvgSkiaLean.Spec.Implnote.RangeClamping

def clamp01 (x : Rat) : Rat := if x < 0 then 0 else if 1 < x then 1 else x

/-- Deferred: clamp the composited sum once at presentation time. -/
def presented (contribs : List Rat) : Rat := clamp01 contribs.sum

/-- Early clamping after each composition step (what the specification forbids). -/
def clampedEachStep (contribs : List Rat) : Rat := contribs.foldl (fun acc c => clamp01 (acc + c)) 0

theorem clamping_deferred :
    presented [3 / 2, -1] = 1 / 2 ∧ clampedEachStep [3 / 2, -1] = 0 ∧
    presented [1 / 4, 1 / 2] = 3 / 4 ∧ presented [2] = 1 ∧ presented [-1 / 2] = 0 := by
  decide +kernel

/-- Whatever the intermediate contributions, the presented value is within range. -/
theorem presented_in_range (contribs : List Rat) :
    0 ≤ presented contribs ∧ presented contribs ≤ 1 := by
  unfold presented clamp01
  split
  · grind
  · split <;> grind

/-- No error is raised for out-of-range intermediates: if the final composited value is in
  range it is presented unchanged, however far partial results strayed. -/
theorem in_range_final_value_kept (contribs : List Rat) (h0 : 0 ≤ contribs.sum)
    (h1 : contribs.sum ≤ 1) : presented contribs = contribs.sum := by
  unfold presented clamp01
  have : ¬ contribs.sum < 0 := by grind
  have : ¬ 1 < contribs.sum := by grind
  simp [*]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``clamping_deferred, .spec, "Spec/Implnote", "spec:implnote.html#RangeClamping", "-",
      ["implnote.RangeClamping#1", "implnote.RangeClamping#2"],
      "Out-of-range intermediate values are not errors; only the presented value is clamped."⟩,
    ⟨``presented_in_range, .spec, "Spec/Implnote", "spec:implnote.html#RangeClamping", "-",
      ["implnote.RangeClamping#1", "implnote.RangeClamping#2"],
      "For all contributions, the value checked at presentation time is within range."⟩,
    ⟨``in_range_final_value_kept, .spec, "Spec/Implnote", "spec:implnote.html#RangeClamping", "-",
      ["implnote.RangeClamping#1"],
      "An in-range final value is presented unchanged whatever the intermediate values."⟩ ]

end SvgSkiaLean.Spec.Implnote.RangeClamping
