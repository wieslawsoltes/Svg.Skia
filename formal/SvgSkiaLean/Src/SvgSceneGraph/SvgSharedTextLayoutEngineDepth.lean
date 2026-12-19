import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSharedTextLayoutEngine.cs — quantified laws

  Line-area stepping, run text concatenation, nested bidi spans, visual bidi run mapping and
  run-order comparison.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSharedTextLayoutEngineDepth

/-- `AdvanceFragmentOrLine`: next fragment of the current line area, else the next line. -/
def advanceFragmentOrLine (fragmentCount : Nat) (st : Nat × Nat) : Nat × Nat :=
  if st.2 + 1 < fragmentCount then (st.1, st.2 + 1) else (st.1 + 1, 0)

/-- Every step moves strictly forward in (line, fragment) order, and fragment indexes stay
    within the line's fragments. -/
theorem advance_fragment_or_line_forward (n : Nat) (line frag : Nat) :
    let r := advanceFragmentOrLine n (line, frag)
    (r.1 > line ∨ (r.1 = line ∧ r.2 > frag)) ∧ (r.2 < n ∨ r.2 = 0) := by
  simp only [advanceFragmentOrLine]
  split <;> omega

/-- `ConcatenateRunText`. -/
def concatRunText (runs : List (List Char)) : List Char := runs.foldl (· ++ ·) []

theorem concat_run_text_flatten (runs : List (List Char)) :
    concatRunText runs = runs.flatten ∧ (concatRunText runs).length = (runs.map List.length).sum := by
  have h : ∀ acc, runs.foldl (· ++ ·) acc = acc ++ runs.flatten := by
    induction runs with
    | nil => simp
    | cons r rs ih => intro acc; simp [ih, List.append_assoc]
  refine ⟨by simp [concatRunText, h], by simp [concatRunText, h, List.length_flatten]⟩

/-- A run for bidi span creation: text length, whether its `unicode-bidi` is not `normal`, and
    whether it is the paragraph itself with the paragraph's mode and direction. -/
structure BidiRun where
  len : Nat
  nonNormal : Bool
  sameAsParagraph : Bool

/-- `CreateBidiSpans`: `(start, length)` spans for nested embeddings/isolates/overrides. -/
def bidiSpans : List BidiRun → Nat → List (Nat × Nat)
  | [], _ => []
  | r :: rs, idx =>
    (if r.len > 0 && r.nonNormal && !r.sameAsParagraph then [(idx, r.len)] else []) ++ bidiSpans rs (idx + r.len)

/-- Spans lie inside the paragraph text (after their start offset), are non-empty, and there
    is at most one per run. -/
theorem bidi_spans_in_text (runs : List BidiRun) (idx : Nat) :
    (∀ sp ∈ bidiSpans runs idx, idx ≤ sp.1 ∧ 0 < sp.2 ∧ sp.1 + sp.2 ≤ idx + (runs.map BidiRun.len).sum) ∧
    (bidiSpans runs idx).length ≤ runs.length := by
  induction runs generalizing idx with
  | nil => simp [bidiSpans]
  | cons r rs ih =>
    obtain ⟨ih1, ih2⟩ := ih (idx + r.len)
    simp only [bidiSpans, List.map_cons, List.sum_cons, List.length_append, List.length_cons]
    constructor
    · intro sp hsp
      rcases List.mem_append.mp hsp with h | h
      · split at h
        · rename_i hc
          simp only [List.mem_singleton] at h
          subst h
          simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
          exact ⟨Nat.le_refl _, hc.1.1, by omega⟩
        · simp at h
      · have := ih1 sp h; omega
    · split <;> simp <;> omega

/-- The chunking loop of `TryMapVisualBidiRuns` for one bidi run `[s, e)`: each chunk ends at
    the end of the logical run containing its start (`runEnd`), or at `e`. -/
def chunks (runEnd : Nat → Option Nat) : Nat → Nat → Nat → Option (List (Nat × Nat))
  | 0, _, _ => none
  | fuel + 1, s, e =>
    if s ≥ e then some [] else
    match runEnd s with
    | none => none
    | some re =>
      let ce := min e re
      if ce ≤ s then none else ((s, ce) :: ·) <$> chunks runEnd fuel ce e

/-- Successful chunking covers the bidi run exactly: chunks are non-empty, contiguous, inside
    `[s, e)`, and their lengths add up to `e - s` (so the mapped length check can pass). -/
theorem chunks_cover (runEnd : Nat → Option Nat) (fuel s e : Nat) (cs : List (Nat × Nat))
    (h : chunks runEnd fuel s e = some cs) (hse : s ≤ e) :
    (cs.map (fun c => c.2 - c.1)).sum = e - s ∧ ∀ c ∈ cs, s ≤ c.1 ∧ c.1 < c.2 ∧ c.2 ≤ e := by
  induction fuel generalizing s cs with
  | zero => simp [chunks] at h
  | succ n ih =>
    simp only [chunks] at h
    split at h
    · simp only [Option.some.injEq] at h; subst h; simp; omega
    · split at h
      · simp at h
      · rename_i re _
        split at h
        · simp at h
        · rename_i hce
          cases hr : chunks runEnd n (min e re) e with
          | none => simp [hr] at h
          | some rest =>
            simp only [hr, Option.map_eq_map, Option.map_some, Option.some.injEq] at h
            subst h
            obtain ⟨h1, h2⟩ := ih (min e re) rest hr (by omega)
            refine ⟨by simp only [List.map_cons, List.sum_cons]; omega, ?_⟩
            intro c hc
            rcases List.mem_cons.mp hc with rfl | hc
            · simp only; omega
            · have := h2 c hc; omega

/-- `HasSameRunOrder` over (style source, text, source index) triples. -/
def hasSameRunOrder {R : Type} [DecidableEq R] : List R → List R → Bool
  | [], [] => true
  | a :: as, b :: bs => if a = b then hasSameRunOrder as bs else false
  | _, _ => false

theorem has_same_run_order_iff {R : Type} [DecidableEq R] (l v : List R) :
    hasSameRunOrder l v = true ↔ l = v := by
  induction l generalizing v with
  | nil => cases v <;> simp [hasSameRunOrder]
  | cons a as ih =>
    cases v with
    | nil => simp [hasSameRunOrder]
    | cons b bs => by_cases h : a = b <;> simp [hasSameRunOrder, h, ih]

/-- `HasMoreAreas`. -/
def hasMoreAreas (lineIndex maxLines fragIndex fragCount : Nat) : Bool :=
  fragIndex + 1 < fragCount || lineIndex + 1 < maxLines

theorem has_more_areas_iff (li ml fi fc : Nat) :
    hasMoreAreas li ml fi fc = false ↔ fc ≤ fi + 1 ∧ ml ≤ li + 1 := by
  simp [hasMoreAreas]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSharedTextLayoutEngine"
  let f := "src/Svg.SceneGraph/SvgSharedTextLayoutEngine.cs"
  [ ⟨``advance_fragment_or_line_forward, .impl, s, f, "L134-L144", [], "Line-area stepping always moves forward through fragments, then lines."⟩,
    ⟨``concat_run_text_flatten, .impl, s, f, "L260-L269", [], "Run text concatenation joins run texts in order, preserving total length."⟩,
    ⟨``bidi_spans_in_text, .impl, s, f, "L271-L303", [], "Nested bidi spans are non-empty, inside the paragraph text and at most one per run."⟩,
    ⟨``chunks_cover, .impl, s, f, "L305-L357", [], "Visual bidi run chunks cover each bidi run exactly with contiguous non-empty pieces."⟩,
    ⟨``has_same_run_order_iff, .impl, s, f, "L411-L431", [], "Run orders are the same exactly when the run lists are equal."⟩,
    ⟨``has_more_areas_iff, .impl, s, f, "L475-L482", [], "More line areas exist while fragments or lines remain."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSharedTextLayoutEngineDepth
