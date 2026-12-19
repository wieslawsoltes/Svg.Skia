import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part02.cs — compile entry, absolute positions, planner samples

  `TryCompile` (strategy order: scaled `textLength`, spacing `textLength`, sequential runs, direct
  `textPath`, then a recorded picture; a node without a model or with an empty cull rect is not
  renderable), `TryCompileSimpleScaledTextLengthText` / `TryCompileSimpleTextLengthSpacingText`
  (own `textLength` with the matching `lengthAdjust`), `TryCompileSequentialText`,
  `AbsolutePositionState` (constructor, `HasAnyPositions`, `Consume`, `BuildEffectiveValues`,
  `GetRemainingValues`), `TextRunAdvanceCacheKey.Equals`, and the planner sample copy/cache
  (`CreateTextPathPlannerSamples`, `GetTextPathPlannerSamples`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCompileEntry

/-- `TextRunAdvanceCacheKey.Equals`: same style source (reference) and ordinal-equal text. -/
def keyEq (a b : Nat × String) : Bool := a.1 == b.1 && a.2 == b.2

theorem key_eq_iff (a b : Nat × String) : keyEq a b = true ↔ a = b := by
  obtain ⟨x, s⟩ := a; obtain ⟨y, t⟩ := b; simp [keyEq]

/-- `Equals(object)`. -/
def keyEqObj (a : Nat × String) (o : Option (Nat × String)) : Bool := match o with | some b => keyEq a b | none => false

theorem key_eq_obj_none (a : Nat × String) : keyEqObj a none = false ∧ keyEqObj a (some a) = true := by
  simp [keyEqObj, (key_eq_iff a a).mpr rfl]

/-- `CreateTextPathPlannerSamples`: an element-wise copy. -/
def plannerSamples {S : Type} (ss : List S) : List S := ss.map id

theorem planner_samples_same {S : Type} (ss : List S) : plannerSamples ss = ss := List.map_id ss

/-- `GetTextPathPlannerSamples`: a cached copy is reused only while count, first and last
    distance still match. -/
def cacheValid (cachedCount count : Nat) (cachedFirst first cachedLast last : Rat) : Bool :=
  cachedCount == count && cachedFirst == first && cachedLast == last

theorem cache_invalid_on_growth (n : Nat) (f l : Rat) : cacheValid n (n + 1) f f l l = false := by
  simp [cacheValid]

/-- `AbsolutePositionState`: values and a consumption index. -/
structure Pos where
  xs : List Rat
  ix : Nat
  deriving Repr

def mkPos (xs : Option (List Rat)) : Pos := ⟨xs.getD [], 0⟩

theorem mk_pos_null : (mkPos none).xs = [] ∧ (mkPos none).ix = 0 := ⟨rfl, rfl⟩

/-- `HasAnyPositions`. -/
def hasAny (xs ys : List Rat) : Bool := !xs.isEmpty || !ys.isEmpty

theorem has_any_empty : hasAny [] [] = false := rfl

/-- `Consume`: the index advances, capped at the value count. -/
def consume (p : Pos) (n : Int) : Pos := if n ≤ 0 then p else ⟨p.xs, min p.xs.length (p.ix + n.toNat)⟩

theorem consume_capped (p : Pos) (n : Int) (h : p.ix ≤ p.xs.length) : (consume p n).ix ≤ p.xs.length := by
  unfold consume; split
  · exact h
  · exact Nat.min_le_left _ _

/-- `BuildEffectiveValues`: up to `count` values from the index. -/
def effective (xs : List Rat) (ix count : Nat) : List Rat := if xs.length ≤ ix then [] else (xs.drop ix).take count

theorem effective_length (xs : List Rat) (ix c : Nat) : (effective xs ix c).length ≤ c := by
  unfold effective; split
  · simp
  · simp only [List.length_take]; exact Nat.min_le_left _ _

/-- `GetRemainingValues`: none when exhausted. -/
def remaining (xs : List Rat) (ix : Nat) : Option (List Rat) := if xs.length ≤ ix then none else some (xs.drop ix)

theorem remaining_nonempty (xs : List Rat) (ix : Nat) (r : List Rat) (h : remaining xs ix = some r) : r ≠ [] := by
  unfold remaining at h; split at h
  · simp at h
  · simp at h; subst h; simp; omega

/-- `TryCompile` strategy selection. -/
inductive Strat | scaledLength | spacingLength | sequential | textPath | recorded
  deriving DecidableEq, Repr

def strategy (scaled spacing sequential textPath : Bool) : Strat :=
  if scaled then .scaledLength else if spacing then .spacingLength else if sequential then .sequential
  else if textPath then .textPath else .recorded

theorem strategy_order : strategy true true true true = .scaledLength ∧ strategy false false false false = .recorded := ⟨rfl, rfl⟩

/-- Renderability after compilation. -/
def renderable (features : Bool) (strat : Strat) (hasModel cullNonEmpty : Bool) : Bool :=
  features && (if strat = .recorded then cullNonEmpty && hasModel else hasModel)

theorem renderable_needs_model (f : Bool) (s : Strat) (c : Bool) : renderable f s false c = false := by
  cases s <;> simp [renderable]

/-- `TryCompileSimpleScaledTextLengthText` / `TryCompileSimpleTextLengthSpacingText` guards. -/
inductive Adj | spacing | spacingAndGlyphs
  deriving DecidableEq, Repr

def lengthCompile (ownLength inlineSize barriers : Bool) (adj want : Adj) (runs : Nat) : Bool :=
  ownLength && !inlineSize && !barriers && adj == want && runs > 0

theorem scaled_length_needs_adjust (o i b : Bool) (n : Nat) : lengthCompile o i b .spacing .spacingAndGlyphs n = false := by
  simp [lengthCompile]

theorem spacing_length_needs_runs (o i b : Bool) (a : Adj) : lengthCompile o i b a .spacing 0 = false := by
  simp [lengthCompile]

/-- `TryCompileSequentialText`: no inline-size layout, no barriers, some runs; the fast path
    otherwise falls back to the aligned compilation. -/
def sequentialPath (inlineSize barriers : Bool) (runs : Nat) (fast : Bool) : Option Bool :=
  if inlineSize || barriers || runs = 0 then none else some fast

theorem sequential_path_inline (b : Bool) (n : Nat) (f : Bool) : sequentialPath true b n f = none := by
  simp [sequentialPath]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part02.cs"
  [ ⟨``key_eq_iff, .impl, s, f, "L69-L73", [], "Run advance cache keys compare style source and text."⟩,
    ⟨``key_eq_obj_none, .impl, s, f, "L75-L78", [], "Equals(object) only matches run advance keys."⟩,
    ⟨``planner_samples_same, .impl, s, f, "L89-L102", ["element.textPath"], "Planner samples copy the path samples."⟩,
    ⟨``cache_invalid_on_growth, .impl, s, f, "L104-L134", ["element.textPath"], "Cached planner samples are invalidated when the samples change."⟩,
    ⟨``mk_pos_null, .impl, s, f, "L220-L224", ["attribute.x"], "A missing position list is empty."⟩,
    ⟨``has_any_empty, .impl, s, f, "L226-L226", ["attribute.x"], "Without x or y values there are no positions."⟩,
    ⟨``consume_capped, .impl, s, f, "L244-L253", ["attribute.x"], "Consuming positions never passes the end."⟩,
    ⟨``effective_length, .impl, s, f, "L255-L267", ["attribute.x"], "At most one position per code point is used."⟩,
    ⟨``remaining_nonempty, .impl, s, f, "L269-L279", ["attribute.x"], "Remaining positions are none when exhausted."⟩,
    ⟨``renderable_needs_model, .impl, s, f, "L292-L441", [], "A compiled text node without a model is not renderable."⟩,
    ⟨``scaled_length_needs_adjust, .impl, s, f, "L443-L481", ["attribute.lengthAdjust"], "The scaled textLength compile needs spacingAndGlyphs."⟩,
    ⟨``spacing_length_needs_runs, .impl, s, f, "L483-L516", ["attribute.textLength"], "The spacing textLength compile needs runs."⟩,
    ⟨``sequential_path_inline, .impl, s, f, "L523-L599", [], "inline-size text is not compiled sequentially."⟩,
    ⟨``strategy_order, .impl, s, f, "L292-L441", [], "TryCompile tries textLength, sequential and textPath before recording."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCompileEntry
