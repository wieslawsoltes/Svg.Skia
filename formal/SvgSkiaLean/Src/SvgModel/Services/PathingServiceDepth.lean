import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/PathingService.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.PathingServiceDepth

inductive Seg | move | line | close | other deriving DecidableEq

/-- `TryCreateClosedLinePath`: the fast polygon path applies to `M L L ... Z` with at least three
    vertices; it returns the vertex count of the closed polygon. -/
def closedLinePoints (segs : List Seg) : Option Nat :=
  match segs with
  | .move :: rest =>
      if 3 ≤ rest.length ∧ rest.getLast? = some .close ∧ (rest.dropLast.all (· == .line)) then
        some rest.length
      else none
  | _ => none

theorem closed_line_points_spec (segs : List Seg) (n : Nat) (h : closedLinePoints segs = some n) :
    segs.head? = some .move ∧ segs.getLast? = some .close ∧ 3 ≤ n ∧ n + 1 = segs.length := by
  unfold closedLinePoints at h
  split at h
  · rename_i rest
    split at h
    · rename_i hc
      simp only [Option.some.injEq] at h
      subst h
      refine ⟨rfl, ?_, hc.1, by simp⟩
      cases rest with
      | nil => simp at hc
      | cons r rs => simpa [List.getLast?_cons] using hc.2.1
    · simp at h
  · simp at h

theorem closed_line_rejects_curves (rest : List Seg) (h : Seg.other ∈ rest.dropLast) :
    closedLinePoints (.move :: rest) = none := by
  simp only [closedLinePoints]
  have : (rest.dropLast.all (· == Seg.line)) = false := by
    rw [Bool.eq_false_iff]; intro ha
    have := (List.all_eq_true.mp ha) _ h
    simp at this
  simp [this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PathingService"
  let f := "src/Svg.Model/Services/PathingService.cs"
  [ ⟨``closed_line_points_spec, .impl, s, f, "L436-L497", [], "The closed-polygon fast path needs M, lines and Z with at least three vertices."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PathingServiceDepth
