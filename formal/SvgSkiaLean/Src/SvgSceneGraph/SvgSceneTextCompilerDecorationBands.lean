import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part16.cs — decoration bands, content nodes, metric guards

  `TryGetDecorationBand` / `GetDecorationThickness` (font-metric thickness, else
  `max(1, 0.05·size)`; overline centred on the ascent, line-through on the strikeout position or
  `0.35·(ascent+descent)`, underline on the underline position or
  `max(0.5·descent, 0.08·size)`), `TryCreateLinearDecorationPath`,
  `TryCreatePositionedDecorationPath`, `DrawDecorationPath` (phases present only for available
  paints), `CanUseSkiaTextMetrics` (no SVG font layout), `GetContentNodes` /
  `GetContentNodeList` / `ToContentNodeList`, `IsEmptyAltGlyph` and
  `CanMeasureSequentialTextRunsDirectly`. Font metrics are inputs (`none` = not reported).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDecorationBands

/-- `GetDecorationThickness`. -/
def thickness (explicit : Option Rat) (fallback : Rat) : Rat :=
  if 0 < explicit.getD 0 then explicit.getD 0 else fallback

def fallbackThickness (size : Rat) : Rat := max 1 (size * (1/20))

inductive Line | overline | lineThrough | underline | blink
  deriving DecidableEq, Repr

structure Metrics where
  ascent : Rat
  descent : Rat
  underlineThickness : Option Rat
  underlinePosition : Option Rat
  strikeoutThickness : Option Rat
  strikeoutPosition : Option Rat

/-- `TryGetDecorationBand`: `(topOffset, bottomOffset)` relative to the baseline. -/
def band (size : Rat) (m : Metrics) : Line → Option (Rat × Rat)
  | .overline =>
    let t := thickness m.underlineThickness (fallbackThickness size)
    some (m.ascent - t * (1/2), m.ascent + t * (1/2))
  | .lineThrough =>
    let t := thickness m.strikeoutThickness (fallbackThickness size)
    let c := m.strikeoutPosition.getD ((m.ascent + m.descent) * (7/20))
    some (c - t * (1/2), c + t * (1/2))
  | .underline =>
    let t := thickness m.underlineThickness (fallbackThickness size)
    let c := m.underlinePosition.getD (max (m.descent * (1/2)) (size * (2/25)))
    some (c - t * (1/2), c + t * (1/2))
  | .blink => none

theorem thickness_pos (e : Option Rat) (size : Rat) : 0 < thickness e (fallbackThickness size) := by
  unfold thickness fallbackThickness; split
  · assumption
  · grind

/-- Every drawable line has a band of positive height (its thickness); blink has none. -/
theorem band_positive (size : Rat) (m : Metrics) (k : Line) (hk : k ≠ .blink) :
    ∃ top bot, band size m k = some (top, bot) ∧ top < bot := by
  cases k
  · have := thickness_pos m.underlineThickness size
    exact ⟨_, _, rfl, by grind⟩
  · have := thickness_pos m.strikeoutThickness size
    exact ⟨_, _, rfl, by grind⟩
  · have := thickness_pos m.underlineThickness size
    exact ⟨_, _, rfl, by grind⟩
  · exact absurd rfl hk

/-- Without font positions, the underline lies below the baseline and the overline is centred on
    the ascent above it. -/
theorem underline_below_baseline (size : Rat) (m : Metrics) (hs : 0 < size) (hp : m.underlinePosition = none) :
    ∃ top bot, band size m .underline = some (top, bot) ∧ 0 < (top + bot) / 2 := by
  refine ⟨_, _, rfl, ?_⟩
  simp only [hp, Option.getD_none]; grind

/-- `TryCreateLinearDecorationPath`: the rectangle `[startX, startX+advance] × band`. -/
def linearPath (startX baselineY advance size : Rat) (m : Metrics) (k : Line) : Option (Rat × Rat × Rat × Rat) :=
  match band size m k with
  | none => none
  | some (t, b) =>
    let top := min (baselineY + t) (baselineY + b)
    let bot := max (baselineY + t) (baselineY + b)
    if advance ≤ 0 ∨ bot - top ≤ 0 then none else some (startX, top, advance, bot - top)

/-- A drawable line yields a rectangle exactly when the advance is positive. -/
theorem linear_path_iff (sx by_ adv size : Rat) (m : Metrics) (k : Line) (hk : k ≠ .blink) :
    (linearPath sx by_ adv size m k).isSome = true ↔ 0 < adv := by
  obtain ⟨t, b, hb, htb⟩ := band_positive size m k hk
  simp only [linearPath, hb]
  split
  · rename_i h; simp only [Option.isSome_none, Bool.false_eq_true, false_iff]; grind
  · rename_i h; simp only [Option.isSome_some, true_iff]; grind

/-- `TryCreatePositionedDecorationPath`: four corners, from the left/right offsets and the band. -/
def positionedCorners (left right size : Rat) (m : Metrics) (k : Line) : Option (List (Rat × Rat)) :=
  (band size m k).map fun (t, b) => [(left, t), (right, t), (right, b), (left, b)]

theorem positioned_corners_quad (l r size : Rat) (m : Metrics) (k : Line) (hk : k ≠ .blink) :
    ∃ ps, positionedCorners l r size m k = some ps ∧ ps.length = 4 := by
  obtain ⟨t, b, hb, -⟩ := band_positive size m k hk
  exact ⟨[(l, t), (r, t), (r, b), (l, b)], by simp [positionedCorners, hb], rfl⟩

/-- `DrawDecorationPath`: a fill/stroke phase is emitted only when its paint exists. -/
inductive Phase | fill | stroke
  deriving DecidableEq, Repr

def decorationPhases (order : List Phase) (hasFill hasStroke : Bool) : List Phase :=
  order.filter fun | .fill => hasFill | .stroke => hasStroke

theorem decoration_phases_paints (o : List Phase) (f s : Bool) :
    (Phase.fill ∈ decorationPhases o f s → f = true) ∧ (Phase.stroke ∈ decorationPhases o f s → s = true) := by
  simp [decorationPhases]

/-- `CanUseSkiaTextMetrics`: Skia metrics are used unless an SVG font lays the text out. -/
def canUseSkiaMetrics (hasFontEntries hasLayout : Bool) : Bool := if !hasFontEntries then true else !hasLayout

theorem skia_metrics_iff (e l : Bool) : canUseSkiaMetrics e l = false ↔ e = true ∧ l = true := by
  cases e <;> cases l <;> decide

/-- The paint overload: without SVG font entries no layout is attempted. -/
theorem skia_metrics_without_fonts (l : Bool) : canUseSkiaMetrics false l = true := rfl

/-- A child node: `nonSvg` = `NonSvgElement`, `descriptive` = `ISvgDescriptiveElement`. -/
structure Child where
  id : Nat
  nonSvg : Bool
  descriptive : Bool
  deriving DecidableEq, Repr

/-- `GetContentNodes`: the `Nodes` list without foreign elements, or (when empty) the children
    that are neither descriptive nor foreign. -/
def contentNodes (nodes : List Child) (children : List Child) : List Child :=
  if nodes.length < 1 then children.filter (fun c => !c.descriptive && !c.nonSvg)
  else nodes.filter (fun c => !c.nonSvg)

/-- `GetContentNodeList` (copy only when a foreign element must be dropped). -/
def contentNodeList (nodes : List Child) (children : List Child) : List Child :=
  if nodes.length > 0 then (if nodes.any (·.nonSvg) then nodes.filter (fun c => !c.nonSvg) else nodes)
  else if children.length = 0 then []
  else children.filter (fun c => !c.descriptive && !c.nonSvg)

/-- The list and the lazy enumerator agree, so all traversals see the same content. -/
theorem content_node_list_eq (ns cs : List Child) : contentNodeList ns cs = contentNodes ns cs := by
  unfold contentNodeList contentNodes
  by_cases h : ns.length > 0
  · have : ¬ ns.length < 1 := by omega
    simp only [h, ite_true, this, ite_false]
    split
    · rfl
    · rename_i hn
      symm; rw [List.filter_eq_self]; intro c hc
      simp only [List.any_eq_true, not_exists, not_and, Bool.not_eq_true] at hn
      simp [hn c hc]
  · have h0 : ns.length < 1 := by omega
    simp only [h, ite_false, h0, ite_true]
    split
    · rename_i hc; simp [List.length_eq_zero_iff.mp hc]
    · rfl

theorem content_nodes_no_foreign (ns cs : List Child) (c : Child) (h : c ∈ contentNodes ns cs) : c.nonSvg = false := by
  unfold contentNodes at h; split at h <;> simp_all

/-- `IsEmptyAltGlyph`: no text element child and no non-empty character data. -/
def isEmptyAltGlyph (nodes : List (Bool × Bool)) : Bool :=
  nodes.all fun (isTextBase, hasContent) => !isTextBase && !hasContent

theorem empty_alt_glyph_iff (ns : List (Bool × Bool)) :
    isEmptyAltGlyph ns = true ↔ ∀ n ∈ ns, n.1 = false ∧ n.2 = false := by
  simp [isEmptyAltGlyph]

/-- `CanMeasureSequentialTextRunsDirectly`: non-empty, every run horizontal, unadjusted ASCII. -/
def canMeasureDirectly (runs : List (Bool × Bool × Bool)) : Bool :=
  !runs.isEmpty && runs.all fun (vertical, perGlyph, ascii) => !vertical && !perGlyph && ascii

theorem measure_directly_nonempty (rs : List (Bool × Bool × Bool)) (h : canMeasureDirectly rs = true) :
    rs ≠ [] ∧ ∀ r ∈ rs, r.1 = false := by
  simp only [canMeasureDirectly, Bool.and_eq_true, Bool.not_eq_true', List.isEmpty_eq_false_iff,
    List.all_eq_true] at h
  exact ⟨h.1, fun r hr => by have := h.2 r hr; cases r; simp_all⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part16.cs"
  let td := ["property.text-decoration"]
  [ ⟨``linear_path_iff, .impl, s, f, "L21-L48", td, "TryCreateLinearDecorationPath succeeds exactly for a positive advance."⟩,
    ⟨``positioned_corners_quad, .impl, s, f, "L50-L74", td, "TryCreatePositionedDecorationPath emits a closed quad for each drawable line."⟩,
    ⟨``decoration_phases_paints, .impl, s, f, "L76-L98", td, "DrawDecorationPath paints only phases whose paint exists."⟩,
    ⟨``band_positive, .impl, s, f, "L100-L140", td, "TryGetDecorationBand gives a band of positive height for every line kind."⟩,
    ⟨``underline_below_baseline, .impl, s, f, "L100-L140", td, "The default underline position lies below the baseline."⟩,
    ⟨``thickness_pos, .impl, s, f, "L142-L146", td, "GetDecorationThickness is positive (font value or max(1, size/20))."⟩,
    ⟨``skia_metrics_iff, .impl, s, f, "L156-L169", [], "CanUseSkiaTextMetrics fails only when an SVG font lays the text out."⟩,
    ⟨``skia_metrics_without_fonts, .impl, s, f, "L171-L183", [], "CanUseSkiaTextMetrics (paint overload) fails only with an SVG font layout."⟩,
    ⟨``content_nodes_no_foreign, .impl, s, f, "L185-L211", [], "GetContentNodes never yields foreign elements."⟩,
    ⟨``content_node_list_eq, .impl, s, f, "L217-L276", [], "GetContentNodeList equals the GetContentNodes enumeration."⟩,
    ⟨``empty_alt_glyph_iff, .impl, s, f, "L283-L296", ["element.altGlyph"], "IsEmptyAltGlyph: no text child and no character data."⟩,
    ⟨``measure_directly_nonempty, .impl, s, f, "L540-L560", [], "Direct sequential measurement needs at least one horizontal run."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDecorationBands
