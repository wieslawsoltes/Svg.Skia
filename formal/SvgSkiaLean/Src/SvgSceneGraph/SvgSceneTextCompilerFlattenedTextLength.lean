import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs / Part43.cs — flattened `textLength` layout

  SVG 1.1 §10.5 (`textLength`, `lengthAdjust="spacing"`): the extra space is distributed into the
  gaps between characters. Modelled: `IsEffectiveFlattenedTextLengthGap` (no gap before an
  absolutely positioned code point), `CountFlattenedTextLengthGaps`,
  `AddFlattenedTextLengthGapAdvance`, `GetFlattenedTextLengthRangeAdvance`,
  `CreateFlattenedBaseStepAdvances`, `CreateUnitGlyphScales`,
  `TryCreateSingleStyleFlattenedTextLengthRun`, `CountFlattenedStyleGroups`,
  `HasFlattenedTextLengthChunkBreaks`, `GetFlattenedTextLengthChunkRanges` and
  `IsTerminalContentNode`. Code points carry an "absolute x/y" flag and a style id; natural
  advances and resolved spacings are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFlattenedTextLength

/-- A step: its advance and whether it is an effective gap. -/
abbrev Step := Rat × Bool

/-- `CountFlattenedTextLengthGaps`. -/
def countGaps (ss : List Step) : Nat := (ss.filter (·.2)).length

/-- `AddFlattenedTextLengthGapAdvance`. -/
def addGap (ss : List Step) (e : Rat) : List Step := ss.map fun s => (if s.2 then s.1 + e else s.1, s.2)

def stepSum (ss : List Step) : Rat := (ss.map Prod.fst).sum

/-- Adding `e` to every effective gap adds exactly `gaps · e` to the range advance. -/
theorem add_gap_sum (ss : List Step) (e : Rat) : stepSum (addGap ss e) = stepSum ss + (countGaps ss : Rat) * e := by
  induction ss with
  | nil => simp [stepSum, addGap, countGaps] <;> grind
  | cons s ss ih =>
    obtain ⟨a, g⟩ := s
    cases g <;> simp [stepSum, addGap, countGaps] at ih ⊢ <;> grind

/-- Distributing `(target − current) / gaps` hits the `textLength` target exactly. -/
theorem text_length_hits_target (ss : List Step) (last target : Rat) (h : 0 < countGaps ss) :
    stepSum (addGap ss ((target - (stepSum ss + last)) / countGaps ss)) + last = target := by
  rw [add_gap_sum]
  have : (countGaps ss : Rat) ≠ 0 := by exact_mod_cast (Nat.pos_iff_ne_zero.mp h)
  grind

/-- `IsEffectiveFlattenedTextLengthGap`: the step before code point `i+1` is a gap unless that
    code point has an absolute `x`. -/
def effectiveGap (absX : List Bool) (i : Int) : Bool :=
  decide (0 ≤ i) && decide (i + 1 < absX.length) && !(absX.getD (i + 1).toNat false)

theorem effective_gap_absolute (absX : List Bool) (i : Nat) (h : absX.getD (i + 1) false = true) :
    effectiveGap absX i = false := by
  have e : ((i : Int) + 1).toNat = i + 1 := by omega
  simp only [effectiveGap, e, h, Bool.not_true, Bool.and_false]

theorem effective_gap_vectors : effectiveGap [false, false, true] 0 = true ∧ effectiveGap [false, false, true] 1 = false ∧
    effectiveGap [false, false] 1 = false ∧ effectiveGap [false] (-1) = false := by decide

/-- `GetFlattenedTextLengthRangeAdvance` (whole range): steps plus the last glyph's scaled
    natural advance, clamped at 0. -/
def rangeAdvance (steps : List Rat) (lastNatural lastScale : Rat) : Rat := max 0 (steps.sum + lastNatural * lastScale)

theorem range_advance_nonneg (s : List Rat) (n k : Rat) : 0 ≤ rangeAdvance s n k := by
  unfold rangeAdvance; grind

/-- `CreateFlattenedBaseStepAdvances` (per step): natural advance plus letter-spacing where
    supported and word-spacing on white space, clamped at 0; non-gaps are 0. -/
def baseStep (gap supportsLetter ws : Bool) (natural letter word : Rat) : Rat :=
  if !gap then 0 else max 0 (natural + (if supportsLetter then letter else 0) + (if ws then word else 0))

theorem base_step_nonneg (g l w : Bool) (n a b : Rat) : 0 ≤ baseStep g l w n a b := by
  unfold baseStep; split
  · exact Rat.le_refl
  · grind

/-- `CreateUnitGlyphScales`. -/
theorem unit_glyph_scales (n : Nat) : ∀ x ∈ List.replicate n (1 : Rat), x = 1 := by
  intro x hx; exact List.eq_of_mem_replicate hx

/-- `TryCreateSingleStyleFlattenedTextLengthRun`. -/
def singleStyle (styles : List Nat) (placements : Nat) : Option Nat :=
  match styles with
  | [] => none
  | s :: rest => if placements ≠ styles.length then none else if rest.all (· = s) then some s else none

theorem single_style_all (ss : List Nat) (p s : Nat) (h : singleStyle ss p = some s) : ∀ t ∈ ss, t = s := by
  match ss, h with
  | a :: rest, h =>
    simp only [singleStyle] at h
    split at h
    · simp at h
    · split at h
      · rename_i hall; simp only [Option.some.injEq] at h; subst h
        intro t ht; rcases List.mem_cons.mp ht with rfl | ht
        · rfl
        · simpa using List.all_eq_true.mp hall t ht
      · simp at h

/-- `CountFlattenedStyleGroups`: maximal runs of one style. -/
def groups : List Nat → Nat
  | [] => 0
  | [_] => 1
  | a :: b :: r => (if a = b then 0 else 1) + groups (b :: r)

theorem groups_le_length : ∀ ss : List Nat, groups ss ≤ ss.length
  | [] => by simp [groups]
  | [_] => by simp [groups]
  | a :: b :: r => by have := groups_le_length (b :: r); simp only [groups, List.length_cons] at *; split <;> omega

theorem groups_single_style (s : Nat) (n : Nat) : groups (List.replicate (n + 1) s) = 1 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ] at ih ⊢
    rw [List.replicate_succ]
    simp only [groups, ite_true, Nat.zero_add]
    rw [← List.replicate_succ]; rw [← List.replicate_succ] at ih; exact ih

/-- `HasFlattenedTextLengthChunkBreaks`: an absolute position after the first code point. -/
def hasChunkBreaks (abs : List Bool) : Bool := (abs.drop 1).any id

theorem chunk_breaks_first_ignored (r : List Bool) (h : ∀ b ∈ r, b = false) (b : Bool) : hasChunkBreaks (b :: r) = false := by
  simp only [hasChunkBreaks, List.drop_succ_cons, List.drop_zero, List.any_eq_false, id]
  intro x hx; simp [h x hx]

/-- `GetFlattenedTextLengthChunkRanges` (from index `i`, current chunk start `start`). -/
def chunkRanges (abs : List Bool) (n : Nat) : Nat → Nat → List (Nat × Nat)
  | 0, start => if start < n then [(start, n - start)] else []
  | fuel + 1, start =>
    match (List.range n).find? (fun i => start < i && abs.getD i false) with
    | some i => (start, i - start) :: chunkRanges abs n fuel i
    | none => if start < n then [(start, n - start)] else []

theorem chunk_ranges_vector : chunkRanges [false, false, true, false, true] 5 5 0 = [(0, 2), (2, 2), (4, 1)] := by decide

theorem chunk_ranges_single (n : Nat) (h : 0 < n) : chunkRanges (List.replicate n false) n n 0 = [(0, n)] := by
  cases n with
  | zero => omega
  | succ m =>
    have : (List.range (m + 1)).find? (fun i => 0 < i && (List.replicate (m + 1) false).getD i false) = none := by
      simp [List.find?_eq_none]
      intro x hx _; simp [hx]
    simp only [chunkRanges, this, h, ite_true, Nat.sub_zero]

/-- `IsTerminalContentNode`: no later text element and no later non-empty character data. -/
def isTerminal (later : List (Bool × Bool)) : Bool := later.all fun (isTextBase, hasContent) => !isTextBase && !hasContent

theorem terminal_last : isTerminal [] = true ∧ isTerminal [(true, false)] = false := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs"
  let g := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part43.cs"
  let tl := ["attribute.textLength", "attribute.lengthAdjust"]
  [ ⟨``unit_glyph_scales, .impl, s, f, "L178-L187", tl, "CreateUnitGlyphScales gives scale 1 for every glyph."⟩,
    ⟨``single_style_all, .impl, s, f, "L189-L211", tl, "A single-style flattened run has one style for every code point."⟩,
    ⟨``groups_le_length, .impl, s, f, "L213-L231", tl, "There are at most as many style groups as code points."⟩,
    ⟨``groups_single_style, .impl, s, f, "L213-L231", tl, "A single style forms one group."⟩,
    ⟨``base_step_nonneg, .impl, s, f, "L357-L389", tl ++ ["property.letter-spacing"], "Base step advances are non-negative; non-gaps are 0."⟩,
    ⟨``chunk_breaks_first_ignored, .impl, s, f, "L670-L681", tl ++ ["attribute.x"], "An absolute position on the first code point is no chunk break."⟩,
    ⟨``chunk_ranges_vector, .impl, s, f, "L683-L702", tl ++ ["attribute.x"], "Chunk ranges split at absolute positions."⟩,
    ⟨``chunk_ranges_single, .impl, s, f, "L683-L702", tl, "Without absolute positions there is one chunk."⟩,
    ⟨``range_advance_nonneg, .impl, s, g, "L21-L49", tl, "Range advances are non-negative."⟩,
    ⟨``add_gap_sum, .impl, s, g, "L69-L84", tl, "Adding to every gap adds gaps · extra to the advance."⟩,
    ⟨``text_length_hits_target, .impl, s, g, "L51-L67", tl, "Distributing over the counted gaps reaches textLength exactly."⟩,
    ⟨``effective_gap_absolute, .impl, s, g, "L86-L93", tl ++ ["attribute.x"], "There is no adjustable gap before an absolutely positioned code point."⟩,
    ⟨``effective_gap_vectors, .impl, s, g, "L86-L93", tl, "Gap vectors."⟩,
    ⟨``terminal_last, .impl, s, g, "L566-L582", ["text.WhiteSpace"], "The last content node is terminal; a later text element is not."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFlattenedTextLength
