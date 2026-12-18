import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSamples

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part32.cs / Part45.cs / PreparedText.Part01.cs

  Part32: `CreateTextPathPlacementAdvances` (a multi-code-point cluster's advance is shared
  equally) and `EstimatePathSampleCapacity` with its local `AddCapacity` (saturating),
  `AppendEllipseSamples` and `AppendRoundRectSamples` (the estimate matches the samples built by
  `BuildPathSamples`).
  Part45: `TryGetAlignmentBaseline` and `ResolveScriptDominantBaseline`.
  PreparedText.Part01: `MeasureNaturalCodepointAdvancesCore` (prefix-difference advances add up
  to the whole text), `CreateNaturalTextAdvanceCacheKey`, `TryCreateLineStatsCacheKey` and
  `MeasureLineStatsCore`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextMetricsCaches

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSamples (roundRectSamples ellipseSamples clampRadius)

/-- `CreateTextPathPlacementAdvances`: each code point of a cluster gets an equal share. -/
def share (total : Rat) (k : Nat) : List Rat := List.replicate k (total / k)

theorem sum_rep (x : Rat) : ∀ n : Nat, (List.replicate n x).sum = n * x
  | 0 => by simp
  | n + 1 => by simp only [List.replicate_succ, List.sum_cons, sum_rep x n]; push_cast; grind

theorem share_sum (t : Rat) (k : Nat) (h : 0 < k) : (share t k).sum = t := by
  simp only [share, sum_rep]
  have : (k : Rat) ≠ 0 := by exact_mod_cast (Nat.pos_iff_ne_zero.mp h)
  grind

theorem share_length (t : Rat) (k : Nat) : (share t k).length = k := by simp [share]

/-- `AddCapacity`: saturating addition. -/
def addCapacity (max c n : Int) : Int := if n ≤ 0 then c else if c > max - n then max else c + n

theorem add_capacity_bounded (m c n : Int) (h : c ≤ m) : addCapacity m c n ≤ m := by
  unfold addCapacity; split
  · exact h
  · split <;> omega

theorem add_capacity_monotone (m c n : Int) (h : c ≤ m) : c ≤ addCapacity m c n := by
  unfold addCapacity; split
  · omega
  · split <;> omega

/-- The estimated ellipse capacity is the number of samples `BuildPathSamples` appends. -/
def ellipseCapacity (rx ry : Rat) (steps : Nat) : Nat := if rx ≤ 0 ∨ ry ≤ 0 then 0 else steps + 1

theorem ellipse_capacity_exact (rx ry : Rat) (n : Nat) : ellipseCapacity rx ry n = ellipseSamples rx ry n := rfl

/-- The estimated rounded-rectangle capacity matches the samples too. -/
def roundRectCapacity (w h rx ry : Rat) (arcSteps : Nat) : Nat :=
  if w ≤ 0 ∨ h ≤ 0 then 0
  else if clampRadius rx w ≤ 0 ∨ clampRadius ry h ≤ 0 then 5
  else 6 + 4 * arcSteps

theorem round_rect_capacity_exact (w h rx ry : Rat) (n : Nat) : roundRectCapacity w h rx ry n = roundRectSamples w h rx ry n := by
  unfold roundRectCapacity roundRectSamples
  split
  · rfl
  · split
    · rfl
    · omega

/-- `EstimatePathSampleCapacity` sums the per-command estimates. -/
def estimate (perCommand : List Nat) : Nat := perCommand.sum

theorem estimate_empty : estimate [] = 0 := rfl

theorem estimate_append (a b : List Nat) : estimate (a ++ b) = estimate a + estimate b := by simp [estimate]

/-- `TryGetAlignmentBaseline` keyword mapping. -/
inductive Baseline where
  | auto
  | alphabetic
  | middle
  | central
  | mathematical
  | ideographic
  | hanging
  | textBeforeEdge
  | textAfterEdge
  | textTop
  | textBottom
  deriving DecidableEq

def alignmentBaseline (v : String) : Option Baseline :=
  match v with
  | "baseline" => some .alphabetic
  | "alphabetic" => some .alphabetic
  | "auto" => some .auto
  | "middle" => some .middle
  | "center" => some .middle
  | "central" => some .central
  | "mathematical" => some .mathematical
  | "ideographic" => some .ideographic
  | "hanging" => some .hanging
  | "text-before-edge" => some .textBeforeEdge
  | "before-edge" => some .textBeforeEdge
  | "text-after-edge" => some .textAfterEdge
  | "after-edge" => some .textAfterEdge
  | "text-top" => some .textTop
  | "text-bottom" => some .textBottom
  | _ => none

theorem alignment_aliases : alignmentBaseline "baseline" = alignmentBaseline "alphabetic" ∧
    alignmentBaseline "before-edge" = alignmentBaseline "text-before-edge" ∧
    alignmentBaseline "center" = alignmentBaseline "middle" := by decide

theorem alignment_unknown : alignmentBaseline "top" = none := by decide

/-- `ResolveScriptDominantBaseline`: the dominant script among CJK, mathematical and hanging
    letters must outnumber Latin letters. -/
def scriptBaseline (cjk math hanging latin : Nat) : Baseline :=
  if cjk > latin ∧ cjk ≥ math ∧ cjk ≥ hanging then .ideographic
  else if math > latin ∧ math ≥ hanging then .mathematical
  else if hanging > latin then .hanging
  else .alphabetic

theorem script_latin_majority (c m h l : Nat) (hc : c ≤ l) (hm : m ≤ l) (hh : h ≤ l) : scriptBaseline c m h l = .alphabetic := by
  unfold scriptBaseline
  split
  · omega
  · split
    · omega
    · split
      · omega
      · rfl

theorem script_cjk : scriptBaseline 3 0 0 1 = .ideographic := rfl

/-- `MeasureNaturalCodepointAdvancesCore` fallback: advances are differences of prefix widths. -/
def prefixDiffs : List Rat → List Rat
  | a :: b :: rest => (b - a) :: prefixDiffs (b :: rest)
  | _ => []

theorem prefix_diffs_sum : ∀ (a : Rat) (rest : List Rat), (prefixDiffs (a :: rest)).sum = (rest.getLast?.getD a) - a
  | a, [] => by simp [prefixDiffs]; grind
  | a, b :: rest => by
    have ih := prefix_diffs_sum b rest
    simp only [prefixDiffs, List.sum_cons] at ih ⊢
    rw [ih]
    cases rest with
    | nil => simp; grind
    | cons c cs => simp; grind

theorem prefix_diffs_length : ∀ (a : Rat) (rest : List Rat), (prefixDiffs (a :: rest)).length = rest.length
  | _, [] => rfl
  | a, b :: rest => by simp [prefixDiffs, prefix_diffs_length b rest]

/-- `CreateNaturalTextAdvanceCacheKey` / `TryCreateLineStatsCacheKey`: alternate glyphs are keyed by
    identity, other text by its style. -/
def glyphIdentity (isAltGlyph : Bool) (id : Nat) : Nat := if isAltGlyph then id else 0

theorem glyph_identity_plain (i : Nat) : glyphIdentity false i = 0 := rfl

def lineStatsKey (text : String) : Option String := if text.isEmpty then none else some text

theorem line_stats_empty : lineStatsKey "" = none := rfl

/-- `MeasureLineStatsCore`: empty fallback text has no advance; several typeface spans add up. -/
def lineAdvance (spans : List Rat) : Rat := spans.sum

theorem line_advance_empty : lineAdvance [] = 0 := rfl

theorem line_advance_append (a b : List Rat) : lineAdvance (a ++ b) = lineAdvance a + lineAdvance b := by
  simp [lineAdvance]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f2 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part32.cs"
  let f5 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part45.cs"
  let fp := "src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.Part01.cs"
  [ ⟨``share_sum, .impl, s, f2, "L63-L135", ["element.textPath"], "Cluster advances are shared without loss."⟩,
    ⟨``share_length, .impl, s, f2, "L63-L135", ["element.textPath"], "Every code point of a cluster gets a share."⟩,
    ⟨``estimate_append, .impl, s, f2, "L272-L428", [], "The sample capacity estimate adds up per command."⟩,
    ⟨``estimate_empty, .impl, s, f2, "L272-L428", [], "Empty paths need no samples."⟩,
    ⟨``add_capacity_bounded, .impl, s, f2, "L285-L295", [], "Capacity saturates at the maximum."⟩,
    ⟨``add_capacity_monotone, .impl, s, f2, "L285-L295", [], "Capacity never shrinks."⟩,
    ⟨``ellipse_capacity_exact, .impl, s, f2, "L303-L315", [], "Ellipse capacity matches the samples built."⟩,
    ⟨``round_rect_capacity_exact, .impl, s, f2, "L317-L340", [], "Rounded rectangle capacity matches the samples built."⟩,
    ⟨``alignment_aliases, .impl, s, f5, "L21-L89", ["property.alignment-baseline"], "alignment-baseline aliases map to the same baseline."⟩,
    ⟨``alignment_unknown, .impl, s, f5, "L21-L89", ["property.alignment-baseline"], "Unknown alignment-baseline values are ignored."⟩,
    ⟨``script_latin_majority, .impl, s, f5, "L110-L165", ["property.dominant-baseline"], "Mostly Latin text uses the alphabetic baseline."⟩,
    ⟨``script_cjk, .impl, s, f5, "L110-L165", ["property.dominant-baseline"], "Mostly CJK text uses the ideographic baseline."⟩,
    ⟨``prefix_diffs_sum, .impl, s, fp, "L17-L163", [], "Prefix-difference advances add up to the text width."⟩,
    ⟨``prefix_diffs_length, .impl, s, fp, "L17-L163", [], "One prefix-difference advance per code point."⟩,
    ⟨``glyph_identity_plain, .impl, s, fp, "L289-L326", [], "Plain text is keyed by style, not identity."⟩,
    ⟨``line_stats_empty, .impl, s, fp, "L392-L438", [], "Empty text has no line stats key."⟩,
    ⟨``line_advance_empty, .impl, s, fp, "L456-L589", [], "Empty fallback text has no advance."⟩,
    ⟨``line_advance_append, .impl, s, fp, "L456-L589", ["property.font-family"], "Typeface span advances add up."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextMetricsCaches
