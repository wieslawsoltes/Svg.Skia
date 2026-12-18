import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part12.cs / Part26.cs — text paths, references, line metrics

  Part12: `CreateRenderedTextLocalBoundsCacheKey`, `TrimRenderedTextLocalBoundsCacheIfNeeded`,
  `HasLinearDecorations` (unrotated glyphs on one baseline), `DrawTextPath` / `AppendTextPathClip`
  (conditional processing, recursion and geometry checks), `DrawTextRef` / `AppendTextRefClip`
  (`tref` only when enabled, non-recursive and resolved) and `MeasureTextBase` (baseline shift
  removed again). Part26: `GetLastTextRunStyle` (both overloads), `GetInlineSizeLineAdvance`
  (maximum over the runs, 12 by default), `ResolveInlineSizeLineAdvance` (`normal` =
  `max(descent − ascent, 1.2·size)`), `TryResolveLineHeight` (number, percentage, length),
  `TakeTextByAdvance` (prefix within the budget plus 1.5), `CreateInlineSizeClipRect`,
  `TryDrawShapedSequentialTextRuns`, `TryCreateBrowserShapedGlyphRun`,
  `TryCreateBrowserBidiShapedGlyphRun`, `TryCreateMixedScriptSpacingRunLayout` and
  `MeasureCodepointSpacingAdvance`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineMetrics

/-- `CreateRenderedTextLocalBoundsCacheKey` (loader, text, size, typeface family). -/
def boundsKey (loader : Nat) (text : String) (size : Rat) (family : Option String) : Nat × String × Rat × Option String :=
  (loader, text, size, family)

theorem bounds_key_text (l : Nat) (a b : String) (s : Rat) (f : Option String) (h : a ≠ b) :
    boundsKey l a s f ≠ boundsKey l b s f := by simp [boundsKey, h]

def trim {E : Type} (c : List E) (limit : Nat) : List E := if c.length > limit then [] else c

theorem trim_bounds_cache {E : Type} (c : List E) (n : Nat) : (trim c n).length ≤ n := by
  unfold trim; split
  · simp
  · omega

/-- `HasLinearDecorations`. -/
def linearDecorations (ps : List (Rat × Rat)) : Bool :=
  match ps with
  | [] => false
  | (_, y0) :: _ => ps.all fun (rot, y) => rot == 0 && y == y0

theorem linear_decorations_rotated (y : Rat) (rest : List (Rat × Rat)) : linearDecorations ((5, y) :: rest) = false := by
  simp [linearDecorations]

/-- `DrawTextPath` / `AppendTextPathClip` results. -/
inductive Res | notRendered | rendered | missingGeometry
  deriving DecidableEq, Repr

def drawTextPath (features canDraw recursive geometry runs layout : Bool) : Res :=
  if !features || !canDraw || recursive then .notRendered else if !geometry then .missingGeometry
  else if !runs then .notRendered else if layout then .rendered else .notRendered

theorem draw_text_path_conditional (c r g n l : Bool) : drawTextPath false c r g n l = .notRendered := rfl

theorem append_clip_missing (n l : Bool) : drawTextPath true true false false n l = .missingGeometry := rfl

/-- `DrawTextRef` / `AppendTextRefClip`. -/
def refDraw (enabled features recursive resolved : Bool) : Bool := enabled && features && !recursive && resolved

theorem ref_draw_disabled (f r s : Bool) : refDraw false f r s = false := rfl

theorem ref_clip_recursive (e f s : Bool) : refDraw e f true s = false := by simp [refDraw]

/-- `MeasureTextBase`: the baseline shift moves the subtree only. -/
def unshift (shift : Rat) (body : Rat → Rat) (cur : Rat) : Rat := body (cur + shift) - shift

theorem measure_base_unshift (s d c : Rat) : unshift s (· + d) c = c + d := by simp [unshift]; grind

/-- `GetLastTextRunStyle`: the last run with text, else the first run. -/
def lastStyle (runs : List (Nat × Bool)) (first : Nat) : Nat := ((runs.reverse.find? (·.2)).map Prod.fst).getD first

theorem last_style_skips_empty (a b : Nat) : lastStyle [(a, true), (b, false)] a = a ∧ lastStyle [(a, false), (b, true)] a = b := by
  simp [lastStyle]

theorem last_style_inline (a : Nat) : lastStyle [(a, false)] a = a := by simp [lastStyle]

/-- `ResolveInlineSizeLineAdvance`. -/
def lineAdvance (ascent descent size : Rat) (lineHeight : Option Rat) : Rat :=
  match lineHeight with
  | some h => if 0 < h then h else max (descent - ascent) (size * (6/5))
  | none => max (descent - ascent) (size * (6/5))

theorem line_advance_normal (a d s : Rat) : s * (6/5) ≤ lineAdvance a d s none := by simp [lineAdvance]; grind

/-- `GetInlineSizeLineAdvance`: the largest run line advance, 12 when none is positive. -/
def maxLineAdvance (as : List Rat) : Rat := let m := as.foldl max 0; if 0 < m then m else 12

theorem max_line_advance_default : maxLineAdvance [] = 12 := by decide +kernel

theorem max_line_advance_prepared (as : List Rat) : 0 < maxLineAdvance as := by
  unfold maxLineAdvance; dsimp only; split
  · assumption
  · decide +kernel

/-- `TryResolveLineHeight`: a bare number multiplies the font size; a percentage of the font size. -/
inductive LH | normal | number (k : Rat) | percent (p : Rat) | length (v : Rat)
  deriving DecidableEq, Repr

def lineHeight (size : Rat) : LH → Option Rat
  | .normal => none
  | .number k => some (size * k)
  | .percent p => some (size * p / 100)
  | .length v => some v

theorem line_height_equivalent (s : Rat) : lineHeight s (LH.number (3/2)) = lineHeight s (LH.percent 150) := by
  simp [lineHeight]; grind

/-- `TakeTextByAdvance`: the prefix fitting `max + 1.5`. -/
def take (budget : Rat) : Rat → List Rat → Rat
  | acc, [] => acc
  | acc, a :: as => if budget + 3/2 < acc + a then acc else take budget (acc + a) as

theorem take_within_budget (b : Rat) (as : List Rat) : ∀ acc, acc ≤ b + 3/2 → take b acc as ≤ b + 3/2 := by
  induction as with
  | nil => intro acc h; exact h
  | cons a as ih =>
    intro acc h
    simp only [take]; split
    · exact h
    · exact ih _ (by grind)

/-- `CreateInlineSizeClipRect`: the cross-axis extent of the runs' metrics, the inline extent of
    the area; empty when inverted. -/
def clipRect (tops bottoms : List Rat) (inlineStart inlineSize : Rat) : Option (Rat × Rat × Rat × Rat) :=
  match tops, bottoms with
  | t :: ts, b :: bs =>
    let top := ts.foldl min t
    let bot := bs.foldl max b
    if bot ≤ top then none else some (inlineStart, top, inlineStart + inlineSize, bot)
  | _, _ => none

theorem clip_rect_inline (t b s w : Rat) (h : t < b) : clipRect [t] [b] s w = some (s, t, s + w, b) := by
  have : ¬ b ≤ t := by grind
  simp [clipRect, this]

/-- `TryCreateBrowserShapedGlyphRun`: cursive or emoji text without spacing; mixed-direction
    cursive text is refused; a positive advance is required. -/
def browserShaped (empty cursive emoji spacing mixed : Bool) (glyphs : Nat) (advance : Rat) : Bool :=
  !(empty || (!cursive && !emoji) || spacing) && !(cursive && mixed) && glyphs ≠ 0 && decide (0 < advance)

theorem browser_shaped_latin (s m : Bool) (g : Nat) (a : Rat) : browserShaped false false false s m g a = false := by
  simp [browserShaped]

/-- `TryCreateBrowserBidiShapedGlyphRun`: needs a positive advance too. -/
theorem browser_bidi_zero_advance (e c j s m : Bool) (g : Nat) : browserShaped e c j s m g 0 = false := by
  simp [browserShaped]

/-- `TryDrawShapedSequentialTextRuns`: draw only when the runs could be shaped together. -/
def shapedSequential (canShape shaped : Bool) : Bool := canShape && shaped

theorem shaped_sequential_needs_shape (s : Bool) : shapedSequential false s = false := rfl

/-- `TryCreateMixedScriptSpacingRunLayout`: total advance = sum of segment advances. -/
def mixedTotal (segs : List Rat) : Rat := segs.foldl (· + ·) 0

theorem mixed_total_pair (a b : Rat) : mixedTotal [a, b] = a + b := by simp [mixedTotal]; grind

/-- `MeasureCodepointSpacingAdvance`: spacing after every code point except the last, unless
    trailing spacing is requested. -/
def spacingAdvance (naturals spacings : List Rat) (trailing : Bool) : Rat :=
  (naturals.zip spacings).zipIdx.foldl (fun acc ((n, sp), i) => acc + n + (if i + 1 < naturals.length || trailing then sp else 0)) 0

theorem spacing_advance_trailing : spacingAdvance [10] [2] false = 10 ∧ spacingAdvance [10] [2] true = 12 := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let p12 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part12.cs"
  let p26 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part26.cs"
  [ ⟨``bounds_key_text, .impl, s, p12, "L21-L41", [], "Rendered-bounds cache keys distinguish texts."⟩,
    ⟨``trim_bounds_cache, .perf, s, p12, "L62-L68", [], "The rendered-bounds cache is cleared past its limit."⟩,
    ⟨``linear_decorations_rotated, .impl, s, p12, "L70-L87", ["property.text-decoration"], "Rotated glyphs need positioned decorations."⟩,
    ⟨``draw_text_path_conditional, .impl, s, p12, "L89-L145", ["element.textPath", "attribute.requiredFeatures"], "Conditionally excluded textPaths are not rendered."⟩,
    ⟨``append_clip_missing, .impl, s, p12, "L147-L208", ["element.textPath"], "Missing text-path geometry is reported for clips."⟩,
    ⟨``ref_draw_disabled, .impl, s, p12, "L210-L242", ["element.tref"], "tref is not drawn when references are disabled."⟩,
    ⟨``ref_clip_recursive, .impl, s, p12, "L244-L271", ["element.tref"], "Recursive tref references add no clip."⟩,
    ⟨``measure_base_unshift, .impl, s, p12, "L273-L338", ["property.baseline-shift"], "MeasureTextBase removes its baseline shift."⟩,
    ⟨``last_style_skips_empty, .impl, s, p26, "L21-L32", [], "The marker style is the last run with text."⟩,
    ⟨``last_style_inline, .impl, s, p26, "L34-L45", [], "Without text the first run's style is used."⟩,
    ⟨``max_line_advance_prepared, .impl, s, p26, "L55-L71", [], "Inline-size line advances are positive."⟩,
    ⟨``line_advance_normal, .impl, s, p26, "L73-L88", [], "line-height: normal is at least 1.2 em."⟩,
    ⟨``line_height_equivalent, .impl, s, p26, "L90-L124", [], "line-height 1.5 equals 150%."⟩,
    ⟨``take_within_budget, .impl, s, p26, "L126-L156", [], "TakeTextByAdvance keeps within the budget plus 1.5."⟩,
    ⟨``clip_rect_inline, .impl, s, p26, "L158-L234", [], "The inline-size clip spans the area along the inline axis."⟩,
    ⟨``shaped_sequential_needs_shape, .impl, s, p26, "L257-L331", [], "Shaped sequential drawing needs compatible runs."⟩,
    ⟨``browser_shaped_latin, .impl, s, p26, "L333-L370", [], "Plain Latin text is not browser-shaped."⟩,
    ⟨``browser_bidi_zero_advance, .impl, s, p26, "L372-L432", ["property.direction"], "Browser bidi runs need a positive advance."⟩,
    ⟨``mixed_total_pair, .impl, s, p26, "L434-L543", ["property.letter-spacing"], "Mixed-script layouts sum their segments."⟩,
    ⟨``spacing_advance_trailing, .impl, s, p26, "L550-L585", ["property.letter-spacing"], "Trailing spacing is only added on request."⟩,
    ⟨``max_line_advance_default, .impl, s, p26, "L55-L71", [], "Without runs the line advance is 12."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineMetrics
