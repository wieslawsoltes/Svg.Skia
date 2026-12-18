import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part11.cs / Part12.cs / Part13.cs — positioned glyph bounds

  Bounds and draw dispatch of absolutely positioned code points: `UnionBounds` (empty rects are
  ignored), `MeasureCodepointPlacementBounds` (union of the measured glyph boxes, advance of the
  last measured glyph), the metrics box of `TryMeasureResolvedFallbackCodepointBounds`, the
  space-advance memo of `TryMeasureSimpleAsciiCodepointPlacementBounds`, the source priority of
  `TryMeasurePositionedCodepointBounds` / `TryGetCodepointDecorationExtents`, the guards of
  `TryDrawCompactPositionedTextRun`, `TryCreateSimpleAsciiPositionedRunPaint`,
  `TryCreateSimpleAsciiPositionedBoundsPaint`, `HasCustomTextShapingProperties`, and the
  rendered-bounds cache of `TryGetRenderedTextLocalBounds` / `CacheRenderedTextLocalBoundsIfNeeded`.
  Glyph measurement and shaping are opaque functions; scale/rotation are applied after the boxes
  modelled here.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPlacementBounds

structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat
  deriving DecidableEq, Repr

/-- `SKRect.IsEmpty`: `Width <= 0 || Height <= 0`. -/
def Rect.isEmpty (x : Rect) : Bool := decide (x.r ≤ x.l) || decide (x.b ≤ x.t)

def Rect.union (x y : Rect) : Rect := ⟨min x.l y.l, min x.t y.t, max x.r y.r, max x.b y.b⟩

def Rect.contains (outer inner : Rect) : Prop :=
  outer.l ≤ inner.l ∧ outer.t ≤ inner.t ∧ inner.r ≤ outer.r ∧ inner.b ≤ outer.b

/-- `UnionBounds`. -/
def unionBounds (acc cand : Rect) : Rect :=
  if cand.isEmpty then acc else if acc.isEmpty then cand else acc.union cand

theorem union_bounds_contains (acc cand : Rect) (h : cand.isEmpty = false) :
    (unionBounds acc cand).contains cand ∧ (acc.isEmpty = false → (unionBounds acc cand).contains acc) := by
  unfold unionBounds Rect.contains Rect.union
  cases he : acc.isEmpty <;> simp [h] <;> grind

/-- The loop of `MeasureCodepointPlacementBounds`: `none` = the code point could not be measured. -/
def measureAll : Rect → Rat → List (Option (Rect × Rat)) → Rect × Rat
  | acc, adv, [] => (acc, adv)
  | acc, adv, none :: cs => measureAll acc adv cs
  | acc, _, some (r, a) :: cs => measureAll (unionBounds acc r) a cs

theorem measure_all_mono : ∀ (cs : List (Option (Rect × Rat))) (acc : Rect) (adv : Rat),
    acc.isEmpty = false → (measureAll acc adv cs).1.contains acc ∧ (measureAll acc adv cs).1.isEmpty = false
  | [], acc, _, h => by simp [measureAll, Rect.contains, h]
  | none :: cs, acc, adv, h => measure_all_mono cs acc adv h
  | some (r, a) :: cs, acc, _, h => by
    simp only [measureAll]
    have hu : (unionBounds acc r).contains acc ∧ (unionBounds acc r).isEmpty = false := by
      unfold unionBounds Rect.contains Rect.union Rect.isEmpty at *
      cases hr : r.isEmpty <;> simp_all [Rect.isEmpty] <;> grind
    obtain ⟨h1, h2⟩ := measure_all_mono cs _ a hu.2
    refine ⟨?_, h2⟩
    unfold Rect.contains at *; grind

/-- Every successfully measured, non-empty glyph box lies inside the returned bounds. -/
theorem measure_all_contains : ∀ (cs : List (Option (Rect × Rat))) (acc : Rect) (adv : Rat) (r : Rect) (a : Rat),
    some (r, a) ∈ cs → r.isEmpty = false → (measureAll acc adv cs).1.contains r
  | [], _, _, _, _, h, _ => by simp at h
  | c :: cs, acc, adv, r, a, h, hr => by
    rcases List.mem_cons.mp h with rfl | h'
    · simp only [measureAll]
      have hu := union_bounds_contains acc r hr
      have hne : (unionBounds acc r).isEmpty = false := by
        unfold unionBounds Rect.union Rect.isEmpty at *; cases hacc : acc.isEmpty <;> simp_all <;> grind
      have := (measure_all_mono cs _ a hne).1
      unfold Rect.contains at *; grind
    · cases c with
      | none => exact measure_all_contains cs acc adv r a h' hr
      | some p => obtain ⟨r', a'⟩ := p; exact measure_all_contains cs _ a' r a h' hr

/-- The reported advance is the advance of the last measured code point. -/
theorem measure_all_advance (cs : List (Option (Rect × Rat))) (acc : Rect) (adv : Rat) (r : Rect) (a : Rat) :
    (measureAll acc adv (cs ++ [some (r, a)])).2 = a := by
  induction cs generalizing acc adv with
  | nil => simp [measureAll]
  | cons c cs ih => cases c with
    | none => simpa [measureAll] using ih acc adv
    | some p => obtain ⟨r', a'⟩ := p; simpa [measureAll] using ih _ a'

/-- The metrics fallback box of `TryMeasureResolvedFallbackCodepointBounds`. -/
def metricsBox (x y ascent descent advance : Rat) : Rect := ⟨x, y + ascent, x + advance, y + descent⟩

theorem metrics_box_size (x y asc desc adv : Rat) :
    (metricsBox x y asc desc adv).r - (metricsBox x y asc desc adv).l = adv ∧
    (metricsBox x y asc desc adv).b - (metricsBox x y asc desc adv).t = desc - asc := by
  simp only [metricsBox]; constructor <;> grind

/-- `IsValidPositiveAdvance` (`none` = NaN/∞). -/
def validPos : Option Rat → Bool | some v => decide (0 < v) | none => false

/-- The per-glyph advances of `TryMeasureSimpleAsciiCodepointPlacementBounds` with the space
    memo `spaceAdvance` (initially NaN). -/
def asciiAdvances (m : String → Rat) : Option Rat → List String → List Rat
  | _, [] => []
  | sa, c :: cs =>
    let g := if c = " " then sa else none
    if validPos g then g.getD 0 :: asciiAdvances m sa cs
    else m c :: asciiAdvances m (if c = " " then some (m c) else sa) cs

/-- The space memo is transparent: every glyph gets the advance a fresh measurement gives. -/
theorem ascii_advances_memo (m : String → Rat) (cs : List String) :
    ∀ sa, (sa = none ∨ sa = some (m " ")) → asciiAdvances m sa cs = cs.map m := by
  induction cs with
  | nil => intro _ _; rfl
  | cons c cs ih =>
    intro sa hsa
    simp only [asciiAdvances, List.map_cons]
    by_cases hc : c = " "
    · subst hc
      rcases hsa with rfl | rfl
      · simp [validPos, ih]
      · by_cases hp : 0 < m " " <;> simp [validPos, hp, ih]
    · simp [hc, validPos, ih sa hsa]

/-- `HasCustomTextShapingProperties`. -/
def customShaping (features kerning ligatures : String) : Bool :=
  !features.isEmpty || !kerning.isEmpty || !ligatures.isEmpty

/-- `TryDrawCompactPositionedTextRun` guard (`MinCompactPositionedTextRunCodepoints = 24`). -/
def canCompact (codepoints placements : Nat) (custom : Bool) : Bool :=
  !(codepoints < 24 || codepoints != placements || custom)

/-- `TryDrawSimpleAsciiCodepointPlacements`: one batched run, or one draw per code point. -/
def drawCalls (n : Nat) (custom : Bool) : List Nat :=
  if canCompact n n custom then [n] else List.replicate n 1

/-- Each code point is drawn exactly once, batched or not. -/
theorem draw_calls_total (n : Nat) (c : Bool) : (drawCalls n c).sum = n := by
  unfold drawCalls; split <;> simp

theorem compact_requires (n p : Nat) (c : Bool) (h : canCompact n p c = true) :
    24 ≤ n ∧ n = p ∧ c = false := by
  cases c <;> simp [canCompact] at h ⊢ <;> omega

theorem custom_shaping_default : customShaping "" "" "" = false ∧ customShaping "" "none" "" = true := by decide

/-- `TryCreateSimpleAsciiPositionedRunPaint`: succeeds only with one placement per code point. -/
def asciiRunPaint (placements : Nat) (simple smallCaps sameFallback svgFont shaped : Bool) (codepoints : Nat) : Bool :=
  if placements == 0 || !simple || smallCaps then false
  else if !sameFallback then false
  else if svgFont || !shaped then false
  else codepoints == placements

theorem ascii_run_paint_counts (p : Nat) (a b c d e : Bool) (n : Nat) (h : asciiRunPaint p a b c d e n = true) :
    0 < p ∧ n = p := by
  unfold asciiRunPaint at h; repeat' split at h
  all_goals simp_all; try omega

/-- The padding of `TryCreateSimpleAsciiPositionedBoundsPaint`. -/
def boundsPadding (textSize : Rat) : Rat := max 1 (textSize * (1/4))

theorem bounds_padding_bounds (s : Rat) : 1 ≤ boundsPadding s ∧ s / 4 ≤ boundsPadding s := by
  unfold boundsPadding; constructor <;> grind

/-- The source order of `TryMeasurePositionedCodepointBounds`: the fallback cache, an SVG font
    layout, a freshly resolved fallback; the advance is scaled by the placement's `ScaleX`. -/
def measureAdvance (cached svgFont : Option Rat) (resolved scaleX : Rat) : Rat :=
  match cached with
  | some a => a * scaleX
  | none => match svgFont with
    | some a => a * scaleX
    | none => resolved * scaleX

theorem measure_advance_priority (s : Option Rat) (r k a : Rat) :
    measureAdvance (some a) s r k = a * k ∧ measureAdvance none (some a) r k = a * k ∧
    measureAdvance none none r k = r * k := by
  simp [measureAdvance]

/-- `TryGetCodepointDecorationExtents`: `[0, advance]`, successful iff the advance is positive. -/
def decorationExtents (cached svgFont : Option Rat) (resolved : Rat) : Rat × Rat × Bool :=
  let a := match cached with | some a => a | none => match svgFont with | some a => a | none => resolved
  (0, a, decide (0 < a))

theorem decoration_extents_ok (c s : Option Rat) (r : Rat) :
    (decorationExtents c s r).1 = 0 ∧ ((decorationExtents c s r).2.2 = true ↔ 0 < (decorationExtents c s r).2.1) := by
  simp [decorationExtents]

/-- `TryGetRenderedTextLocalBounds` + `CacheRenderedTextLocalBoundsIfNeeded`: only texts of at
    most 64 UTF-16 units are cached, and only non-empty bounds count as success. -/
def renderedBounds (len : Nat) (cacheHit : Option Rect) (pathBounds : Option Rect) (measured : Rect) :
    Option Rect × Bool :=
  let canCache := decide (len ≤ 64)
  match (if canCache then cacheHit else none) with
  | some r => (some r, false)
  | none =>
    let r := pathBounds.getD measured
    if r.isEmpty then (none, false) else (some r, canCache)

/-- A cache entry is never stored for long texts nor for empty bounds. -/
theorem rendered_bounds_cache_store (n : Nat) (c p : Option Rect) (m : Rect)
    (h : (renderedBounds n c p m).2 = true) : n ≤ 64 ∧ ∃ r, (renderedBounds n c p m).1 = some r ∧ r.isEmpty = false := by
  unfold renderedBounds at *
  by_cases hn : n ≤ 64
  · simp only [hn, decide_true, ite_true] at *
    cases c with
    | some r => simp at h
    | none => simp only at *; split at h <;> simp_all
  · simp only [hn, decide_false, Bool.false_eq_true, ite_false] at *
    split at h <;> simp_all

/-- `CacheRenderedTextLocalBoundsIfNeeded`: `(stored, success)`. -/
def cacheIfNeeded (canCache : Bool) (r : Rect) : Bool × Bool :=
  if r.isEmpty then (false, false) else (canCache, true)

theorem cache_if_needed_spec (c : Bool) (r : Rect) :
    (cacheIfNeeded c r).2 = !r.isEmpty ∧ ((cacheIfNeeded c r).1 = true ↔ c = true ∧ r.isEmpty = false) := by
  unfold cacheIfNeeded; cases r.isEmpty <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f11 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part11.cs"
  [ ⟨``draw_calls_total, .impl, s, f11, "L21-L48", [], "TryDrawSimpleAsciiCodepointPlacements draws every code point exactly once."⟩,
    ⟨``compact_requires, .impl, s, f11, "L50-L77", [], "The compact positioned run needs at least 24 code points, one placement each."⟩,
    ⟨``custom_shaping_default, .impl, s, f11, "L79-L84", ["property.kerning"], "HasCustomTextShapingProperties: any set feature, kerning or ligature property."⟩,
    ⟨``measure_all_contains, .impl, s, f11, "L225-L262", [], "MeasureCodepointPlacementBounds contains every measured glyph box."⟩,
    ⟨``measure_all_advance, .impl, s, f11, "L264-L298", [], "MeasureCodepointPlacementBounds reports the advance of the last measured code point."⟩,
    ⟨``ascii_advances_memo, .impl, s, f11, "L300-L363", [], "The space-advance memo of the simple ASCII bounds path is transparent."⟩,
    ⟨``bounds_padding_bounds, .impl, s, f11, "L365-L399", [], "The fast positioned bounds padding is at least 1 and a quarter of the font size."⟩,
    ⟨``ascii_run_paint_counts, .impl, s, f11, "L416-L449", [], "The simple ASCII positioned paint needs one placement per code point."⟩,
    ⟨``measure_advance_priority, .impl, s, f11, "L451-L484", [], "Positioned glyph measurement prefers the cache, then SVG fonts, then fallback."⟩,
    ⟨``metrics_box_size, .impl, s, f11, "L486-L523", [], "The metrics fallback box spans the advance and ascent..descent."⟩,
    ⟨``decoration_extents_ok, .impl, s, f11, "L525-L558", ["property.text-decoration"], "Decoration extents are [0, advance] and need a positive advance."⟩,
    ⟨``rendered_bounds_cache_store, .impl, s, f11, "L560-L583", [], "Rendered text bounds are cached only for short texts and non-empty bounds."⟩,
    ⟨``cache_if_needed_spec, .perf, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part12.cs", "L43-L60", [], "CacheRenderedTextLocalBoundsIfNeeded stores only non-empty bounds."⟩,
    ⟨``union_bounds_contains, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs", "L294-L304", [], "UnionBounds ignores empty candidates and contains both operands."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPlacementBounds
