import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs — quantified laws (weak and neutral types)

  UAX #9 rules W1–W7, N0 bracket pairs and N1/N2 neutral runs. Context lookups that scan the
  surrounding text (previous strong type, neighbours across removed characters, …) are left
  arbitrary, so every law holds whatever those scans return.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverPart01DepthB

inductive Cls | L | R | AL | EN | ES | ET | AN | CS | NSM | BN | B | S | WS | ON
  deriving DecidableEq

/-- A codepoint for W1: class, isolate depth and whether its embedding level is odd. -/
structure Cp where
  cls : Cls
  depth : Nat
  oddLevel : Bool

/-- W1 (`NSM` takes the previous class at the same isolate depth, else the embedding
    direction); the per-depth previous class ignores `BN`. -/
def w1Val (prev : Nat → Option Cls) (c : Cp) : Cls :=
  if c.cls = .NSM then (prev c.depth).getD (if c.oddLevel then .R else .L) else c.cls

def w1Prev (prev : Nat → Option Cls) (c : Cp) : Nat → Option Cls :=
  if w1Val prev c ≠ .BN then fun d => if d = c.depth then some (w1Val prev c) else prev d else prev

def w1 : List Cp → (Nat → Option Cls) → List Cls
  | [], _ => []
  | c :: cs, prev => w1Val prev c :: w1 cs (w1Prev prev c)

/-- The remaining passes, each a map over positions with arbitrary context answers. -/
def w2 (alBefore : Nat → Bool) (cs : List Cls) : List Cls :=
  cs.mapIdx (fun i c => if c = .EN ∧ alBefore i then .AN else c)

def w3 (cs : List Cls) : List Cls := cs.map (fun c => if c = .AL then .R else c)

def w4 (prev next : Nat → Option Cls) (cs : List Cls) : List Cls :=
  cs.mapIdx (fun i c =>
    if c = .ES ∧ prev i = some .EN ∧ next i = some .EN then .EN
    else if c = .CS ∧ prev i = next i ∧ (prev i = some .EN ∨ prev i = some .AN) then (prev i).getD c
    else c)

def w5 (nearEN : Nat → Bool) (cs : List Cls) : List Cls :=
  cs.mapIdx (fun i c => if c = .ET ∧ nearEN i then .EN else c)

def w6 (cs : List Cls) : List Cls := cs.map (fun c => if c = .ES ∨ c = .ET ∨ c = .CS then .ON else c)

def w7 (lBefore : Nat → Bool) (cs : List Cls) : List Cls :=
  cs.mapIdx (fun i c => if c = .EN ∧ lBefore i then .L else c)

/-- `ResolveWeakClasses`. -/
def resolveWeak (alBefore lBefore nearEN : Nat → Bool) (prev next : Nat → Option Cls) (cps : List Cp) : List Cls :=
  w7 lBefore (w6 (w5 nearEN (w4 prev next (w3 (w2 alBefore (w1 cps (fun _ => none)))))))

def Bad (c : Cls) : Prop := c = .AL ∨ c = .NSM ∨ c = .ES ∨ c = .ET ∨ c = .CS

theorem w1_val_ne (prev : Nat → Option Cls) (hp : ∀ d c, prev d = some c → c ≠ .NSM) (x : Cp) :
    w1Val prev x ≠ .NSM := by
  unfold w1Val
  split
  · cases h : prev x.depth with
    | none => cases x.oddLevel <;> simp
    | some v => simpa using hp _ _ h
  · assumption

theorem w1_no_nsm (cps : List Cp) (prev : Nat → Option Cls) (hp : ∀ d c, prev d = some c → c ≠ .NSM) :
    ∀ c ∈ w1 cps prev, c ≠ .NSM := by
  induction cps generalizing prev with
  | nil => simp [w1]
  | cons x xs ih =>
    intro c hc
    simp only [w1, List.mem_cons] at hc
    rcases hc with rfl | hc
    · exact w1_val_ne prev hp x
    · refine ih _ ?_ c hc
      intro d v hv
      unfold w1Prev at hv
      by_cases hb : w1Val prev x ≠ .BN
      · rw [ite_eq_left hb] at hv
        by_cases hd : d = x.depth
        · simp only [hd, ↓reduceIte, Option.some.injEq] at hv; subst hv; exact w1_val_ne prev hp x
        · simp only [hd, ↓reduceIte] at hv; exact hp _ _ hv
      · rw [ite_eq_right hb] at hv; exact hp _ _ hv

/-- After the weak-type rules no codepoint is left with class `AL`, `NSM`, `ES`, `ET` or `CS`
    (W1 removes `NSM`, W3 `AL`, W6 the separators and terminators), whatever the context. -/
theorem resolve_weak_eliminates (alBefore lBefore nearEN : Nat → Bool) (prev next : Nat → Option Cls)
    (cps : List Cp) : ∀ c ∈ resolveWeak alBefore lBefore nearEN prev next cps, ¬ Bad c := by
  have h1 := w1_no_nsm cps (fun _ => none) (by simp)
  have h2 : ∀ c ∈ w2 alBefore (w1 cps (fun _ => none)), c ≠ .NSM := by
    intro c hc
    simp only [w2, List.mem_mapIdx] at hc
    obtain ⟨i, hi, rfl⟩ := hc
    split
    · simp
    · exact h1 _ (List.getElem_mem _)
  have h3 : ∀ c ∈ w3 (w2 alBefore (w1 cps (fun _ => none))), c ≠ .NSM ∧ c ≠ .AL := by
    intro c hc
    simp only [w3, List.mem_map] at hc
    obtain ⟨d, hd, rfl⟩ := hc
    split
    · simp
    · rename_i h; exact ⟨h2 d hd, h⟩
  have h4 : ∀ c ∈ w4 prev next (w3 (w2 alBefore (w1 cps (fun _ => none)))), c ≠ .NSM ∧ c ≠ .AL := by
    intro c hc
    simp only [w4, List.mem_mapIdx] at hc
    obtain ⟨i, hi, rfl⟩ := hc
    have := h3 _ (List.getElem_mem hi)
    split
    · simp
    · split
      · rename_i _ h
        rcases h.2.2 with h' | h' <;> simp [h']
      · exact this
  have h5 : ∀ c ∈ w5 nearEN (w4 prev next (w3 (w2 alBefore (w1 cps (fun _ => none))))), c ≠ .NSM ∧ c ≠ .AL := by
    intro c hc
    simp only [w5, List.mem_mapIdx] at hc
    obtain ⟨i, hi, rfl⟩ := hc
    split
    · simp
    · exact h4 _ (List.getElem_mem hi)
  intro c hc
  simp only [resolveWeak, w7, List.mem_mapIdx] at hc
  obtain ⟨i, hi, rfl⟩ := hc
  simp only [w6, List.length_map] at hi
  simp only [w6, List.getElem_map]
  have := h5 _ (List.getElem_mem hi)
  unfold Bad
  split
  · simp
  · split <;> simp_all

/-- One N1/N2 neutral run with the strong-or-number types found before and after it. -/
def resolveNeutralRun (prev next : Option Cls) (embedding : Cls) (run : List Cls) : List Cls :=
  let r := match prev, next with
    | some p, some n => if p = n then p else embedding
    | _, _ => embedding
  run.map (fun c => if c = .BN then .BN else r)

/-- A neutral run resolves uniformly: every non-`BN` member gets the same type, which is the
    surrounding type when both sides agree and the embedding direction otherwise. -/
theorem resolve_neutral_run_uniform (prev next : Option Cls) (emb : Cls) (run : List Cls) :
    (∀ c ∈ resolveNeutralRun prev next emb run, ∀ d ∈ resolveNeutralRun prev next emb run,
      c ≠ .BN → d ≠ .BN → c = d) ∧
    (∀ p, prev = some p → next = some p → ∀ c ∈ resolveNeutralRun prev next emb run, c = .BN ∨ c = p) ∧
    (prev ≠ next → ∀ c ∈ resolveNeutralRun prev next emb run, c = .BN ∨ c = emb) := by
  refine ⟨?_, ?_, ?_⟩
  · intro c hc d hd hcb hdb
    simp only [resolveNeutralRun, List.mem_map] at hc hd
    obtain ⟨x, _, rfl⟩ := hc
    obtain ⟨y, _, rfl⟩ := hd
    split at hcb <;> split at hdb <;> simp_all
  · rintro p rfl rfl c hc
    simp only [resolveNeutralRun, List.mem_map, ↓reduceIte] at hc
    obtain ⟨x, _, rfl⟩ := hc
    split <;> simp
  · intro hne c hc
    simp only [resolveNeutralRun, List.mem_map] at hc
    obtain ⟨x, _, rfl⟩ := hc
    split
    · simp
    · right
      split
      · rename_i p n
        split
        · rename_i hpn; subst hpn; exact absurd rfl hne
        · rfl
      · rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver.Part01"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs"
  [ ⟨``resolve_weak_eliminates, .impl, s, f, "L250-L340", [], "Weak-type resolution leaves no AL, NSM, ES, ET or CS classes (UAX #9 W1–W7)."⟩,
    ⟨``resolve_neutral_run_uniform, .impl, s, f, "L342-L375", [], "Neutral runs resolve uniformly to agreeing context or the embedding direction."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverPart01DepthB
