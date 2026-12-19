import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs — text measurement and per-character positions

  SVG 1.1 §10.4: the n-th character takes the n-th `x`/`y` value; characters past the list
  continue from the current text position, then `dx`/`dy` apply. Modelled:
  `TryCreatePositionedCodepointPoints`, `CreatePositionedCodepointPlacements`,
  `MeasurePositionedCodepoints` (metrics box for empty glyph bounds), the bounds dispatch of
  `MeasureTextStringBounds` (uniform rotation, vertical, aligned, SVG font, small caps, fallback,
  metrics box), `MeasurePositionedTextStringBounds`, `MeasureTextPath` (result kinds),
  `MeasureTextRef`, `TryMeasureWrappedInlineSizeTextLengthLayout`,
  `TryMeasureFlattenedTextLengthLayout`, `GetPositionsX/Y/DX/DY`, `ResolveTextUnitValue`
  (em/ex relative to the font), `ResolveTextXHeight`, `GetLastCodepointStart`,
  `CreateAsciiCodepointStrings`, `CountLowSurrogates` and `GetPositionedRotations`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextMeasurement

/-- `TryCreatePositionedCodepointPoints`: per character, absolute value if listed, else the
    running position, plus the relative value if listed; then advance. -/
def points (xs dxs advs : List Rat) : Nat → Rat → List Rat
  | 0, _ => []
  | n + 1, cur =>
    let i := advs.length - (n + 1)
    let p := (xs[i]?.getD cur) + dxs[i]?.getD 0
    p :: points xs dxs advs n (p + advs.getD i 0)

/-- With fewer `x` values than characters the later characters follow the text flow. -/
theorem points_vector : points [10] [0, 5] [4, 4, 4] 3 0 = [10, 19, 23] := by decide +kernel

theorem points_length (xs dxs advs : List Rat) (n : Nat) (c : Rat) : (points xs dxs advs n c).length = n := by
  induction n generalizing c with
  | zero => rfl
  | succ n ih => simp [points, ih]

/-- Per-glyph positioning is only used for lists longer than one value. -/
def perGlyph (nx ny ndx ndy : Nat) (empty : Bool) : Bool := !empty && (nx > 1 || ny > 1 || ndx > 1 || ndy > 1)

theorem per_glyph_single_values : perGlyph 1 1 1 1 false = false ∧ perGlyph 2 0 0 0 false = true := by decide

/-- `CreatePositionedCodepointPlacements`: one placement per point (empty when either is empty). -/
def placements (points : List Rat) (cps : List String) : List (Rat × String) :=
  if points.isEmpty || cps.isEmpty then [] else points.zipIdx.map fun (p, i) => (p, cps.getD i "")

theorem placements_length (ps : List Rat) (cs : List String) (h : cs ≠ []) : (placements ps cs).length = ps.length := by
  cases ps with
  | nil => simp [placements]
  | cons p ps => cases cs with
    | nil => exact absurd rfl h
    | cons c cs => simp [placements]

/-- `MeasurePositionedCodepoints`: empty glyph bounds fall back to the metrics box. -/
def glyphBox (empty : Bool) (x y adv asc desc : Rat) (b : Rat × Rat × Rat × Rat) : Rat × Rat × Rat × Rat :=
  if empty then (x, y + asc, x + adv, y + desc) else (x + b.1, y + b.2.1, x + b.2.2.1, y + b.2.2.2)

theorem glyph_box_metrics (x y a s d : Rat) (b : Rat × Rat × Rat × Rat) :
    (glyphBox true x y a s d b).2.2.1 - (glyphBox true x y a s d b).1 = a := by simp [glyphBox]; grind

/-- The source order of `MeasureTextStringBounds`. -/
inductive Src | uniformRotation | vertical | aligned | svgFont | smallCaps | fallback | metrics
  deriving DecidableEq, Repr

def boundsSource (uniform vertical aligned svgFont smallCaps fallback : Bool) : Src :=
  if uniform then .uniformRotation else if vertical then .vertical else if aligned then .aligned
  else if svgFont then .svgFont else if smallCaps then .smallCaps else if fallback then .fallback else .metrics

theorem bounds_source_metrics : boundsSource false false false false false false = .metrics ∧
    boundsSource true true true true true true = .uniformRotation := ⟨rfl, rfl⟩

/-- The aligned start used by the SVG-font and fallback branches. -/
def startX (anchor adv : Rat) (align : Nat) : Rat := if align = 1 then anchor - adv / 2 else if align = 2 then anchor - adv else anchor

theorem start_x_end (a v : Rat) : startX a v 2 + v = a ∧ startX a v 0 = a := by simp [startX]; grind

/-- `MeasurePositionedTextStringBounds`: the advance is the last measured glyph's. -/
def lastAdvance (as : List Rat) : Rat := as.getLast?.getD 0

theorem last_advance_vector : lastAdvance [3, 7] = 7 ∧ lastAdvance [] = 0 := by decide

/-- `MeasureTextPath`: recursion → not rendered, missing geometry, no runs, else rendered when a
    layout exists. -/
inductive Res | notRendered | rendered | missingGeometry
  deriving DecidableEq, Repr

def textPathResult (recursive geometry runs layout : Bool) : Res :=
  if recursive then .notRendered else if !geometry then .missingGeometry else if !runs then .notRendered
  else if layout then .rendered else .notRendered

theorem text_path_missing (r l : Bool) : textPathResult false false r l = .missingGeometry := rfl

/-- `MeasureTextRef`: references are measured only when enabled, non-recursive and resolved. -/
def measureRef (enabled recursive resolved : Bool) : Bool := enabled && !recursive && resolved

theorem measure_ref_recursive (e r : Bool) : measureRef e true r = false := by simp [measureRef]

/-- `TryMeasureWrappedInlineSizeTextLengthLayout` / `TryMeasureFlattenedTextLengthLayout`: the
    cursor moves to the layout end only on success. -/
def commit (layout : Option (Rat × Rat)) (cur : Rat × Rat) : Rat × Rat := layout.getD cur

theorem commit_failure (c : Rat × Rat) : commit none c = c := rfl

/-- The flattened layout ends after the anchored run: `ApplyTextAnchor(x) + total`. -/
def flattenedEnd (alignedStart total : Rat) : Rat := alignedStart + total

theorem flattened_end_start (s t : Rat) : flattenedEnd s t - t = s := by simp [flattenedEnd]; grind

/-- `GetPositionsX/Y/DX/DY`: one resolved value per list entry. -/
def positions (resolve : Rat → Rat) (vs : List Rat) : List Rat := vs.map resolve

theorem positions_x_length (f : Rat → Rat) (vs : List Rat) : (positions f vs).length = vs.length := by simp [positions]

theorem positions_y_identity (vs : List Rat) : positions id vs = vs := by simp [positions]

theorem positions_dx_append (f : Rat → Rat) (a b : List Rat) : positions f (a ++ b) = positions f a ++ positions f b := by
  simp [positions]

theorem positions_dy_empty (f : Rat → Rat) : positions f [] = [] := rfl

/-- `ResolveTextUnitValue`. -/
inductive U | em | ex | other
  deriving DecidableEq, Repr

def unitValue (u : U) (v fontSize xHeight device : Rat) : Rat :=
  match u with | .em => fontSize * v | .ex => xHeight * v | .other => device

theorem unit_value_em (f x d : Rat) : unitValue .em 2 f x d = f * 2 := rfl

/-- `ResolveTextXHeight`: the rendered "x" height, else `max 0 (size/2 + min 0 (ascent/10))`. -/
def xHeight (rendered : Option Rat) (size ascent : Rat) : Rat :=
  match rendered with | some h => max 0 h | none => max 0 (size * (1/2) + min 0 (ascent * (1/10)))

theorem x_height_nonneg (r : Option Rat) (s a : Rat) : 0 ≤ xHeight r s a := by
  unfold xHeight; split <;> grind

/-- `GetLastCodepointStart`: two code units back after a low surrogate. -/
def lastStart (units : List Bool) : Int := (units.length : Int) - (if units.getLast? = some true then 2 else 1)

theorem last_start_pair : lastStart [false, true] = 0 ∧ lastStart [false, false] = 1 := by decide

/-- `CreateAsciiCodepointStrings`: 128 one-character strings. -/
def asciiStrings : List Nat := List.range 128

theorem ascii_strings_count : asciiStrings.length = 128 ∧ asciiStrings[65]? = some 65 := by
  simp [asciiStrings]

/-- `CountLowSurrogates`. -/
def lowSurrogates (us : List Nat) : Nat := (us.filter fun u => 0xDC00 ≤ u && u ≤ 0xDFFF).length

theorem low_surrogates_le (us : List Nat) : lowSurrogates us ≤ us.length := List.length_filter_le _ _

/-- `GetPositionedRotations`: own `rotate`, else the nearest ancestor's, expanded; none for no
    code points. -/
def positionedRotations (count : Nat) (chain : List (Option (List Rat))) (expand : List Rat → List Rat) : Option (List Rat) :=
  if count = 0 then none else ((chain.find? Option.isSome).bind id).map expand

theorem positioned_rotations_empty (c : List (Option (List Rat))) (e : List Rat → List Rat) :
    positionedRotations 0 c e = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs"
  let pos := ["attribute.x", "attribute.dx"]
  [ ⟨``commit_failure, .impl, s, f, "L21-L63", ["attribute.textLength"], "Failed wrapped textLength measurement keeps the cursor."⟩,
    ⟨``flattened_end_start, .impl, s, f, "L65-L88", ["attribute.textLength"], "Flattened textLength measurement ends after the anchored run."⟩,
    ⟨``text_path_missing, .impl, s, f, "L90-L152", ["element.textPath"], "Missing text-path geometry is reported."⟩,
    ⟨``measure_ref_recursive, .impl, s, f, "L154-L180", ["element.tref"], "Recursive tref references are not measured."⟩,
    ⟨``bounds_source_metrics, .impl, s, f, "L182-L253", [], "MeasureTextStringBounds falls back to the metrics box."⟩,
    ⟨``last_advance_vector, .impl, s, f, "L255-L292", [], "Positioned string bounds report the last glyph advance."⟩,
    ⟨``positions_x_length, .impl, s, f, "L306-L312", ["attribute.x"], "GetPositionsX resolves every x value."⟩,
    ⟨``positions_y_identity, .impl, s, f, "L314-L320", ["attribute.y"], "GetPositionsY keeps the value order."⟩,
    ⟨``positions_dx_append, .impl, s, f, "L322-L328", ["attribute.dx"], "GetPositionsDX maps each dx value."⟩,
    ⟨``positions_dy_empty, .impl, s, f, "L330-L336", ["attribute.dy"], "Without dy values no offsets are produced."⟩,
    ⟨``unit_value_em, .impl, s, f, "L338-L351", ["property.font-size"], "em positions are relative to the font size."⟩,
    ⟨``x_height_nonneg, .impl, s, f, "L360-L373", [], "The x-height is non-negative."⟩,
    ⟨``points_vector, .impl, s, f, "L375-L455", pos ++ ["text.TextLayoutIntroduction"], "Characters past the x list continue from the current position."⟩,
    ⟨``placements_length, .impl, s, f, "L457-L477", pos, "One placement per positioned point."⟩,
    ⟨``glyph_box_metrics, .impl, s, f, "L479-L501", [], "Empty glyphs use the metrics box."⟩,
    ⟨``last_start_pair, .impl, s, f, "L508-L511", ["text.CharactersAndGlyphs"], "The last code point start steps over a surrogate pair."⟩,
    ⟨``ascii_strings_count, .impl, s, f, "L537-L546", [], "The ASCII string table has 128 entries."⟩,
    ⟨``low_surrogates_le, .impl, s, f, "L548-L560", [], "There are at most as many low surrogates as code units."⟩,
    ⟨``positioned_rotations_empty, .impl, s, f, "L562-L584", ["attribute.rotate"], "Empty text has no rotations."⟩,
    ⟨``per_glyph_single_values, .impl, s, f, "L375-L455", pos, "Single position values do not need per-glyph positioning."⟩,
    ⟨``points_length, .impl, s, f, "L375-L455", pos, "One point per code point."⟩,
    ⟨``start_x_end, .impl, s, f, "L182-L253", ["property.text-anchor"], "End-anchored text ends at the anchor."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextMeasurement
