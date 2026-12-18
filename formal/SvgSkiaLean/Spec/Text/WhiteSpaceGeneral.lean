import SvgSkiaLean.Spec.Text.Content

/-!
  # SVG 1.1 §10.15 White space handling — general theorems

  `Content.lean` gives the `xml:space` processing (`spaceDefault`, `spacePreserve`) with worked
  examples. These theorems hold for every input:

  * `default`: the result contains no newline or tab, never starts or ends with a space, never has
    two spaces in a row, keeps every other character in order, and processing it again changes
    nothing;
  * `preserve`: the result contains no newline or tab, keeps every position, and keeps every other
    character in place.
-/

namespace SvgSkiaLean.Spec.Text.WhiteSpaceGeneral

open SvgSkiaLean.Spec.Text.Content

/-- No two adjacent spaces. -/
def noDoubleSpace : List Char → Bool
  | a :: b :: r => !(a == ' ' && b == ' ') && noDoubleSpace (b :: r)
  | _ => true

theorem collapse_cons (d : Char) (rest : List Char)
    (hx : ∀ r, d = ' ' → rest = ' ' :: r → False) :
    collapseSpaces (d :: rest) = d :: collapseSpaces rest := by
  rw [collapseSpaces.eq_3 d rest hx]

theorem collapse_nil_iff (l : List Char) : collapseSpaces l = [] ↔ l = [] := by
  induction l using collapseSpaces.induct with
  | case1 => simp [collapseSpaces]
  | case2 rest ih => simp [collapseSpaces, ih]
  | case3 c rest _ => simp [collapseSpaces]

theorem collapse_head (l : List Char) : (collapseSpaces l).head? = l.head? := by
  induction l using collapseSpaces.induct with
  | case1 => simp [collapseSpaces]
  | case2 rest ih => simp [collapseSpaces, ih]
  | case3 c rest _ => simp [collapseSpaces]

theorem collapse_mem (l : List Char) (c : Char) (h : c ∈ collapseSpaces l) : c ∈ l := by
  induction l using collapseSpaces.induct with
  | case1 => simp [collapseSpaces] at h
  | case2 rest ih =>
    rw [collapseSpaces] at h
    have := ih h
    simp_all
  | case3 d rest hx ih =>
    rw [collapse_cons d rest hx] at h
    simp only [List.mem_cons] at h ⊢
    rcases h with h | h
    · exact Or.inl h
    · exact Or.inr (ih h)

theorem collapse_no_double (l : List Char) : noDoubleSpace (collapseSpaces l) = true := by
  induction l using collapseSpaces.induct with
  | case1 => simp [collapseSpaces, noDoubleSpace]
  | case2 rest ih => rw [collapseSpaces]; exact ih
  | case3 d rest hx ih =>
    rw [collapse_cons d rest hx]
    cases hc : collapseSpaces rest with
    | nil => simp [noDoubleSpace]
    | cons h t =>
      have hh : rest.head? = some h := by rw [← collapse_head, hc]; rfl
      rw [hc] at ih
      simp only [noDoubleSpace, ih, Bool.and_true, Bool.not_eq_true']
      cases rest with
      | nil => simp at hh
      | cons r rs =>
        simp only [List.head?_cons, Option.some.injEq] at hh
        subst hh
        by_cases hd : d = ' '
        · by_cases hr : r = ' '
          · exact absurd (hx rs hd (by rw [hr])) id
          · simp [hd, hr]
        · simp [hd]

theorem collapse_filter (l : List Char) :
    (collapseSpaces l).filter (· != ' ') = l.filter (· != ' ') := by
  induction l using collapseSpaces.induct with
  | case1 => simp [collapseSpaces]
  | case2 rest ih => rw [collapseSpaces, ih]; simp
  | case3 d rest hx ih => rw [collapse_cons d rest hx, List.filter_cons, List.filter_cons, ih]

theorem collapse_get_last (l : List Char) : (collapseSpaces l).getLast? = l.getLast? := by
  induction l using collapseSpaces.induct with
  | case1 => simp [collapseSpaces]
  | case2 rest ih => rw [collapseSpaces, ih]; simp [List.getLast?_cons]
  | case3 d rest hx ih =>
    rw [collapse_cons d rest hx, List.getLast?_cons, List.getLast?_cons, ih]

theorem collapse_id (l : List Char) (h : noDoubleSpace l = true) : collapseSpaces l = l := by
  induction l using collapseSpaces.induct with
  | case1 => rfl
  | case2 rest _ => simp [noDoubleSpace] at h
  | case3 d rest hx ih =>
    rw [collapse_cons d rest hx]
    congr 1
    apply ih
    cases rest with
    | nil => rfl
    | cons r rs => simp only [noDoubleSpace, Bool.and_eq_true] at h; exact h.2

/-! ### `dropWhile` on spaces -/

theorem head_drop_while (l : List Char) :
    (l.dropWhile (· == ' ')).head? ≠ some ' ' := by
  induction l with
  | nil => simp
  | cons c t ih =>
    rw [List.dropWhile_cons]
    by_cases hc : c = ' '
    · simp [hc, ih]
    · simp [hc]

theorem drop_while_get_last (l : List Char) (h : l.dropWhile (· == ' ') ≠ []) :
    (l.dropWhile (· == ' ')).getLast? = l.getLast? := by
  induction l with
  | nil => simp
  | cons c t ih =>
    rw [List.dropWhile_cons] at h ⊢
    by_cases hc : c = ' '
    · simp only [hc, beq_self_eq_true, ite_true] at h ⊢
      rw [ih h, List.getLast?_cons]
      cases t with
      | nil => simp at h
      | cons x xs => simp [List.getLast?_cons]
    · simp [hc]

theorem drop_while_filter (l : List Char) :
    (l.dropWhile (· == ' ')).filter (· != ' ') = l.filter (· != ' ') := by
  induction l with
  | nil => simp
  | cons c t ih =>
    rw [List.dropWhile_cons]
    by_cases hc : c = ' '
    · simp [hc, ih]
    · simp [hc]

theorem drop_while_id (l : List Char) (h : l.head? ≠ some ' ') : l.dropWhile (· == ' ') = l := by
  cases l with
  | nil => rfl
  | cons c t =>
    have hc : c ≠ ' ' := by intro e; exact h (by simp [e])
    simp [hc]

/-! ### `stripSpaces` -/

theorem strip_head (l : List Char) : (stripSpaces l).head? ≠ some ' ' := by
  unfold stripSpaces
  rw [List.head?_reverse]
  intro h
  have hne : (l.dropWhile (· == ' ')).reverse.dropWhile (· == ' ') ≠ [] := by
    intro e; rw [e] at h; simp at h
  rw [drop_while_get_last _ hne, List.getLast?_reverse] at h
  exact head_drop_while l h

theorem strip_last (l : List Char) : (stripSpaces l).getLast? ≠ some ' ' := by
  unfold stripSpaces
  rw [List.getLast?_reverse]
  exact head_drop_while _

theorem strip_filter (l : List Char) : (stripSpaces l).filter (· != ' ') = l.filter (· != ' ') := by
  unfold stripSpaces
  rw [List.filter_reverse, drop_while_filter, ← List.filter_reverse, List.reverse_reverse, drop_while_filter]

theorem strip_mem (l : List Char) (c : Char) (h : c ∈ stripSpaces l) : c ∈ l := by
  unfold stripSpaces at h
  rw [List.mem_reverse] at h
  have h1 := (List.dropWhile_sublist _).subset h
  rw [List.mem_reverse] at h1
  exact (List.dropWhile_sublist _).subset h1

theorem strip_id (l : List Char) (h1 : l.head? ≠ some ' ') (h2 : l.getLast? ≠ some ' ') :
    stripSpaces l = l := by
  unfold stripSpaces
  rw [drop_while_id l h1, drop_while_id l.reverse (by rw [List.head?_reverse]; exact h2), List.reverse_reverse]

/-! ### `xml:space="default"` -/

/-- The input after newline removal and tab mapping. -/
def mapped (cs : List Char) : List Char :=
  (cs.filter (· != '\n')).map (fun c => if c == '\t' then ' ' else c)

theorem mapped_mem (cs : List Char) (c : Char) (h : c ∈ mapped cs) : c ≠ '\n' ∧ c ≠ '\t' := by
  unfold mapped at h
  simp only [List.mem_map, List.mem_filter] at h
  obtain ⟨x, ⟨_, hx⟩, rfl⟩ := h
  by_cases ht : x = '\t'
  · simp [ht]
  · simp_all

theorem mapped_filter (cs : List Char) :
    (mapped cs).filter (· != ' ') = cs.filter (fun c => c != ' ' && c != '\n' && c != '\t') := by
  unfold mapped
  induction cs with
  | nil => simp
  | cons c t ih =>
    by_cases hn : c = '\n'
    · simpa [hn] using ih
    · by_cases ht : c = '\t'
      · simpa [hn, ht] using ih
      · by_cases hs : c = ' '
        · simpa [hn, ht, hs] using ih
        · simpa [List.filter_cons, hn, ht, hs] using ih

/-- Default processing removes every newline and tab. -/
theorem default_no_newline_tab (cs : List Char) (c : Char) (h : c ∈ spaceDefault cs) :
    c ≠ '\n' ∧ c ≠ '\t' :=
  mapped_mem cs c (strip_mem _ c (collapse_mem _ c h))

/-- Default processing never starts or ends with a space. -/
theorem default_no_edge_space (cs : List Char) :
    (spaceDefault cs).head? ≠ some ' ' ∧ (spaceDefault cs).getLast? ≠ some ' ' := by
  unfold spaceDefault
  rw [collapse_head, collapse_get_last]
  exact ⟨strip_head _, strip_last _⟩

/-- Default processing never leaves two spaces in a row. -/
theorem default_no_double_space (cs : List Char) : noDoubleSpace (spaceDefault cs) = true :=
  collapse_no_double _

/-- Every character other than space, newline and tab survives, in order. -/
theorem default_keeps_content (cs : List Char) :
    (spaceDefault cs).filter (· != ' ') = cs.filter (fun c => c != ' ' && c != '\n' && c != '\t') := by
  unfold spaceDefault
  rw [collapse_filter, strip_filter]
  exact mapped_filter cs

theorem mapped_id (cs : List Char) (h : ∀ c ∈ cs, c ≠ '\n' ∧ c ≠ '\t') : mapped cs = cs := by
  unfold mapped
  rw [List.filter_eq_self.mpr (fun c hc => by simp [(h c hc).1])]
  conv => rhs; rw [← List.map_id cs]
  apply List.map_congr_left
  intro c hc
  simp [(h c hc).2]

/-- Processing the result again changes nothing. -/
theorem default_idempotent (cs : List Char) : spaceDefault (spaceDefault cs) = spaceDefault cs := by
  have hm : mapped (spaceDefault cs) = spaceDefault cs := mapped_id _ (default_no_newline_tab cs)
  have he := default_no_edge_space cs
  show collapseSpaces (stripSpaces (mapped (spaceDefault cs))) = spaceDefault cs
  rw [hm, strip_id _ he.1 he.2, collapse_id _ (default_no_double_space cs)]

/-! ### `xml:space="preserve"` -/

/-- Preserve processing removes every newline and tab. -/
theorem preserve_no_newline_tab (cs : List Char) (c : Char) (h : c ∈ spacePreserve cs) :
    c ≠ '\n' ∧ c ≠ '\t' := by
  unfold spacePreserve at h
  simp only [List.mem_map] at h
  obtain ⟨x, _, rfl⟩ := h
  by_cases hx : x = '\n' ∨ x = '\t'
  · rcases hx with hx | hx <;> simp [hx]
  · simp only [not_or] at hx; simp [hx.1, hx.2]

/-- Preserve processing keeps every other character at its position. -/
theorem preserve_keeps_position (cs : List Char) (i : Nat) (c : Char) (hc : c ≠ '\n' ∧ c ≠ '\t')
    (h : cs[i]? = some c) : (spacePreserve cs)[i]? = some c := by
  unfold spacePreserve
  rw [List.getElem?_map, h]
  simp [hc.1, hc.2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let r := ["text.WhiteSpace", "attribute.xml:space"]
  [ ⟨``default_no_newline_tab, .spec, s, "spec:text.html#WhiteSpace", "-", r,
      "For every input, xml:space=default output contains no newline or tab."⟩,
    ⟨``default_no_edge_space, .spec, s, "spec:text.html#WhiteSpace", "-", r,
      "For every input, xml:space=default output never starts or ends with a space."⟩,
    ⟨``default_no_double_space, .spec, s, "spec:text.html#WhiteSpace", "-", r,
      "For every input, xml:space=default output never has two spaces in a row."⟩,
    ⟨``default_keeps_content, .spec, s, "spec:text.html#WhiteSpace", "-", r,
      "xml:space=default keeps every character other than space, newline and tab, in order."⟩,
    ⟨``default_idempotent, .spec, s, "spec:text.html#WhiteSpace", "-", r,
      "xml:space=default processing is idempotent."⟩,
    ⟨``preserve_no_newline_tab, .spec, s, "spec:text.html#WhiteSpace", "-", r,
      "For every input, xml:space=preserve output contains no newline or tab."⟩,
    ⟨``preserve_keeps_position, .spec, s, "spec:text.html#WhiteSpace", "-", r,
      "xml:space=preserve keeps every other character at its position."⟩ ]

end SvgSkiaLean.Spec.Text.WhiteSpaceGeneral
