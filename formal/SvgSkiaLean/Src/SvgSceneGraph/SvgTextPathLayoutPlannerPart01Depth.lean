import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.SceneGraph/SvgTextPathLayoutPlanner.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathLayoutPlannerPart01Depth

/-- Mapping text-space points onto the path is all-or-nothing. -/
def mapAll {P Q : Type} (f : P → Option Q) : List P → Option (List Q)
  | [] => some []
  | p :: r => match f p, mapAll f r with
    | some q, some qs => some (q :: qs)
    | _, _ => none

theorem map_all_length {P Q : Type} (f : P → Option Q) (ps : List P) (qs : List Q) (h : mapAll f ps = some qs) :
    qs.length = ps.length := by
  induction ps generalizing qs with
  | nil => simp [mapAll] at h; simp [h]
  | cons p r ih =>
    simp only [mapAll] at h
    split at h
    · simp only [Option.some.injEq] at h; subst h; simp [ih _ (by assumption)]
    · simp at h

theorem map_all_fails {P Q : Type} (f : P → Option Q) (pre post : List P) (p : P) (hp : f p = none) :
    mapAll f (pre ++ p :: post) = none := by
  induction pre with
  | nil => simp [mapAll, hp]
  | cons x r ih => simp only [List.cons_append, mapAll, ih]; split <;> simp_all

/-- `TryAppendStretchedEllipse`: 16 segments, i.e. 17 mapped points, from a renderable box. -/
def ellipsePoints {P Q : Type} (renderable : Bool) (f : P → Option Q) (samples : List P) : Option (List Q) :=
  if renderable then mapAll f samples else none

theorem ellipse_points_spec {P Q : Type} (r : Bool) (f : P → Option Q) (samples : List P) (qs : List Q)
    (hs : samples.length = 17) (h : ellipsePoints r f samples = some qs) : r = true ∧ qs.length = 17 := by
  unfold ellipsePoints at h
  cases r with
  | false => simp at h
  | true => exact ⟨rfl, by rw [map_all_length f samples qs h, hs]⟩

/-- `TryAppendStretchedPoly`: an empty or partly unmappable polyline appends nothing. -/
def polyPoints {P Q : Type} (f : P → Option Q) (points : Option (List P)) : Option (List Q) :=
  match points with
  | some (p :: r) => mapAll f (p :: r)
  | _ => none

theorem poly_points_spec {P Q : Type} (f : P → Option Q) (pts : Option (List P)) (qs : List Q)
    (h : polyPoints f pts = some qs) : ∃ ps, pts = some ps ∧ ps ≠ [] ∧ qs.length = ps.length := by
  unfold polyPoints at h
  split at h
  · rename_i p r; exact ⟨p :: r, rfl, by simp, map_all_length f _ qs h⟩
  · simp at h

/-- `CreateTextElementRanges`: consecutive, non-empty text-element ranges. -/
def ranges : Nat → List Nat → List (Nat × Nat)
  | _, [] => []
  | s, l :: r => if l = 0 then ranges s r else (s, s + l) :: ranges (s + l) r

theorem ranges_nonempty (s : Nat) (ls : List Nat) : ∀ x ∈ ranges s ls, x.1 < x.2 ∧ s ≤ x.1 := by
  induction ls generalizing s with
  | nil => simp [ranges]
  | cons l r ih =>
    intro x hx
    simp only [ranges] at hx
    split at hx
    · exact ih s x hx
    · rename_i hl
      rcases List.mem_cons.1 hx with rfl | hx
      · simp; omega
      · have := ih (s + l) x hx; omega

/-- `BinarySearchPathSegmentIndex` (lower-bound loop). -/
def lowerBound (below : Nat → Bool) (low high : Nat) : Nat :=
  if h : low < high then
    let mid := low + (high - low) / 2
    if below mid then lowerBound below (mid + 1) high else lowerBound below low mid
  else low
termination_by high - low

theorem lower_bound_in_range (below : Nat → Bool) :
    ∀ (n low high : Nat), high - low ≤ n → low ≤ high →
      low ≤ lowerBound below low high ∧ lowerBound below low high ≤ high := by
  intro n
  induction n with
  | zero => intro low high hn h; rw [lowerBound]; split <;> omega
  | succ k ih =>
    intro low high hn h
    rw [lowerBound]
    split
    · rename_i hlt
      simp only
      split
      · have := ih (low + (high - low) / 2 + 1) high (by omega) (by omega); omega
      · have := ih low (low + (high - low) / 2) (by omega) (by omega); omega
    · omega

/-- `FindNextUsablePathSegmentIndex`: the first sample from `max 1 start` that does not start a
    subpath, else the last sample. -/
def nextUsable (startsSubpath : List Bool) (start : Nat) : Nat :=
  match ((List.range startsSubpath.length).filter (fun i => decide (max 1 start ≤ i) && !(startsSubpath.getD i true))).head? with
  | some i => i
  | none => startsSubpath.length - 1

theorem next_usable_spec (flags : List Bool) (start : Nat) (h : 0 < flags.length) :
    nextUsable flags start < flags.length := by
  unfold nextUsable
  split
  · rename_i i hi
    have := List.mem_of_mem_head? hi
    simp only [List.mem_filter, List.mem_range] at this
    exact this.1
  · omega

/-- `GetPathStartTangent`: the first available segment tangent, else +x. -/
def startTangent (tangents : List (Option (Rat × Rat))) : Rat × Rat := (tangents.findSome? id).getD (1, 0)

theorem start_tangent_default (n : Nat) : startTangent (List.replicate n none) = (1, 0) := by
  induction n with
  | zero => rfl
  | succ k _ => simp [startTangent, List.replicate_succ]

theorem start_tangent_first (t : Rat × Rat) (rest : List (Option (Rat × Rat))) :
    startTangent (some t :: rest) = t := by
  simp [startTangent]

/-- `ClampFloat`. -/
def clamp (v lo hi : Rat) : Rat := if v < lo then lo else if v > hi then hi else v

theorem clamp_in_range (v lo hi : Rat) (h : lo ≤ hi) : lo ≤ clamp v lo hi ∧ clamp v lo hi ≤ hi := by
  unfold clamp
  split
  · constructor <;> grind
  · split <;> constructor <;> grind

/-- `IsValidPositiveAdvance`. -/
inductive F | finite (r : Rat) | nan | inf

def validAdvance : F → Bool
  | .finite r => decide (r > 0)
  | _ => false

theorem valid_advance_spec (x : F) : validAdvance x = true ↔ ∃ r, x = .finite r ∧ 0 < r := by
  cases x <;> simp [validAdvance]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextPathLayoutPlanner.Part01"
  let f := "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.Part01.cs"
  [ ⟨``ellipse_points_spec, .impl, s, f, "L226-L265", [], "Stretched ellipses map all 17 sample points of a renderable box, or nothing."⟩,
    ⟨``map_all_fails, .impl, s, f, "L226-L265", [], "One unmappable point abandons the whole stretched shape."⟩,
    ⟨``poly_points_spec, .impl, s, f, "L267-L302", [], "Stretched polylines map every point of a non-empty polyline, or nothing."⟩,
    ⟨``ranges_nonempty, .impl, s, f, "L340-L356", [], "Text-element ranges are non-empty and in order."⟩,
    ⟨``lower_bound_in_range, .impl, s, f, "L442-L463", [], "The segment binary search stays within its bounds."⟩,
    ⟨``next_usable_spec, .impl, s, f, "L465-L476", [], "The next usable segment index is always a valid sample index."⟩,
    ⟨``start_tangent_first, .impl, s, f, "L478-L491", [], "The start tangent is the first available segment tangent."⟩,
    ⟨``start_tangent_default, .impl, s, f, "L478-L491", [], "Without any tangent the path starts along +x."⟩,
    ⟨``clamp_in_range, .impl, s, f, "L571-L579", [], "Clamped values stay within [min, max]."⟩,
    ⟨``valid_advance_spec, .impl, s, f, "L581-L584", [], "Valid advances are finite and positive."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathLayoutPlannerPart01Depth
