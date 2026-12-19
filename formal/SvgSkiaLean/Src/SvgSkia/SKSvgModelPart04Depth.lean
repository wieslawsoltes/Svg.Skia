import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.Model.Part04.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgModelPart04Depth

/-- Text metrics memo cache tagged with the script mutation version. -/
structure Memo (K V : Type) where
  version : Nat
  entries : K → Option V

/-- `GetMetrics`: a version change clears the cache; misses compute and store. -/
def getMetrics {K V : Type} [DecidableEq K] (m : Memo K V) (ver : Nat) (k : K) (compute : K → V) : V × Memo K V :=
  let base : K → Option V := if m.version = ver then m.entries else fun _ => none
  match base k with
  | some v => (v, ⟨ver, base⟩)
  | none => (compute k, ⟨ver, fun j => if j = k then some (compute k) else base j⟩)

/-- After a version change the metrics are always freshly computed. -/
theorem get_metrics_fresh_after_mutation {K V : Type} [DecidableEq K] (m : Memo K V) (ver : Nat) (k : K)
    (compute : K → V) (h : m.version ≠ ver) : (getMetrics m ver k compute).1 = compute k := by
  simp [getMetrics, h]

/-- A repeated query at the same version returns the cached value. -/
theorem get_metrics_stable {K V : Type} [DecidableEq K] (m : Memo K V) (ver : Nat) (k : K) (compute : K → V) :
    let r := getMetrics m ver k compute
    (getMetrics r.2 ver k compute).1 = r.1 := by
  by_cases hv : m.version = ver
  · cases h : m.entries k <;> simp [getMetrics, hv, h]
  · simp [getMetrics, hv]

/-- `TryBeginTextSelection`: a collapsed selection at a valid caret. -/
structure Sel where
  anchor : Int
  focus : Int
  nchars : Nat

def beginSelection (hasElement caretOk : Bool) (anchor : Int) : Option Sel :=
  if hasElement && caretOk then some ⟨anchor, anchor, 0⟩ else none

theorem begin_selection_collapsed (e c : Bool) (a : Int) (s : Sel) (h : beginSelection e c a = some s) :
    s.anchor = a ∧ s.focus = a ∧ s.nchars = 0 ∧ e = true ∧ c = true := by
  cases e <;> cases c <;> simp [beginSelection] at h
  subst h; simp

/-- `ClearTextSelection`: `(selections', rerendered)`. -/
def clearSelection {S : Type} (selections : List S) (sceneReady : Bool) : List S × Bool :=
  ([], !selections.isEmpty && sceneReady)

theorem clear_selection_spec {S : Type} (sel : List S) (ready : Bool) :
    (clearSelection sel ready).1 = [] ∧ ((clearSelection sel ready).2 = true ↔ sel ≠ [] ∧ ready = true) := by
  cases sel <;> cases ready <;> simp [clearSelection]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.Model.Part04"
  let f := "src/Svg.Skia/SKSvg.Model.Part04.cs"
  [ ⟨``get_metrics_fresh_after_mutation, .impl, s, f, "L102-L123", [], "Script mutations invalidate cached text metrics."⟩,
    ⟨``get_metrics_stable, .impl, s, f, "L102-L123", [], "Repeated metric queries at one mutation version agree."⟩,
    ⟨``begin_selection_collapsed, .impl, s, f, "L264-L290", [], "Beginning a selection needs an element and a valid caret and starts collapsed."⟩,
    ⟨``clear_selection_spec, .impl, s, f, "L408-L421", [], "Clearing empties the selection and re-renders only when one existed."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgModelPart04Depth
