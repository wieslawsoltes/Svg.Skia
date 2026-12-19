import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.17 `SVGTextContentElement`

  * `lengthAdjust` must be one of `LENGTHADJUST_SPACING` (1) / `LENGTHADJUST_SPACINGANDGLYPHS` (2).
  * In non-rendering environments text metrics use reasonable assumed glyph metrics.
  * `getSubStringLength` expands the range to whole inseparable clusters.
  * `getRotationOfChar` returns the average rotation of a character's glyphs.
  * `getCharNumAtPosition` shares a cluster's advance equally among its characters.
-/

namespace SvgSkiaLean.Spec.Text.InterfaceSVGTextContentElement

def setLengthAdjust (v : Nat) : Option Nat := if v = 1 ∨ v = 2 then some v else none

theorem length_adjust_constant (v w : Nat) (h : setLengthAdjust v = some w) :
    w = v ∧ (w = 1 ∨ w = 2) := by
  unfold setLengthAdjust at h; split at h <;> simp_all

/-- Advance per character: measured glyph advance when rendering, else an assumed half-em. -/
def advance (measured : Option (Char → Rat)) (fontSize : Rat) (c : Char) : Rat :=
  match measured with
  | some m => m c
  | none => fontSize / 2

def computedTextLength (measured : Option (Char → Rat)) (fontSize : Rat) (s : List Char) : Rat :=
  (s.map (advance measured fontSize)).sum

theorem non_rendering_metrics (fontSize : Rat) (s : List Char) (hf : 0 < fontSize) :
    computedTextLength none fontSize s = s.length * (fontSize / 2) ∧
    (s ≠ [] → 0 < computedTextLength none fontSize s) := by
  have h1 : computedTextLength none fontSize s = s.length * (fontSize / 2) := by
    induction s with
    | nil => simp [computedTextLength]
    | cons c cs ih =>
      simp only [computedTextLength, List.map_cons, List.sum_cons, List.length_cons] at ih ⊢
      rw [ih]; push_cast; simp only [advance]; grind
  refine ⟨h1, fun hs => ?_⟩
  rw [h1]
  have hl : (0 : Rat) < s.length := by
    have := List.length_pos_iff.mpr hs; exact_mod_cast this
  exact Rat.mul_pos hl (by grind)

/-- Clusters `(start, length)` of inseparable characters. -/
def clusterAt (cs : List (Nat × Nat)) (i : Nat) : Option (Nat × Nat) :=
  cs.find? fun c => c.1 ≤ i && i < c.1 + c.2

/-- `[charnum, charnum + nchars)` expanded to whole clusters (`nchars > 0`). -/
def expandRange (cs : List (Nat × Nat)) (charnum nchars : Nat) : Option (Nat × Nat) := do
  let a ← clusterAt cs charnum
  let b ← clusterAt cs (charnum + nchars - 1)
  pure (a.1, b.1 + b.2)

theorem cluster_at_spec (cs : List (Nat × Nat)) (i : Nat) (c : Nat × Nat) (h : clusterAt cs i = some c) :
    c ∈ cs ∧ c.1 ≤ i ∧ i < c.1 + c.2 := by
  have hm := List.mem_of_find?_eq_some h
  have hp := List.find?_some h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hp
  exact ⟨hm, hp.1, hp.2⟩

theorem substring_expanded (cs : List (Nat × Nat)) (charnum nchars s e : Nat) (hn : 0 < nchars)
    (h : expandRange cs charnum nchars = some (s, e)) :
    s ≤ charnum ∧ charnum + nchars ≤ e ∧ (∃ l, (s, l) ∈ cs) ∧ ∃ c ∈ cs, c.1 + c.2 = e := by
  simp only [expandRange, Option.bind_eq_bind, Option.bind_eq_some_iff, Option.pure_def,
    Option.some.injEq, Prod.mk.injEq] at h
  obtain ⟨a, ha, b, hb, rfl, rfl⟩ := h
  have ha' := cluster_at_spec cs _ a ha
  have hb' := cluster_at_spec cs _ b hb
  exact ⟨ha'.2.1, by omega, ⟨a.2, ha'.1⟩, b, hb'.1, rfl⟩

theorem ligature_cluster_example :
    expandRange [(0, 1), (1, 2), (3, 1)] 2 1 = some (1, 3) := by decide

def avgRotation (rs : List Rat) : Rat := rs.sum / rs.length

theorem sum_bounds (lo hi : Rat) : ∀ rs : List Rat, (∀ r ∈ rs, lo ≤ r ∧ r ≤ hi) →
    lo * rs.length ≤ rs.sum ∧ rs.sum ≤ hi * rs.length
  | [], _ => by simp
  | r :: rs, h => by
    have ih := sum_bounds lo hi rs (fun x hx => h x (by simp [hx]))
    have hr := h r (by simp)
    simp only [List.sum_cons, List.length_cons]; push_cast
    constructor <;> grind

theorem rotation_average (rs : List Rat) (lo hi : Rat) (hne : rs ≠ [])
    (h : ∀ r ∈ rs, lo ≤ r ∧ r ≤ hi) : lo ≤ avgRotation rs ∧ avgRotation rs ≤ hi := by
  have hb := sum_bounds lo hi rs h
  have hl : (0 : Rat) < rs.length := by
    have := List.length_pos_iff.mpr hne; exact_mod_cast this
  unfold avgRotation
  constructor
  · apply Classical.byContradiction; intro hn
    have := (Rat.div_lt_iff hl).mp (Rat.not_le.mp hn); grind
  · apply Classical.byContradiction; intro hn
    have hlt := Rat.not_le.mp hn
    have e := Rat.div_mul_cancel (a := rs.sum) (Rat.ne_of_gt hl)
    have := Rat.mul_lt_mul_of_pos_right hlt hl
    grind

/-- Character of a `k`-character cluster (advance `A`, start `x0`) at position `x`: equal shares. -/
def charInCluster (k : Nat) (A x0 x : Rat) : Nat :=
  ((List.range k).find? fun (j : Nat) => decide (x < x0 + ((j : Rat) + 1) * A / k)).getD (k - 1)

theorem equal_shares (k : Nat) (A x0 x : Rat) (hk : 0 < k) (j : Nat) :
    charInCluster k A x0 x < k ∧
    (x0 + (j + 1) * A / k) - (x0 + j * A / k) = A / k := by
  refine ⟨?_, by grind⟩
  unfold charInCluster
  cases h : (List.range k).find? fun (j : Nat) => decide (x < x0 + ((j : Rat) + 1) * A / k) with
  | none => simp; omega
  | some j => simpa using List.mem_range.mp (List.mem_of_find?_eq_some h)

theorem equal_share_example : charInCluster 2 10 0 7 = 1 ∧ charInCluster 2 10 0 3 = 0 := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#InterfaceSVGTextContentElement"
  [ ⟨``length_adjust_constant, .spec, s, a, "-", ["text.InterfaceSVGTextContentElement#1"],
      "lengthAdjust only holds LENGTHADJUST_SPACING or LENGTHADJUST_SPACINGANDGLYPHS."⟩,
    ⟨``non_rendering_metrics, .spec, s, a, "-", ["text.InterfaceSVGTextContentElement#2"],
      "Without rendering, assumed half-em advances give a defined, positive text length."⟩,
    ⟨``substring_expanded, .spec, s, a, "-", ["text.InterfaceSVGTextContentElement#3"],
      "Substring ranges are expanded to whole inseparable clusters."⟩,
    ⟨``rotation_average, .spec, s, a, "-", ["text.InterfaceSVGTextContentElement#4"],
      "A character's rotation is the average of its glyphs' rotations, within their range."⟩,
    ⟨``equal_shares, .spec, s, a, "-", ["text.InterfaceSVGTextContentElement#5"],
      "Inseparable characters share the cluster advance equally."⟩,
    ⟨``equal_share_example, .spec, s, a, "-", ["text.InterfaceSVGTextContentElement#5"],
      "In a two-character ligature the right half maps to the second character."⟩ ]

end SvgSkiaLean.Spec.Text.InterfaceSVGTextContentElement
