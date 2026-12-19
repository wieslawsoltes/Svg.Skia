import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs / Part38.cs — shaped code point advances

  Part37: `TryMeasureNaturalCodepointAdvancesFromSimpleShapedRun`,
  `TryMeasureNaturalCodepointAdvancesFromClusteredShapedRun`,
  `CreateNaturalCodepointAdvanceCacheKey`, `TryCreateSingleRunShapingPaint`,
  `TryCreateSingleSpanShapingPaint`, `TryShapeCodepointRun`, `TryExtractClusteredShapedRunAdvances`.
  Part38: `TryFindShapedClusterAdvance`, `TryCreatePrefixEquivalentSimpleRunAdvances` (the
  prefix-equivalent advances add up to the shaped run advance minus the last delta),
  `HasMatchingSampledPrefixMeasurements`, `TryMeasureSimpleRunCodepointAdvance` and the eight-slot
  `SimpleRunCodepointAdvanceCache` (`TryGetValue`, `Set`, `TrySetInline`: a stored value is read
  back).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapedAdvances

/-- `TryMeasureNaturalCodepointAdvancesFromSimpleShapedRun` guard. -/
def simpleEligible (count : Nat) (rtl mixed smallCaps browserTypeface simple : Bool) : Bool :=
  count > 1 && !rtl && !mixed && !smallCaps && !browserTypeface && simple

theorem simple_single_codepoint (r m s b x : Bool) : simpleEligible 1 r m s b x = false := rfl

theorem simple_rtl (n : Nat) (m s b x : Bool) : simpleEligible n true m s b x = false := by
  simp [simpleEligible]

/-- `TryMeasureNaturalCodepointAdvancesFromClusteredShapedRun` guard. -/
def clusteredEligible (empty : Bool) (count : Nat) (rtl smallCaps browserTypeface mayNeed : Bool) : Bool :=
  !empty && count > 1 && !rtl && !smallCaps && !browserTypeface && mayNeed

theorem clustered_not_needed (e : Bool) (n : Nat) (r s b : Bool) : clusteredEligible e n r s b false = false := by
  simp [clusteredEligible]

/-- `CreateNaturalCodepointAdvanceCacheKey`: the key keeps the text, size and direction. -/
def cacheKey (loader : Nat) (text : String) (size : Rat) (rtl smallCaps browser : Bool) :
    Nat × String × Rat × Bool × Bool × Bool := (loader, text, size, rtl, smallCaps, browser)

theorem cache_key_direction (l : Nat) (t : String) (s : Rat) (c b : Bool) : cacheKey l t s true c b ≠ cacheKey l t s false c b := by
  simp [cacheKey]

/-- `TryCreateSingleRunShapingPaint`: a run typeface wins; otherwise one span must cover the text. -/
def singleRunTypeface {T : Type} (runTypeface : Option T) (spans : List (Nat × Option T)) (textLength : Nat) : Option T :=
  match runTypeface with
  | some t => some t
  | none =>
    match spans with
    | [(len, tf)] => if len = textLength then tf else none
    | _ => none

theorem single_run_resolver_first {T : Type} (t : T) (sp : List (Nat × Option T)) (n : Nat) :
    singleRunTypeface (some t) sp n = some t := rfl

theorem single_run_two_spans {T : Type} (a b : Nat × Option T) (n : Nat) : singleRunTypeface none [a, b] n = none := rfl

/-- `TryCreateSingleSpanShapingPaint`: one span covering the whole text. -/
def singleSpanTypeface {T : Type} (spans : List (Nat × Option T)) (textLength : Nat) : Option T :=
  singleRunTypeface none spans textLength

theorem single_span_partial {T : Type} (t : T) (n m : Nat) (h : n ≠ m) : singleSpanTypeface [(n, some t)] m = none := by
  simp [singleSpanTypeface, singleRunTypeface, h]

/-- `TryShapeCodepointRun`: the directed resolver (left-to-right) is preferred. -/
inductive Shaper where
  | directed
  | plain
  deriving DecidableEq

def shaper (directed plain : Bool) : Option Shaper :=
  if directed then some .directed else if plain then some .plain else none

theorem shaper_directed_first (p : Bool) : shaper true p = some .directed := rfl

theorem shaper_none : shaper false false = none := rfl

/-- `TryExtractClusteredShapedRunAdvances`: code point character offsets (prefix sums). -/
def offsets : Nat → List Nat → List Nat
  | o, [] => [o]
  | o, l :: ls => o :: offsets (o + l) ls

theorem offsets_length (ls : List Nat) : ∀ o, (offsets o ls).length = ls.length + 1 := by
  induction ls with
  | nil => intro; rfl
  | cons l ls ih => intro o; simp [offsets, ih]

theorem offsets_last (ls : List Nat) : ∀ o, (offsets o ls).getLast? = some (o + ls.sum) := by
  induction ls with
  | nil => intro; simp [offsets]
  | cons l ls ih => intro o; simp only [offsets, List.getLast?_cons, ih, Option.getD_some, List.sum_cons, Nat.add_assoc]

def glyphArraysOk (glyphs points clusters : Nat) : Bool := glyphs > 0 && points == glyphs && clusters == glyphs

theorem glyph_arrays_mismatch (g c : Nat) (h : g ≠ c) : glyphArraysOk g g c = false := by
  have : c ≠ g := fun e => h e.symm
  simp [glyphArraysOk, this]

/-- `TryFindShapedClusterAdvance`: the advance is the non-negative distance to the next glyph. -/
def clusterAdvance (firstX nextX : Option Rat) (runAdvance : Rat) : Rat :=
  match firstX with
  | none => 0
  | some x => max 0 (nextX.getD runAdvance - x)

theorem cluster_advance_nonneg (f n : Option Rat) (r : Rat) : 0 ≤ clusterAdvance f n r := by
  unfold clusterAdvance; split
  · exact Rat.le_refl
  · rw [Rat.max_def]; split <;> grind

theorem cluster_advance_empty (n : Option Rat) (r : Rat) : clusterAdvance none n r = 0 := rfl

/-- `TryCreatePrefixEquivalentSimpleRunAdvances`: each code point gets its isolated advance plus
    the previous run delta; returns the advances and the final delta. -/
def prefixEq : Rat → List (Rat × Rat) → List Rat × Rat
  | prev, [] => ([], prev)
  | prev, (iso, run) :: rest =>
    let r := prefixEq (run - iso) rest
    ((iso + prev) :: r.1, r.2)

theorem prefix_eq_sum (xs : List (Rat × Rat)) : ∀ prev : Rat,
    (prefixEq prev xs).1.sum + (prefixEq prev xs).2 = prev + (xs.map (·.2)).sum := by
  induction xs with
  | nil => intro; simp [prefixEq]; grind
  | cons x xs ih =>
    intro prev
    obtain ⟨iso, run⟩ := x
    have := ih (run - iso)
    simp only [prefixEq, List.sum_cons, List.map_cons] at this ⊢
    grind

theorem prefix_eq_length (xs : List (Rat × Rat)) : ∀ prev : Rat, (prefixEq prev xs).1.length = xs.length := by
  induction xs with
  | nil => intro; rfl
  | cons x xs ih => intro prev; simp [prefixEq, ih]

/-- `HasMatchingSampledPrefixMeasurements`: at least one validated prefix, matching counts. -/
def prefixMatch (codepoints advances : Nat) (samples : List Bool) : Bool :=
  codepoints > 0 && codepoints == advances && samples.all id && !samples.isEmpty

theorem prefix_match_no_samples (n : Nat) : prefixMatch n n [] = false := by simp [prefixMatch]

theorem prefix_match_mismatch (n m : Nat) (s : List Bool) (h : n ≠ m) : prefixMatch n m s = false := by
  simp [prefixMatch, h]

/-- `TryMeasureSimpleRunCodepointAdvance`: invalid measured advances become zero. -/
def sanitize (a : Rat) : Rat := if 0 < a then a else 0

theorem sanitize_nonneg (a : Rat) : 0 ≤ sanitize a := by
  unfold sanitize; split <;> grind

def measureCached (local_ global : Option Rat) (measured : Rat) : Rat :=
  match local_ with
  | some v => v
  | none => match global with | some v => v | none => sanitize measured

theorem measure_local_hit (v : Rat) (g : Option Rat) (m : Rat) : measureCached (some v) g m = v := rfl

/-- `SimpleRunCodepointAdvanceCache`: eight inline slots plus an overflow map. -/
abbrev Slots := List (Option (String × Rat))

def setInline : Slots → String → Rat → Option Slots
  | [], _, _ => none
  | none :: ss, k, v => some (some (k, v) :: ss)
  | some (k', v') :: ss, k, v => if k' = k then some (some (k, v) :: ss) else (setInline ss k v).map (some (k', v') :: ·)

def getInline : Slots → String → Option Rat
  | [], _ => none
  | none :: ss, k => getInline ss k
  | some (k', v) :: ss, k => if k' = k then some v else getInline ss k

def set (c : Slots × List (String × Rat)) (k : String) (v : Rat) : Slots × List (String × Rat) :=
  match setInline c.1 k v with
  | some s => (s, c.2)
  | none => (c.1, (k, v) :: c.2)

def get (c : Slots × List (String × Rat)) (k : String) : Option Rat :=
  match getInline c.1 k with
  | some v => some v
  | none => c.2.lookup k

theorem set_inline_get (ss : Slots) (k : String) (v : Rat) : ∀ ss', setInline ss k v = some ss' → getInline ss' k = some v := by
  induction ss with
  | nil => intro ss' h; simp [setInline] at h
  | cons s ss ih =>
    intro ss' h
    cases s with
    | none => simp only [setInline, Option.some.injEq] at h; subst h; simp [getInline]
    | some p =>
      obtain ⟨k', v'⟩ := p
      simp only [setInline] at h
      split at h
      · simp only [Option.some.injEq] at h; subst h; simp [getInline]
      · next hk =>
        cases hs : setInline ss k v with
        | none => simp [hs] at h
        | some t =>
          simp only [hs, Option.map_some, Option.some.injEq] at h
          subst h
          simp [getInline, hk, ih t hs]

theorem set_inline_full (ss : Slots) (k : String) (v : Rat) (h : setInline ss k v = none) : getInline ss k = none := by
  induction ss with
  | nil => rfl
  | cons s ss ih =>
    cases s with
    | none => simp [setInline] at h
    | some p =>
      obtain ⟨k', v'⟩ := p
      simp only [setInline] at h
      split at h
      · simp at h
      · next hk =>
        cases hs : setInline ss k v with
        | none => simp [getInline, hk, ih hs]
        | some t => simp [hs] at h

theorem get_after_set (c : Slots × List (String × Rat)) (k : String) (v : Rat) : get (set c k v) k = some v := by
  unfold set
  cases hs : setInline c.1 k v with
  | some s => simp [get, set_inline_get c.1 k v s hs]
  | none => simp [get, set_inline_full c.1 k v hs, List.lookup]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f7 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs"
  let f8 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part38.cs"
  [ ⟨``simple_single_codepoint, .impl, s, f7, "L215-L267", [], "Single code points are not split from a shaped run."⟩,
    ⟨``simple_rtl, .impl, s, f7, "L215-L267", ["property.direction"], "Right-to-left runs are not measured as simple shaped runs."⟩,
    ⟨``clustered_not_needed, .impl, s, f7, "L269-L299", [], "Runs without clusters skip clustered shaping."⟩,
    ⟨``cache_key_direction, .impl, s, f7, "L358-L383", ["property.direction"], "Direction is part of the natural advance cache key."⟩,
    ⟨``single_run_resolver_first, .impl, s, f7, "L385-L415", ["property.font-family"], "A run typeface is preferred."⟩,
    ⟨``single_run_two_spans, .impl, s, f7, "L385-L415", ["property.font-family"], "Fallback spans prevent single-run shaping."⟩,
    ⟨``single_span_partial, .impl, s, f7, "L417-L437", ["property.font-family"], "The single span must cover the text."⟩,
    ⟨``shaper_directed_first, .impl, s, f7, "L439-L457", [], "The directed glyph run resolver is preferred."⟩,
    ⟨``shaper_none, .impl, s, f7, "L439-L457", [], "Without a resolver nothing is shaped."⟩,
    ⟨``offsets_last, .impl, s, f7, "L522-L592", [], "Code point offsets end at the text length."⟩,
    ⟨``offsets_length, .impl, s, f7, "L522-L592", [], "One offset per code point plus the end."⟩,
    ⟨``glyph_arrays_mismatch, .impl, s, f7, "L522-L592", [], "Inconsistent glyph arrays are rejected."⟩,
    ⟨``cluster_advance_nonneg, .impl, s, f8, "L21-L53", [], "Shaped cluster advances are non-negative."⟩,
    ⟨``cluster_advance_empty, .impl, s, f8, "L21-L53", [], "Clusters without glyphs advance by zero."⟩,
    ⟨``prefix_eq_sum, .impl, s, f8, "L55-L107", [], "Prefix-equivalent advances add up to the shaped run."⟩,
    ⟨``prefix_eq_length, .impl, s, f8, "L55-L107", [], "One prefix-equivalent advance per code point."⟩,
    ⟨``prefix_match_no_samples, .impl, s, f8, "L109-L156", [], "Unvalidated prefixes are not trusted."⟩,
    ⟨``prefix_match_mismatch, .impl, s, f8, "L109-L156", [], "Mismatched advance counts are rejected."⟩,
    ⟨``sanitize_nonneg, .impl, s, f8, "L205-L236", [], "Measured code point advances are non-negative."⟩,
    ⟨``measure_local_hit, .impl, s, f8, "L205-L236", [], "The local cache answers first."⟩,
    ⟨``get_after_set, .impl, s, f8, "L258-L315", [], "A stored code point advance is read back."⟩,
    ⟨``set_inline_full, .impl, s, f8, "L317-L326", [], "Full inline slots spill into the overflow map."⟩,
    ⟨``set_inline_get, .impl, s, f8, "L328-L387", [], "Inline slots return the stored value."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapedAdvances
