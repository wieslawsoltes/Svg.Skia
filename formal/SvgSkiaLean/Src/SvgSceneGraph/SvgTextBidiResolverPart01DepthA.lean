import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs — quantified laws (paragraphs, reordering)

  Paragraph separators, plain-text paragraphs and direction, and UAX #9 rule L2 reordering.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverPart01DepthA

/-- `HasParagraphSeparators` over "is class B" flags. -/
def hasParagraphSeparators : List Bool → Bool
  | [] => false
  | b :: bs => if b then true else hasParagraphSeparators bs

theorem has_paragraph_separators_iff (cs : List Bool) : hasParagraphSeparators cs = true ↔ true ∈ cs := by
  induction cs with
  | nil => simp [hasParagraphSeparators]
  | cons b bs ih => cases b <;> simp [hasParagraphSeparators, ih]

/-- A codepoint for plain-text runs: whether it is a paragraph separator and its UTF-16 length. -/
structure PCp where
  isB : Bool
  len : Nat

inductive Run (R : Type) | para (r : R) | separator (len : Nat)

/-- `CreatePlainTextVisualRuns`: paragraphs between separators are laid out by `para`;
    non-empty separators become their own runs. -/
def plainRuns {R : Type} (para : List PCp → List R) : List PCp → List PCp → List (Run R)
  | [], cur => if cur = [] then [] else (para cur).map .para
  | c :: cs, cur =>
    if c.isB then
      (if cur = [] then [] else (para cur).map .para) ++
        (if c.len > 0 then [Run.separator c.len] else []) ++ plainRuns para cs []
    else plainRuns para cs (cur ++ [c])

/-- Text without paragraph separators is one paragraph; every non-empty separator yields
    exactly one separator run. -/
theorem plain_runs_paragraphs {R : Type} (para : List PCp → List R) (cps cur : List PCp) :
    ((∀ c ∈ cps, c.isB = false) →
      plainRuns para cps cur = if cur ++ cps = [] then [] else (para (cur ++ cps)).map .para) ∧
    ((plainRuns para cps cur).filter (fun r => match r with | .separator _ => true | _ => false)).length =
      (cps.filter (fun c => c.isB && decide (0 < c.len))).length := by
  constructor
  · intro h
    induction cps generalizing cur with
    | nil => simp [plainRuns]
    | cons c cs ih =>
      have hc : c.isB = false := h c (by simp)
      simp only [plainRuns, hc, Bool.false_eq_true, ↓reduceIte]
      rw [ih (cur ++ [c]) (fun x hx => h x (by simp [hx]))]
      simp
  · induction cps generalizing cur with
    | nil => simp only [plainRuns]; split <;> simp [List.filter_map]
    | cons c cs ih =>
      simp only [plainRuns]
      split
      · rename_i hb
        rw [List.filter_append, List.filter_append, List.length_append, List.length_append, ih]
        have h1 : (if cur = [] then [] else (para cur).map Run.para).filter
            (fun r => match r with | .separator _ => true | _ => false) = [] := by
          split <;> simp [List.filter_map]
        rw [h1]
        by_cases hl : 0 < c.len <;> simp [hl, hb] <;> omega
      · rename_i hb
        rw [ih]
        simp [hb]

/-- `ResolvePlainTextDirection`: first strong direction, else the fallback. -/
def plainDirection {D : Type} (strong : Nat → Option D) (fallback : D) : List Nat → D
  | [] => fallback
  | c :: cs => match strong c with
    | some d => d
    | none => plainDirection strong fallback cs

theorem plain_direction_first_strong {D : Type} (strong : Nat → Option D) (fallback : D) (cls : List Nat) :
    plainDirection strong fallback cls = (cls.findSome? strong).getD fallback := by
  induction cls with
  | nil => rfl
  | cons c cs ih => simp only [plainDirection, List.findSome?_cons]; cases strong c <;> simp [ih]

/-- One L2 pass at `level`: reverse every maximal sequence of runs at that level or higher. -/
def reversePass {R : Type} (lvl : R → Nat) (level : Nat) : List R → List R → List R
  | [], seg => seg.reverse
  | r :: rs, seg =>
    if lvl r ≥ level then reversePass lvl level rs (seg ++ [r])
    else seg.reverse ++ r :: reversePass lvl level rs []

theorem reverse_pass_perm {R : Type} (lvl : R → Nat) (level : Nat) (rs seg : List R) :
    (reversePass lvl level rs seg).Perm (seg ++ rs) := by
  induction rs generalizing seg with
  | nil => simp [reversePass]
  | cons r rs ih =>
    simp only [reversePass]
    split
    · exact (ih (seg ++ [r])).trans (by simp)
    · refine List.Perm.append (List.reverse_perm seg) ?_
      exact List.Perm.cons r ((ih []).trans (by simp))

/-- `ReorderRunsVisually`: passes from the highest level down to the lowest odd level. -/
def reorder {R : Type} (lvl : R → Nat) (rs : List R) : List R :=
  let maxL := (rs.map lvl).foldl max 0
  let minOdd := (rs.map lvl).foldl min maxL ||| 1
  (List.range (maxL + 1 - minOdd)).foldl (fun acc k => reversePass lvl (maxL - k) acc []) rs

theorem fold_passes_perm {R : Type} (lvl : R → Nat) (m : Nat) (ks : List Nat) (acc : List R) :
    (ks.foldl (fun acc k => reversePass lvl (m - k) acc []) acc).Perm acc := by
  induction ks generalizing acc with
  | nil => exact List.Perm.refl _
  | cons k ks ih =>
    simp only [List.foldl_cons]
    exact (ih _).trans (by simpa using reverse_pass_perm lvl (m - k) acc [])

theorem foldl_max_zero (l : List Nat) (h : ∀ x ∈ l, x = 0) : l.foldl max 0 = 0 := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.foldl_cons, h x (by simp), Nat.max_self]
    exact ih (fun y hy => h y (by simp [hy]))

theorem foldl_min_zero (l : List Nat) : l.foldl min 0 = 0 := by
  induction l with
  | nil => rfl
  | cons x xs ih => simp only [List.foldl_cons, Nat.zero_min]; exact ih

/-- Reordering only permutes the runs, and a line whose runs are all at level 0 keeps its
    logical order. -/
theorem reorder_perm {R : Type} (lvl : R → Nat) (rs : List R) :
    (reorder lvl rs).Perm rs ∧ ((∀ r ∈ rs, lvl r = 0) → reorder lvl rs = rs) := by
  constructor
  · exact fold_passes_perm lvl _ _ rs
  · intro h
    have hz : ∀ x ∈ rs.map lvl, x = 0 := by
      intro x hx; obtain ⟨r, hr, rfl⟩ := List.mem_map.mp hx; exact h r hr
    unfold reorder
    simp only [foldl_max_zero _ hz, foldl_min_zero]
    rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver.Part01"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs"
  [ ⟨``has_paragraph_separators_iff, .impl, s, f, "L60-L71", [], "Text has paragraph separators exactly when some codepoint has bidi class B."⟩,
    ⟨``plain_runs_paragraphs, .impl, s, f, "L73-L108", [], "Separator-free text is one paragraph; each non-empty separator yields one run."⟩,
    ⟨``plain_direction_first_strong, .impl, s, f, "L140-L152", [], "Plain-text direction is the first strong direction, else the fallback."⟩,
    ⟨``reorder_perm, .impl, s, f, "L553-L588", [], "L2 reordering permutes runs and leaves all-level-0 lines unchanged."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverPart01DepthA
