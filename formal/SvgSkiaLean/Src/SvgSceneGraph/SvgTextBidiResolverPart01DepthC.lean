import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs — quantified laws (bracket pairs, N0)

  Bracket pair identification (BD16) and the N0 resolution of one bracket pair.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverPart01DepthC

/-- A codepoint seen by bracket pairing: an opening bracket (with the closing scalar it pairs
    with), a closing bracket (its own scalar), or anything else; each with its isolate depth. -/
inductive Tok | opening (pair depth : Nat) | closing (scalar depth : Nat) | other

/-- The scan of `ResolvePairedBracketClasses`: the stack holds `(index, pair, depth)` with the
    most recent opening first; a closing bracket pairs with the nearest matching opening. -/
def pairScan : List Tok → Nat → List (Nat × Nat × Nat) → List (Nat × Nat) → List (Nat × Nat)
  | [], _, _, pairs => pairs
  | t :: ts, i, stack, pairs =>
    match t with
    | .opening p d => pairScan ts (i + 1) ((i, p, d) :: stack) pairs
    | .closing s d =>
      match stack.find? (fun e => e.2.1 == s && e.2.2 == d) with
      | some e => pairScan ts (i + 1) (stack.erase e) (pairs ++ [(e.1, i)])
      | none => pairScan ts (i + 1) stack pairs
    | .other => pairScan ts (i + 1) stack pairs

theorem pair_scan_sound (toks : List Tok) (rest : List Tok) (i : Nat) (stack : List (Nat × Nat × Nat))
    (pairs : List (Nat × Nat)) (hrest : rest = toks.drop i)
    (hs : ∀ e ∈ stack, e.1 < i ∧ toks[e.1]? = some (.opening e.2.1 e.2.2))
    (hp : ∀ q ∈ pairs, q.1 < q.2 ∧ ∃ s d, toks[q.1]? = some (.opening s d) ∧ toks[q.2]? = some (.closing s d)) :
    ∀ q ∈ pairScan rest i stack pairs, q.1 < q.2 ∧
      ∃ s d, toks[q.1]? = some (.opening s d) ∧ toks[q.2]? = some (.closing s d) := by
  induction rest generalizing i stack pairs with
  | nil => simpa [pairScan] using hp
  | cons t ts ih =>
    have ht : toks[i]? = some t := by
      have : (toks.drop i)[0]? = some t := by rw [← hrest]; rfl
      simpa using this
    have hts : ts = toks.drop (i + 1) := by
      have : (toks.drop i).drop 1 = ts := by rw [← hrest]; rfl
      rw [← this, List.drop_drop, Nat.add_comm]
    have hs' : ∀ e ∈ stack, e.1 < i + 1 ∧ toks[e.1]? = some (.opening e.2.1 e.2.2) :=
      fun e he => ⟨by have := (hs e he).1; omega, (hs e he).2⟩
    cases t with
    | opening p d =>
      refine ih (i + 1) _ pairs hts ?_ hp
      intro e he
      rcases List.mem_cons.mp he with rfl | he
      · exact ⟨by simp, by simpa using ht⟩
      · exact hs' e he
    | closing s d =>
      simp only [pairScan]
      split
      · rename_i e he
        have hm := List.mem_of_find?_eq_some he
        have hc := List.find?_some he
        simp only [Bool.and_eq_true, beq_iff_eq] at hc
        refine ih (i + 1) _ _ hts (fun x hx => hs' x (List.mem_of_mem_erase hx)) ?_
        intro q hq
        rcases List.mem_append.mp hq with hq | hq
        · exact hp q hq
        · simp only [List.mem_singleton] at hq
          subst hq
          obtain ⟨hlt, hop⟩ := hs e hm
          refine ⟨hlt, e.2.1, e.2.2, hop, ?_⟩
          rw [ht, hc.1, hc.2]
      · exact ih (i + 1) _ _ hts hs' hp
    | other => exact ih (i + 1) _ _ hts hs' hp

/-- Every identified pair is an opening bracket before its matching closing bracket at the
    same isolate depth. -/
theorem bracket_pairs_match (toks : List Tok) :
    ∀ q ∈ pairScan toks 0 [] [], q.1 < q.2 ∧
      ∃ s d, toks[q.1]? = some (.opening s d) ∧ toks[q.2]? = some (.closing s d) :=
  pair_scan_sound toks toks 0 [] [] (by simp) (by simp) (by simp)

inductive Dir | l | r
  deriving DecidableEq

/-- The scan inside one pair: stop at an embedding-direction strong type, otherwise remember
    whether an opposite one was seen. -/
def scanInside (emb : Dir) : List (Option Dir) → Bool × Bool
  | [] => (false, false)
  | none :: rest => scanInside emb rest
  | some d :: rest =>
    if d = emb then (true, false)
    else let r := scanInside emb rest; (r.1, true || r.2)

/-- `ResolvePairedBracketClass` (N0): the new class of both brackets, if any. -/
def Dir.opp : Dir → Dir | .l => .r | .r => .l

def resolvePair (emb : Dir) (inside : List (Option Dir)) (previousStrong : Option Dir) : Option Dir :=
  if (scanInside emb inside).1 then some emb
  else if (scanInside emb inside).2 then (if previousStrong = some emb.opp then some emb.opp else some emb)
  else none

theorem scan_inside_spec (emb : Dir) (inside : List (Option Dir)) :
    ((scanInside emb inside).1 = true ↔ some emb ∈ inside) ∧
    ((scanInside emb inside).1 = false → ((scanInside emb inside).2 = true ↔ ∃ d, d ≠ emb ∧ some d ∈ inside)) := by
  induction inside with
  | nil => simp [scanInside]
  | cons x xs ih =>
    cases x with
    | none => simpa [scanInside] using ih
    | some d =>
      by_cases h : d = emb
      · subst h; simp [scanInside]
      · simp only [scanInside, h, ↓reduceIte, List.mem_cons, Option.some.injEq, Bool.true_or, true_iff]
        refine ⟨by rw [ih.1]; simp [Ne.symm h], fun _ => ⟨d, h, Or.inl rfl⟩⟩

/-- Brackets keep their class when the pair encloses no strong type; an enclosed strong type
    of the embedding direction wins; the opposite direction is used only when no
    embedding-direction type is enclosed and the preceding context has it too. -/
theorem resolve_pair_n0 (emb : Dir) (inside : List (Option Dir)) (prev : Option Dir) :
    (resolvePair emb inside prev = none ↔ ∀ d, some d ∉ inside) ∧
    (some emb ∈ inside → resolvePair emb inside prev = some emb) ∧
    (∀ d, resolvePair emb inside prev = some d → d ≠ emb → prev = some d ∧ some emb ∉ inside) := by
  obtain ⟨hs1, hs2⟩ := scan_inside_spec emb inside
  unfold resolvePair
  rcases hsc : scanInside emb inside with ⟨a, b⟩
  simp only [hsc] at hs1 hs2 ⊢
  cases a
  · simp only [Bool.false_eq_true, false_iff, forall_const] at hs1 hs2
    cases b
    · simp only [Bool.false_eq_true, false_iff, not_exists, not_and] at hs2
      simp only [Bool.false_eq_true, ↓reduceIte]
      refine ⟨⟨fun _ d hd => ?_, fun _ => by simp⟩, fun h => absurd h hs1, fun d h => by simp at h⟩
      by_cases he : d = emb
      · subst he; exact hs1 hd
      · exact hs2 d he hd
    · simp only [true_iff] at hs2
      simp only [Bool.false_eq_true, ↓reduceIte]
      obtain ⟨d0, hd0, hin⟩ := hs2
      refine ⟨⟨fun h => by revert h; split <;> simp, fun h => absurd hin (h d0)⟩, fun h => absurd h hs1, ?_⟩
      intro d h hne
      split at h
      · rename_i hp
        cases h
        exact ⟨hp, hs1⟩
      · cases h; exact absurd rfl hne
  · simp only [true_iff] at hs1
    simp only [↓reduceIte]
    exact ⟨⟨fun h => by simp at h, fun h => absurd hs1 (h emb)⟩, fun _ => by simp,
      fun d h hne => by simp only [Option.some.injEq] at h; exact absurd h.symm hne⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver.Part01"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs"
  [ ⟨``bracket_pairs_match, .impl, s, f, "L377-L413", [], "Bracket pairs join an earlier opening bracket with its matching closing bracket at one depth."⟩,
    ⟨``resolve_pair_n0, .impl, s, f, "L415-L462", [], "N0 keeps brackets without enclosed strong types and prefers the embedding direction."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverPart01DepthC
