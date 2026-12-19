import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorDepth

inductive Terminator | semicolon | block | eof deriving DecidableEq
inductive Kind | none | import | charset | media | other deriving DecidableEq
inductive Action | skip | recurseMedia | applyRule deriving DecidableEq

/-- `ApplyStyleRules` statement dispatch. -/
def action (t : Terminator) (k : Kind) (mediaApplies : Bool) : Action :=
  if t ≠ .block then .skip
  else if k = .media then (if mediaApplies then .recurseMedia else .skip)
  else if k = .none then .applyRule
  else .skip

theorem action_spec (t : Terminator) (k : Kind) (m : Bool) :
    (action t k m = .applyRule ↔ t = .block ∧ k = .none) ∧
    (action t k m = .recurseMedia ↔ t = .block ∧ k = .media ∧ m = true) := by
  cases t <;> cases k <;> cases m <;> decide

/-- `CreateAppliedDeclarations`: blank declarations are dropped, order kept. -/
def applied {D : Type} (blank : D → Bool) (ds : List D) : List D := ds.filter (fun d => !blank d)

theorem applied_spec {D : Type} (blank : D → Bool) (ds : List D) :
    (∀ d ∈ applied blank ds, blank d = false ∧ d ∈ ds) ∧ (applied blank ds).length ≤ ds.length := by
  refine ⟨fun d hd => ?_, List.length_filter_le _ _⟩
  simp only [applied, List.mem_filter, Bool.not_eq_eq_eq_not, Bool.not_true] at hd
  exact ⟨hd.2, hd.1⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs"
  [ ⟨``action_spec, .impl, s, f, "L320-L426", [], "Only block style rules apply; matching @media blocks recurse; other statements are skipped."⟩,
    ⟨``applied_spec, .impl, s, f, "L428-L442", [], "Blank declarations are never applied."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorDepth
