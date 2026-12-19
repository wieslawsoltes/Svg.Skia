import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerIntervals

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part04/Part06.cs — pacing and leftovers

  `calcMode="paced"` (SVG 1.1 §19.2.9) needs one length per adjacent value pair:
  `Resolve*PacedSegmentLengths` produce `n − 1` lengths (none for fewer than two values; generic
  values fail as a whole if one distance is undefined; scalar lengths are `|vᵢ₊₁ − vᵢ|`).
  Also: first-function transform parsing, self-synchronised begin instances and dynamic timing.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPacing

open SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerIntervals

/-- Adjacent pairs of a list. -/
def pairs {α : Type} : List α → List (α × α)
  | a :: b :: rest => (a, b) :: pairs (b :: rest)
  | _ => []

theorem pairs_length {α : Type} (l : List α) : (pairs l).length = l.length - 1 := by
  induction l with
  | nil => rfl
  | cons a t ih =>
    cases t with
    | nil => rfl
    | cons b rest => simp only [pairs, List.length_cons] at ih ⊢; omega

theorem map_m_length {α β : Type} (f : α → Option β) (l : List α) (r : List β) (h : l.mapM f = some r) :
    r.length = l.length := by
  induction l generalizing r with
  | nil => simp at h; subst h; rfl
  | cons a t ih =>
    simp only [List.mapM_cons, Option.bind_eq_bind, Option.pure_def] at h
    cases ha : f a with
    | none => simp [ha] at h
    | some b =>
      cases ht : t.mapM f with
      | none => simp [ha, ht] at h
      | some r' => simp [ha, ht] at h; subst h; simp [ih r' ht]

/-- Generic values (`ResolvePacedSegmentLengths`): all distances must be defined. -/
def pacedLengths {α : Type} (dist : α → α → Option Nat) (values : List α) : Option (List Nat) :=
  if values.length ≤ 1 then none else (pairs values).mapM fun p => dist p.1 p.2

theorem paced_needs_two_values {α : Type} (d : α → α → Option Nat) (a : α) : pacedLengths d [a] = none := rfl

theorem paced_lengths_count {α : Type} (d : α → α → Option Nat) (vs : List α) (ls : List Nat)
    (h : pacedLengths d vs = some ls) : ls.length = vs.length - 1 := by
  unfold pacedLengths at h
  split at h
  · simp at h
  · rw [← pairs_length]; exact map_m_length _ _ _ h

/-- Transform / point / scalar values always have a distance. -/
def totalLengths {α : Type} (dist : α → α → Nat) (values : List α) : Option (List Nat) :=
  if values.length ≤ 1 then none else some ((pairs values).map fun p => dist p.1 p.2)

theorem total_lengths_count {α : Type} (d : α → α → Nat) (vs : List α) (h : 2 ≤ vs.length) :
    (totalLengths d vs).map List.length = some (vs.length - 1) := by
  simp [totalLengths, show ¬ vs.length ≤ 1 by omega, pairs_length]

/-- `ResolveScalarPacedSegmentLengths`: `|vᵢ₊₁ − vᵢ|`. -/
def scalarDist (a b : Int) : Nat := (b - a).natAbs

theorem scalar_lengths_example : totalLengths scalarDist [0, 10, 4] = some [10, 6] := by decide

theorem scalar_dist_symmetric (a b : Int) : scalarDist a b = scalarDist b a := by
  simp [scalarDist]; omega

theorem point_lengths_need_two (d : (Int × Int) → (Int × Int) → Nat) (p : Int × Int) : totalLengths d [p] = none := rfl

/-- `TryParseFirstTransformFunctionNumbers`: needs `(` then `)`, and at least one number. -/
def firstFunction (openIdx closeIdx : Option Nat) (numbers : List Int) : Option (List Int) :=
  match openIdx, closeIdx with
  | some _, some _ => if numbers.isEmpty then none else some numbers
  | _, _ => none

theorem first_function_needs_parens (c : Option Nat) (n : List Int) : firstFunction none c n = none := rfl

theorem unclosed_function_fails (o : Nat) (n : List Int) : firstFunction (some o) none n = none := rfl

/-- `AddSelfSyncBeginInstance`: a begin instance already known is not added again (dedupe). -/
theorem self_sync_begin_dedup (ev off sb : Nat) (hz : Option Nat) (k : List Nat) (h : ev + off ∈ k) :
    selfSyncCandidate ev off sb hz k = none := by
  simp [selfSyncCandidate, h]

/-- `ContainsDynamicTiming`: offset-only timing is static. -/
theorem offsets_only_static (specs : List Spec) (h : ∀ s ∈ specs, s.isEvent = false ∧ s.isAccessKey = false) :
    isDynamic specs = false := by
  simp only [isDynamic, List.any_eq_false]
  intro s hs; simp [(h s hs).1, (h s hs).2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f6 := "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs"
  let f4 := "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs"
  [ ⟨``paced_needs_two_values, .impl, s, f6, "L501-L520", ["animate.AnimationAttributesAndProperties"],
      "Paced timing needs at least two values."⟩,
    ⟨``paced_lengths_count, .impl, s, f6, "L501-L520", ["animate.AnimationAttributesAndProperties"],
      "Paced timing has one segment length per adjacent value pair."⟩,
    ⟨``total_lengths_count, .impl, s, f6, "L522-L539", ["animate.AnimationAttributesAndProperties"],
      "Transform paced lengths cover every adjacent pair."⟩,
    ⟨``point_lengths_need_two, .impl, s, f6, "L541-L555", ["animate.AnimateMotionElement"],
      "Paced motion needs at least two points."⟩,
    ⟨``scalar_lengths_example, .impl, s, f6, "L557-L571", [],
      "Scalar paced lengths are absolute differences."⟩,
    ⟨``scalar_dist_symmetric, .impl, s, f6, "L557-L571", [],
      "Scalar paced distance is symmetric."⟩,
    ⟨``first_function_needs_parens, .impl, s, f6, "L142-L161", ["animate.AnimateTransformElement"],
      "Without a parenthesis no function numbers are parsed."⟩,
    ⟨``unclosed_function_fails, .impl, s, f6, "L142-L161", [],
      "An unclosed transform function fails."⟩,
    ⟨``self_sync_begin_dedup, .perf, s, f4, "L303-L329", [],
      "Self-synchronised begin instances are deduplicated."⟩,
    ⟨``offsets_only_static, .impl, s, f4, "L431-L442", ["animate.TimingAttributes"],
      "Offset-only timing is static."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPacing
