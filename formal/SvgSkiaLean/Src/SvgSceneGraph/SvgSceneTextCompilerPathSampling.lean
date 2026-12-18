import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs — path sampling, tangents and chunk predicates

  `ScalePathSampleDistances` (rescale cumulative distances to the author `pathLength`),
  `IsSingleClosedSubpath`, `TryGetAuthorPathLength`, the tangent fallbacks
  (`TryGetPathSegmentTangent`, `GetPathStartTangent`, `GetPathEndTangent`,
  `ResolvePathSegmentTangent`, `Normalize`/`TryNormalize`: `(1, 0)` when undefined),
  `GetPathSampleBounds`, `IsPercentageStartOffset`, the step budget (`ClampSteps`,
  `NormalizeTextPathSamplingScale` ∈ [1, 64], `ResolveTextPathSamplingMaxSteps`,
  `ResolveTextPathCurveSteps`, `ResolveTextPathFixedSteps`), `ClampFloat`, `NearlyEquals`, and
  the positioning predicates `HasExplicitTextPositioning`, `StartsPositionedTextChunk`,
  `CanUseFlattenedTextLengthLayout`. Segment tangents are an opaque `Option` per index; `NaN`
  scales are `none`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSampling

/-- `ScalePathSampleDistances`. -/
def scaleDistances (ds : List Rat) (pathLength : Rat) : List Rat :=
  match ds.getLast? with
  | none => []
  | some m => if m ≤ 0 ∨ pathLength ≤ 0 then ds else ds.map (· * (pathLength / m))

/-- After rescaling, the path ends exactly at the author `pathLength`. -/
theorem scale_distances_last (ds : List Rat) (m L : Rat) (h : ds.getLast? = some m) (hm : 0 < m) (hL : 0 < L) :
    (scaleDistances ds L).getLast? = some L := by
  have h1 : ¬ (m ≤ 0 ∨ L ≤ 0) := by grind
  simp only [scaleDistances, h, h1, ite_false, List.getLast?_map, Option.map_some]
  congr 1; have : m ≠ 0 := by grind
  grind

/-- `IsSingleClosedSubpath`. -/
def singleClosed (n : Nat) (lastCloses innerStarts : Bool) (endpointsNear : Bool) : Bool :=
  !(n < 2 || !lastCloses) && !innerStarts && endpointsNear

theorem single_closed_requires (n : Nat) (a b c : Bool) (h : singleClosed n a b c = true) :
    2 ≤ n ∧ a = true ∧ b = false ∧ c = true := by
  cases a <;> cases b <;> cases c <;> simp [singleClosed] at h ⊢ <;> omega

/-- `TryGetAuthorPathLength`: only a positive `pathLength` counts. -/
def authorPathLength (v : Option Rat) : Option Rat := v.filter (0 < ·)

theorem author_path_length_pos (v : Option Rat) (x : Rat) (h : authorPathLength v = some x) : 0 < x := by
  cases v <;> simp_all [authorPathLength, Option.filter]
  grind

/-- `TryGetPathSegmentTangent` guard (index range, no subpath start). -/
def segmentTangent (count : Nat) (startsSubpath : Nat → Bool) (normalized : Nat → Option (Rat × Rat)) (i : Nat) :
    Option (Rat × Rat) :=
  if i = 0 ∨ count ≤ i ∨ startsSubpath i then none else normalized i

/-- `GetPathStartTangent` / `GetPathEndTangent`: the first (last) defined tangent, else `(1, 0)`. -/
def firstTangent (t : Nat → Option (Rat × Rat)) (idx : List Nat) : Rat × Rat :=
  ((idx.filterMap t).head?).getD (1, 0)

theorem first_tangent_default (idx : List Nat) : firstTangent (fun _ => none) idx = (1, 0) := by
  have : idx.filterMap (fun _ => (none : Option (Rat × Rat))) = [] := by simp
  simp only [firstTangent, this]; rfl

theorem start_tangent_first (t : Nat → Option (Rat × Rat)) (v : Rat × Rat) (rest : List Nat) (h : t 1 = some v) :
    firstTangent t (1 :: rest) = v := by simp [firstTangent, h]

/-- `ResolvePathSegmentTangent`: own segment, then forward, then backward. -/
def resolveTangent (t : Nat → Option (Rat × Rat)) (count i : Nat) : Rat × Rat :=
  firstTangent t ([i] ++ (List.range count).filter (i < ·) ++ ((List.range i).filter (1 ≤ ·)).reverse)

theorem resolve_tangent_own (t : Nat → Option (Rat × Rat)) (n i : Nat) (v : Rat × Rat) (h : t i = some v) :
    resolveTangent t n i = v := by simp [resolveTangent, firstTangent, h]

theorem segment_tangent_first_none (n : Nat) (s : Nat → Bool) (f : Nat → Option (Rat × Rat)) :
    segmentTangent n s f 0 = none ∧ segmentTangent n s f n = none := by simp [segmentTangent]

/-- `GetPathSampleBounds`. -/
def sampleBounds : List (Rat × Rat) → Option (Rat × Rat × Rat × Rat)
  | [] => none
  | p :: ps => some (ps.foldl (fun b q => (min b.1 q.1, min b.2.1 q.2, max b.2.2.1 q.1, max b.2.2.2 q.2)) (p.1, p.2, p.1, p.2))

theorem sample_bounds_fold (ps : List (Rat × Rat)) : ∀ b : Rat × Rat × Rat × Rat, ∀ q ∈ ps,
    let r := ps.foldl (fun b q => (min b.1 q.1, min b.2.1 q.2, max b.2.2.1 q.1, max b.2.2.2 q.2)) b
    r.1 ≤ q.1 ∧ q.1 ≤ r.2.2.1 := by
  induction ps with
  | nil => intro b q h; simp at h
  | cons x xs ih =>
    intro b q hq
    simp only [List.foldl_cons]
    rcases List.mem_cons.mp hq with rfl | h
    · have mono : ∀ (zs : List (Rat × Rat)) (c : Rat × Rat × Rat × Rat),
          (zs.foldl (fun b q => (min b.1 q.1, min b.2.1 q.2, max b.2.2.1 q.1, max b.2.2.2 q.2)) c).1 ≤ c.1 ∧
          c.2.2.1 ≤ (zs.foldl (fun b q => (min b.1 q.1, min b.2.1 q.2, max b.2.2.1 q.1, max b.2.2.2 q.2)) c).2.2.1 := by
        intro zs
        induction zs with
        | nil => intro c; simp <;> grind
        | cons z zs ihz => intro c; have := ihz (min c.1 z.1, min c.2.1 z.2, max c.2.2.1 z.1, max c.2.2.2 z.2); simp at this ⊢; grind
      have := mono xs (min b.1 q.1, min b.2.1 q.2, max b.2.2.1 q.1, max b.2.2.2 q.2)
      simp at this ⊢; grind
    · exact ih _ q h

/-- `IsPercentageStartOffset`: a percentage unit, or a raw value ending in `%`. -/
def isPercentStart (unitIsPercent : Bool) (raw : Option (List Char)) : Bool :=
  unitIsPercent || match raw with | some r => (r.reverse.dropWhile Char.isWhitespace).head? == some '%' | none => false

theorem percent_start_raw : isPercentStart false (some "50% ".toList) = true ∧ isPercentStart false (some "50".toList) = false := by
  decide

/-- `ClampSteps` / `ClampFloat`. -/
def clampI (v lo hi : Int) : Int := if v < lo then lo else if v > hi then hi else v

theorem clamp_in_range (v lo hi : Int) (h : lo ≤ hi) : lo ≤ clampI v lo hi ∧ clampI v lo hi ≤ hi := by
  unfold clampI; split
  · omega
  · split <;> omega

def clampR (v lo hi : Rat) : Rat := if v < lo then lo else if v > hi then hi else v

theorem clamp_float_range (v lo hi : Rat) (h : lo ≤ hi) : lo ≤ clampR v lo hi ∧ clampR v lo hi ≤ hi := by
  unfold clampR; split
  · grind
  · split <;> grind

/-- `NormalizeTextPathSamplingScale` (`none` = NaN/∞). -/
def normalizeScale (s : Option Rat) : Rat := match s with | some v => if v ≤ 1 then 1 else min v 64 | none => 1

theorem normalize_scale_range (s : Option Rat) : 1 ≤ normalizeScale s ∧ normalizeScale s ≤ 64 := by
  unfold normalizeScale; split
  · split <;> constructor <;> grind
  · constructor <;> decide

/-- `ResolveTextPathSamplingMaxSteps`. -/
def maxSteps (scale : Rat) (default : Nat) : Nat := if scale ≤ 1 then default else 8192

/-- `ResolveTextPathCurveSteps` / `ResolveTextPathFixedSteps` (`scaled` = the scaled step count
    when finite, rounded up). -/
def curveSteps (scaled : Option Int) (minSteps maxS : Int) : Int :=
  match scaled with
  | some v => if v > maxS then maxS else clampI v minSteps maxS
  | none => maxS

theorem curve_steps_bounded (s : Option Int) (lo hi : Int) (h : lo ≤ hi) : curveSteps s lo hi ≤ hi := by
  unfold curveSteps; split
  · split
    · omega
    · exact (clamp_in_range _ _ _ h).2
  · omega

theorem max_steps_default (d : Nat) : maxSteps 1 d = d ∧ maxSteps 2 d = 8192 := by
  have : ¬ ((2 : Rat) ≤ 1) := by decide +kernel
  simp [maxSteps, this]

theorem curve_steps_fixed (lo hi : Int) (v : Int) (h : v > hi) : curveSteps (some v) lo hi = hi ∧ curveSteps none lo hi = hi := by
  simp [curveSteps, h]

/-- `NearlyEquals`. -/
def absR (r : Rat) : Rat := if r < 0 then -r else r

def nearly (a b : Rat × Rat) : Bool := decide (absR (a.1 - b.1) ≤ 1/1000) && decide (absR (a.2 - b.2) ≤ 1/1000)

theorem nearly_symm (a b : Rat × Rat) : nearly a b = nearly b a := by
  have h1 : absR (a.1 - b.1) = absR (b.1 - a.1) := by unfold absR; split <;> split <;> grind
  have h2 : absR (a.2 - b.2) = absR (b.2 - a.2) := by unfold absR; split <;> split <;> grind
  simp [nearly, h1, h2]

/-- `Normalize`: the fallback direction for a degenerate vector. -/
def normalizeOr (n : Option (Rat × Rat)) : Rat × Rat := n.getD (1, 0)

theorem normalize_fallback : normalizeOr none = (1, 0) := rfl

/-- `TryNormalize` keeps a defined direction. -/
theorem normalize_fallback_try (v : Rat × Rat) : normalizeOr (some v) = v := rfl

/-- `HasExplicitTextPositioning` / `StartsPositionedTextChunk` over the attribute list sizes. -/
def explicitPositioning (nx ny ndx ndy : Nat) (rotate shift : Bool) : Bool :=
  nx > 0 || ny > 0 || ndx > 0 || ndy > 0 || rotate || shift

def startsChunk (nx ny ndx ndy : Nat) (shift : Bool) : Bool := nx > 0 || ny > 0 || ndx > 0 || ndy > 0 || shift

theorem starts_chunk_explicit (a b c d : Nat) (r s : Bool) (h : startsChunk a b c d s = true) :
    explicitPositioning a b c d r s = true := by
  simp only [startsChunk, explicitPositioning, Bool.or_eq_true, decide_eq_true_eq] at *
  grind

/-- Witness: `StartsPositionedTextChunk` also reports a chunk for relative `dx`/`dy` and
    `baseline-shift`. It no longer drives white-space trimming (the child trim flag dropped it;
    `SvgSceneTextWhitespaceBoundaries.child_trim_ignores_positioning`), so a
    `<tspan dx="5"> b</tspan>` following `a` keeps its leading space, as in Chrome. -/
theorem defect_relative_shift_starts_chunk : startsChunk 0 0 1 0 false = true := by decide

/-- `CanUseFlattenedTextLengthLayout`. -/
def canFlattened (ownLength vertical rotate shift preLines positionedChunk explicitInline shape unsupported : Bool) : Bool :=
  ownLength && !vertical && !rotate && !shift && !preLines && (positionedChunk || (explicitInline && !shape)) && !unsupported

theorem flattened_needs_chunks_or_inline (a b c d e p i s u : Bool) (h : canFlattened a b c d e p i s u = true) :
    a = true ∧ (p = true ∨ i = true) := by
  cases a <;> cases p <;> cases i <;> simp_all [canFlattened]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs"
  let tp := ["text.TextpathLayoutRules"]
  [ ⟨``scale_distances_last, .impl, s, f, "L21-L46", ["attribute.path"], "ScalePathSampleDistances makes the path end at the author pathLength."⟩,
    ⟨``single_closed_requires, .impl, s, f, "L48-L64", tp, "A single closed subpath needs a closing last sample and no inner subpaths."⟩,
    ⟨``author_path_length_pos, .impl, s, f, "L66-L81", [], "Only a positive pathLength is used."⟩,
    ⟨``start_tangent_first, .impl, s, f, "L83-L96", tp, "The start tangent is the first defined segment tangent."⟩,
    ⟨``first_tangent_default, .impl, s, f, "L98-L111", tp, "Without segment tangents the end tangent is (1, 0)."⟩,
    ⟨``resolve_tangent_own, .impl, s, f, "L113-L137", tp, "ResolvePathSegmentTangent prefers the segment's own tangent."⟩,
    ⟨``segment_tangent_first_none, .impl, s, f, "L139-L154", tp, "Segment 0 and indices past the end have no tangent."⟩,
    ⟨``sample_bounds_fold, .impl, s, f, "L156-L177", [], "GetPathSampleBounds contains every sample."⟩,
    ⟨``percent_start_raw, .impl, s, f, "L179-L188", ["attribute.startOffset"], "A raw startOffset ending in % is a percentage."⟩,
    ⟨``clamp_in_range, .impl, s, f, "L453-L466", [], "ClampSteps stays within [min, max]."⟩,
    ⟨``normalize_scale_range, .impl, s, f, "L468-L476", [], "The sampling scale is normalised into [1, 64]."⟩,
    ⟨``curve_steps_bounded, .impl, s, f, "L478-L489", [], "Curve step counts never exceed the maximum."⟩,
    ⟨``max_steps_default, .impl, s, f, "L491-L494", [], "Unscaled sampling uses the default maximum steps."⟩,
    ⟨``curve_steps_fixed, .impl, s, f, "L496-L505", [], "Fixed step counts are clamped to the maximum."⟩,
    ⟨``clamp_float_range, .impl, s, f, "L507-L520", [], "ClampFloat stays within [min, max]."⟩,
    ⟨``nearly_symm, .impl, s, f, "L522-L526", [], "NearlyEquals is symmetric."⟩,
    ⟨``normalize_fallback, .impl, s, f, "L528-L533", [], "Normalize falls back to (1, 0)."⟩,
    ⟨``normalize_fallback_try, .impl, s, f, "L535-L546", [], "TryNormalize reports the (1, 0) fallback for degenerate vectors."⟩,
    ⟨``starts_chunk_explicit, .impl, s, f, "L548-L556", ["attribute.x", "attribute.rotate"], "Chunk starts are explicit positioning."⟩,
    ⟨``defect_relative_shift_starts_chunk, .impl, s, f, "L558-L565", ["text.TextLayoutIntroduction", "attribute.dx"],
      "Witness: StartsPositionedTextChunk counts relative dx/dy; it no longer trims white space."⟩,
    ⟨``flattened_needs_chunks_or_inline, .impl, s, f, "L567-L578", ["attribute.textLength"], "Flattened textLength layout needs positioned chunks or explicit inline-size."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSampling
