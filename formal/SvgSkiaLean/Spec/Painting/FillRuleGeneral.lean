import SvgSkiaLean.Spec.Painting.FillRule

/-!
  # SVG 1.1 §11.3 `fill-rule` — general theorems for integer polygons

  `FillRule.lean` gives the winding number of a closed integer polygon (`polygonWinding`) with the
  star and square examples. These theorems hold for every polygon and point:

  * a point strictly above or strictly below every vertex has winding number 0 (it is outside under
    both rules);
  * reversing an edge negates its crossing, so each edge contributes with the sign of its
    direction;
  * translating the polygon and the point together changes neither the winding number nor the
    `nonzero`/`evenodd` result.
-/

namespace SvgSkiaLean.Spec.Painting.FillRuleGeneral

open SvgSkiaLean.Spec.Painting.FillRule

theorem edges_mem (poly : List IPt) (e : IPt × IPt) (h : e ∈ edges poly) : e.1 ∈ poly ∧ e.2 ∈ poly := by
  cases poly with
  | nil => simp [edges] at h
  | cons q qs =>
    simp only [edges] at h
    exact ⟨List.of_mem_zip h |>.1, by
      have := (List.of_mem_zip h).2
      simp only [List.mem_append, List.mem_singleton] at this
      rcases this with h' | h'
      · exact List.mem_cons_of_mem _ h'
      · rw [h']; exact List.mem_cons_self⟩

theorem sum_zero_of_all (l : List (IPt × IPt)) (f : IPt × IPt → Int) (h : ∀ e ∈ l, f e = 0) :
    (l.map f).sum = 0 := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.map_cons, List.sum_cons]
    rw [h x (by simp), ih (fun e he => h e (by simp [he]))]
    rfl

/-- A point strictly below every vertex (smaller y) is not wound around. -/
theorem below_all_zero (poly : List IPt) (p : IPt) (h : ∀ v ∈ poly, p.2 < v.2) :
    polygonWinding poly p = 0 := by
  unfold polygonWinding
  apply sum_zero_of_all
  intro e he
  have ⟨h1, h2⟩ := edges_mem poly e he
  have ha := h _ h1
  have hb := h _ h2
  unfold edgeCrossing
  simp only
  split <;> (try split) <;> first | rfl | omega

/-- A point at or above every vertex (y at least every vertex's y) is not wound around. -/
theorem above_all_zero (poly : List IPt) (p : IPt) (h : ∀ v ∈ poly, v.2 ≤ p.2) :
    polygonWinding poly p = 0 := by
  unfold polygonWinding
  apply sum_zero_of_all
  intro e he
  have ⟨h1, h2⟩ := edges_mem poly e he
  have ha := h _ h1
  have hb := h _ h2
  unfold edgeCrossing
  simp only
  split <;> (try split) <;> first | rfl | omega

/-- Reversing an edge negates its crossing. -/
theorem edge_reverse (p a b : IPt) : edgeCrossing p b a = -edgeCrossing p a b := by
  unfold edgeCrossing
  simp only
  have key : (a.1 - b.1) * (p.2 - b.2) - (p.1 - b.1) * (a.2 - b.2) =
      -((b.1 - a.1) * (p.2 - a.2) - (p.1 - a.1) * (b.2 - a.2)) := by grind
  rw [key]
  generalize (b.1 - a.1) * (p.2 - a.2) - (p.1 - a.1) * (b.2 - a.2) = X
  split <;> split <;> (try split) <;> (try split) <;> omega

/-! ### Translation -/

def shift (d q : IPt) : IPt := (q.1 + d.1, q.2 + d.2)

theorem edge_shift (d p a b : IPt) : edgeCrossing (shift d p) (shift d a) (shift d b) = edgeCrossing p a b := by
  unfold edgeCrossing shift
  simp only
  have e1 : b.1 + d.1 - (a.1 + d.1) = b.1 - a.1 := by omega
  have e2 : p.2 + d.2 - (a.2 + d.2) = p.2 - a.2 := by omega
  have e3 : p.1 + d.1 - (a.1 + d.1) = p.1 - a.1 := by omega
  have e4 : b.2 + d.2 - (a.2 + d.2) = b.2 - a.2 := by omega
  rw [e1, e2, e3, e4]
  have l1 : (a.2 + d.2 ≤ p.2 + d.2) = (a.2 ≤ p.2) := propext ⟨fun h => by omega, fun h => by omega⟩
  have l2 : (p.2 + d.2 < b.2 + d.2) = (p.2 < b.2) := propext ⟨fun h => by omega, fun h => by omega⟩
  have l3 : (b.2 + d.2 ≤ p.2 + d.2) = (b.2 ≤ p.2) := propext ⟨fun h => by omega, fun h => by omega⟩
  have l4 : (p.2 + d.2 < a.2 + d.2) = (p.2 < a.2) := propext ⟨fun h => by omega, fun h => by omega⟩
  simp only [l1, l2, l3, l4]

theorem edges_shift (d : IPt) (poly : List IPt) :
    edges (poly.map (shift d)) = (edges poly).map (fun e => (shift d e.1, shift d e.2)) := by
  cases poly with
  | nil => rfl
  | cons q qs =>
    simp only [edges, List.map_cons]
    rw [show qs.map (shift d) ++ [shift d q] = (qs ++ [q]).map (shift d) by simp,
        ← List.map_cons, List.zip_map]
    rfl

/-- Moving the polygon and the point together does not change the winding number. -/
theorem winding_translate (d : IPt) (poly : List IPt) (p : IPt) :
    polygonWinding (poly.map (shift d)) (shift d p) = polygonWinding poly p := by
  unfold polygonWinding
  rw [edges_shift, List.map_map]
  congr 1
  apply List.map_congr_left
  intro e _
  exact edge_shift d p e.1 e.2

/-- Moving the polygon and the point together does not change either fill-rule result. -/
theorem inside_translate (r : FillRule) (d : IPt) (poly : List IPt) (p : IPt) :
    polygonInside r (poly.map (shift d)) (shift d p) = polygonInside r poly p := by
  cases r <;> simp [polygonInside, winding_translate]

/-- Under both rules, a point strictly above or below every vertex is outside. -/
theorem outside_beyond_vertices (r : FillRule) (poly : List IPt) (p : IPt)
    (h : (∀ v ∈ poly, p.2 < v.2) ∨ (∀ v ∈ poly, v.2 ≤ p.2)) : polygonInside r poly p = false := by
  have hw : polygonWinding poly p = 0 := by
    rcases h with h | h
    · exact below_all_zero poly p h
    · exact above_all_zero poly p h
  cases r <;> simp [polygonInside, hw]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let a := "spec:painting.html#FillProperties"
  let r := ["painting.FillProperties", "property.fill-rule", "property.clip-rule"]
  [ ⟨``below_all_zero, .spec, s, a, "-", r,
      "For every polygon, a point strictly below every vertex has winding number 0."⟩,
    ⟨``above_all_zero, .spec, s, a, "-", r,
      "For every polygon, a point at or above every vertex has winding number 0."⟩,
    ⟨``outside_beyond_vertices, .spec, s, a, "-", r,
      "Under nonzero and evenodd, a point beyond every vertex vertically is outside."⟩,
    ⟨``edge_reverse, .spec, s, a, "-", r,
      "Reversing an edge negates its crossing: each edge counts with the sign of its direction."⟩,
    ⟨``winding_translate, .spec, s, a, "-", r,
      "Translating the polygon and the point together preserves the winding number."⟩,
    ⟨``inside_translate, .spec, s, a, "-", r,
      "Translating the polygon and the point together preserves the nonzero and evenodd results."⟩ ]

end SvgSkiaLean.Spec.Painting.FillRuleGeneral
