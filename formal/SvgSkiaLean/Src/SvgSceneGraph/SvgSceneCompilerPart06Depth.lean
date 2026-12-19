import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs — quantified laws

  Marker segment vertices, usable tangent vectors and `overflow` parsing.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart06Depth

abbrev P := Int × Int

/-- `AddMarkerSegment` (vertex part): `(point, startsSubpath)`; the start vertex is added only
    when the last vertex is not already at the segment start. -/
def addMarkerSegment (vs : List (P × Bool)) (s e : P) : List (P × Bool) :=
  (if vs.getLast?.map (·.1) = some s then vs else vs ++ [(s, true)]) ++ [(e, false)]

/-- The existing vertices are kept, the segment always ends with a non-start vertex at `e`
    preceded by a vertex at `s`, and at most two vertices are added. -/
theorem add_marker_segment_shape (vs : List (P × Bool)) (s e : P) :
    vs <+: addMarkerSegment vs s e ∧
    (addMarkerSegment vs s e).getLast? = some (e, false) ∧
    ((addMarkerSegment vs s e).dropLast.getLast?.map (·.1) = some s) ∧
    (addMarkerSegment vs s e).length ≤ vs.length + 2 := by
  unfold addMarkerSegment
  split
  · rename_i h
    refine ⟨List.prefix_append _ _, by simp, ?_, by simp⟩
    rw [List.dropLast_concat]; exact h
  · refine ⟨by rw [List.append_assoc]; exact List.prefix_append _ _, by simp, ?_, by simp⟩
    rw [List.dropLast_concat]; simp

/-- `IsUsableVector(SKPoint)` with the 0.001 threshold scaled to `eps`. -/
def usable (eps : Int) (v : P) : Bool := decide (eps < v.1.natAbs) || decide (eps < v.2.natAbs)

/-- `IsUsableVector(SKPoint?, out value)`. -/
def usableVector (eps : Int) (v : Option P) : Option P :=
  match v with
  | some c => if usable eps c then some c else none
  | none => none

/-- A vector is returned unchanged exactly when it is present and long enough on some axis; the
    zero vector is never usable for a non-negative threshold. -/
theorem usable_vector_iff (eps : Int) (v : Option P) (c : P) :
    (usableVector eps v = some c ↔ v = some c ∧ (eps < c.1.natAbs ∨ eps < c.2.natAbs)) ∧
    (0 ≤ eps → usableVector eps (some (0, 0)) = none) := by
  constructor
  · cases v with
    | none => simp [usableVector]
    | some d =>
      by_cases h : usable eps d = true
      · simp only [usableVector, h, ↓reduceIte, Option.some.injEq]
        simp only [usable, Bool.or_eq_true, decide_eq_true_eq] at h
        constructor
        · rintro rfl; exact ⟨rfl, h⟩
        · rintro ⟨rfl, _⟩; rfl
      · simp only [usableVector, h, Bool.false_eq_true, ↓reduceIte, reduceCtorEq, false_iff, not_and,
          Option.some.injEq]
        simp only [usable, Bool.or_eq_true, decide_eq_true_eq, not_or] at h
        rintro rfl; omega
  · intro he; simp [usableVector, usable]; omega

inductive Overflow | visible | hidden | scroll | auto | inherit
  deriving DecidableEq

/-- `TryParseOverflow`: converter failures (exceptions or non-overflow results) are `none`. -/
def tryParseOverflow (convert : String → Option Overflow) (value : String) : Bool × Overflow :=
  match convert value with
  | some o => (true, o)
  | none => (false, .hidden)

theorem try_parse_overflow_fallback (convert : String → Option Overflow) (value : String) :
    ((tryParseOverflow convert value).1 = true ↔ (convert value).isSome = true) ∧
    ((tryParseOverflow convert value).1 = false → (tryParseOverflow convert value).2 = .hidden) ∧
    (∀ o, convert value = some o → (tryParseOverflow convert value).2 = o) := by
  unfold tryParseOverflow
  cases convert value <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part06"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs"
  [ ⟨``add_marker_segment_shape, .impl, s, f, "L17-L32", [], "Marker segments append a start vertex only when needed and always end at the segment end."⟩,
    ⟨``usable_vector_iff, .impl, s, f, "L134-L144", [], "Only present vectors above the threshold are usable, and they are returned unchanged."⟩,
    ⟨``try_parse_overflow_fallback, .impl, s, f, "L536-L552", [], "Overflow parsing returns the converted value or falls back to hidden."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart06Depth
