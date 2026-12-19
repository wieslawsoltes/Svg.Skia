import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBaselineResolver.cs — quantified laws

  Script-based default baselines and codepoint reading.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolverDepth

inductive Baseline | alphabetic | ideographic | mathematical | hanging
  deriving DecidableEq

/-- `ResolveScriptBaseline(int)`: CJK, then mathematical, then hanging scripts. -/
def scalarBaseline (cjk math hanging : Nat → Bool) (c : Nat) : Baseline :=
  if cjk c then .ideographic else if math c then .mathematical else if hanging c then .hanging else .alphabetic

theorem scalar_baseline_priority (cjk math hanging : Nat → Bool) (c : Nat) :
    (scalarBaseline cjk math hanging c = .ideographic ↔ cjk c = true) ∧
    (scalarBaseline cjk math hanging c = .mathematical ↔ cjk c = false ∧ math c = true) ∧
    (scalarBaseline cjk math hanging c = .hanging ↔ cjk c = false ∧ math c = false ∧ hanging c = true) := by
  unfold scalarBaseline
  cases cjk c <;> cases math c <;> cases hanging c <;> simp

/-- `ResolveScriptBaseline(string)` over the codepoints read from the text. -/
def textBaseline (f : Nat → Baseline) : List Nat → Baseline
  | [] => .alphabetic
  | c :: cs => if f c ≠ .alphabetic then f c else textBaseline f cs

/-- The text's baseline is that of its first codepoint with a non-alphabetic script baseline,
    and alphabetic when there is none (including empty text). -/
theorem text_baseline_first (f : Nat → Baseline) (cps : List Nat) :
    textBaseline f cps = ((cps.map f).find? (· ≠ .alphabetic)).getD .alphabetic ∧
    ((∀ c ∈ cps, f c = .alphabetic) → textBaseline f cps = .alphabetic) := by
  constructor
  · induction cps with
    | nil => rfl
    | cons c cs ih => by_cases h : f c = .alphabetic <;> simp [textBaseline, h, ih]
  · intro h
    induction cps with
    | nil => rfl
    | cons c cs ih =>
      simp only [textBaseline, h c (by simp), ne_eq, not_true_eq_false, ↓reduceIte]
      exact ih (fun x hx => h x (by simp [hx]))

/-- `TryReadNextCodepoint` over UTF-16 units: skip whitespace, combine a surrogate pair. -/
def readNext (ws hi lo : Nat → Bool) (combine : Nat → Nat → Nat) : List Nat → Option (Nat × List Nat)
  | [] => none
  | c :: cs =>
    if ws c then readNext ws hi lo combine cs
    else match cs with
      | d :: rest => if hi c && lo d then some (combine c d, rest) else some (c, d :: rest)
      | [] => some (c, [])

/-- Reading fails only on all-whitespace text, always consumes input, and returns a lone unit
    unchanged unless it starts a surrogate pair. -/
theorem read_next_progress (ws hi lo : Nat → Bool) (combine : Nat → Nat → Nat) (text : List Nat) :
    (readNext ws hi lo combine text = none ↔ ∀ c ∈ text, ws c = true) ∧
    (∀ s rest, readNext ws hi lo combine text = some (s, rest) → rest.length < text.length) := by
  induction text with
  | nil => simp [readNext]
  | cons c cs ih =>
    obtain ⟨ih1, ih2⟩ := ih
    by_cases hw : ws c = true
    · constructor
      · simp only [readNext, hw, ↓reduceIte, List.mem_cons, forall_eq_or_imp, true_and]
        exact ih1
      · intro s rest h
        simp only [readNext, hw, ↓reduceIte] at h
        have := ih2 s rest h
        simp only [List.length_cons]; omega
    · constructor
      · constructor
        · intro h
          simp only [readNext, hw, Bool.false_eq_true, ↓reduceIte] at h
          cases cs with
          | nil => simp at h
          | cons d rest =>
            by_cases hh : hi c = true ∧ lo d = true
            · simp [hh] at h
            · simp [hh] at h
        · intro h; exact absurd (h c (by simp)) hw
      · intro s rest h
        simp only [readNext, hw, Bool.false_eq_true, ↓reduceIte] at h
        cases cs with
        | nil =>
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          obtain ⟨_, rfl⟩ := h; simp
        | cons d rest' =>
          by_cases hh : (hi c && lo d) = true
          · simp only [hh, ↓reduceIte, Option.some.injEq, Prod.mk.injEq] at h
            obtain ⟨_, rfl⟩ := h; simp only [List.length_cons]; omega
          · simp only [hh, Bool.false_eq_true, ↓reduceIte, Option.some.injEq, Prod.mk.injEq] at h
            obtain ⟨_, rfl⟩ := h; simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBaselineResolver"
  let f := "src/Svg.SceneGraph/SvgTextBaselineResolver.cs"
  [ ⟨``text_baseline_first, .impl, s, f, "L9-L27", [], "A text's script baseline is its first non-alphabetic codepoint baseline, else alphabetic."⟩,
    ⟨``scalar_baseline_priority, .impl, s, f, "L29-L47", [], "CJK scripts win over mathematical, which win over hanging scripts."⟩,
    ⟨``read_next_progress, .impl, s, f, "L63-L88", [], "Codepoint reading skips whitespace, always advances and fails only on blank text."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolverDepth
