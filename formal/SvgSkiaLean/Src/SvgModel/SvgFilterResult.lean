import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/SvgFilterResult.cs, SvgFilterPrimitiveContext.cs — named filter results.
-/

namespace SvgSkiaLean.Src.SvgModel.SvgFilterResult

/-- Named results: a lookup returns the most recent result with that key (later `result` names
    shadow earlier ones, SVG 1.1 §15.7.3). -/
def lookup (results : List (String × Nat)) (key : String) : Option Nat :=
  (results.find? (fun r => r.1 == key)).map Prod.snd

def push (results : List (String × Nat)) (key : String) (v : Nat) : List (String × Nat) := (key, v) :: results

theorem latest_result_wins (rs : List (String × Nat)) (k : String) (v : Nat) : lookup (push rs k v) k = some v := by
  simp [lookup, push]

theorem other_keys_unaffected (rs : List (String × Nat)) (k k' : String) (v : Nat) (h : k' ≠ k) :
    lookup (push rs k v) k' = lookup rs k' := by
  have hk : (k == k') = false := by
    simp only [beq_eq_false_iff_ne, ne_eq]; intro e; exact h e.symm
  simp [lookup, push, hk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgFilterResult"
  [
    ⟨``latest_result_wins, .impl, s, "src/Svg.Model/SvgFilterResult.cs", "L8-L22", ["filters.FilterPrimitiveResultAttribute", "attribute.result"],
      "The most recent primitive with a given result name wins."⟩,
    ⟨``other_keys_unaffected, .impl, s, "src/Svg.Model/SvgFilterPrimitiveContext.cs", "L8-L34", ["filters.FilterPrimitiveInAttribute", "attribute.in"],
      "Adding a result does not change lookups of other names."⟩ ]

end SvgSkiaLean.Src.SvgModel.SvgFilterResult
