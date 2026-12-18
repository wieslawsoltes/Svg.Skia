import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part45.cs — baselines, SVG font faces, cull rects

  SVG 1.1 §10.9.2: `baseline-shift: sub|super|<percentage>|<length>` (positive values raise the
  text, i.e. move it to smaller y); `dominant-baseline` inherits through text ancestors.
  Modelled: `ResolveInheritedDominantBaseline`, `GetBaselineShift`, `TryParseBaselineShift`
  (percentages of the font size, 12 when unset), `TryGetSvgFontFaceBaselineOffset`
  (`coordinate · size / units-per-em`), `FindMatchingSvgFontFace`, `NormalizeFontFamilyName`,
  `EnsureUsableFontMetrics` (ascent −0.8·size, descent 0.2·size when the font reports none),
  `HasFeatures` (conditional processing, with ignore flags), `AppendRawTextContent` (cycle guard),
  `AppendPathCommands`, `CreateLocalCullRect` (outward rounding) and `CreateTextLocalCullRect`
  (1px padding). Unit conversion is an input.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerBaselineMetrics

inductive Baseline | inherit | auto | alphabetic | middle | central | hanging | other
  deriving DecidableEq, Repr

/-- `ResolveInheritedDominantBaseline`: the nearest text ancestor with a non-`inherit` value;
    `auto` resolves to that ancestor's default. `ancestors` = (value, default) nearest first. -/
def inheritedBaseline (ancestors : List (Baseline × Baseline)) (own : Baseline) : Baseline :=
  match ancestors.find? (·.1 ≠ .inherit) with
  | some (b, d) => if b = .auto then d else b
  | none => own

theorem inherited_baseline_skips_inherit (rest : List (Baseline × Baseline)) (d own : Baseline) :
    inheritedBaseline ((.inherit, d) :: rest) own = inheritedBaseline rest own := by
  simp [inheritedBaseline]

theorem inherited_baseline_auto (d own : Baseline) (rest : List (Baseline × Baseline)) :
    inheritedBaseline ((.auto, d) :: rest) own = d := by
  simp [inheritedBaseline]

/-- `GetBaselineShift` (`ex` = one ex, `parsed` = the parsed length shift). -/
inductive Shift | blank | baseline | sub | super | value (parsed : Option Rat)
  deriving DecidableEq, Repr

def baselineShift (ex : Rat) : Shift → Rat
  | .blank | .baseline => 0
  | .sub => ex
  | .super => -ex
  | .value (some v) => -v
  | .value none => 0

/-- `sub` lowers and `super` raises by the same amount; a positive length raises the text. -/
theorem baseline_shift_signs (ex v : Rat) :
    baselineShift ex .sub = -(baselineShift ex .super) ∧ baselineShift ex (.value (some v)) = -v ∧
    baselineShift ex .baseline = 0 := by
  simp [baselineShift]

/-- `TryParseBaselineShift` for percentages. -/
def percentShift (fontSize : Option Rat) (pct : Rat) : Rat := fontSize.getD 12 * pct / 100

theorem percent_shift_vectors (s : Rat) : percentShift (some s) 100 = s ∧ percentShift none 50 = 6 := by
  constructor
  · simp only [percentShift, Option.getD_some]; grind
  · decide +kernel

/-- `TryGetSvgFontFaceBaselineOffset`. -/
def faceOffset (unitsPerEm size coordinate : Rat) (hasFace : Bool) : Option Rat :=
  if !hasFace || unitsPerEm ≤ 0 || size ≤ 0 then none else some (coordinate * size / unitsPerEm)

/-- Font-unit baseline coordinates scale linearly with the font size. -/
theorem face_offset_scales (u s c : Rat) (hu : 0 < u) (hs : 0 < s) :
    faceOffset u (2 * s) c true = (faceOffset u s c true).map (2 * ·) := by
  have h1 : ¬ u ≤ 0 := by grind
  have h2 : ¬ s ≤ 0 := by grind
  have h3 : ¬ 2 * s ≤ 0 := by grind
  simp [faceOffset, h1, h2, h3]; grind

theorem face_offset_guard (u c : Rat) (b : Bool) : faceOffset u 0 c b = none := by
  simp [faceOffset]

/-- `NormalizeFontFamilyName`: the first family, unquoted. -/
def stripQ (t : List Char) : List Char :=
  match t with
  | q :: rest@(_ :: _) => if (q = '"' ∨ q = '\'') ∧ rest.getLast? = some q then rest.dropLast else t
  | _ => t

def normalizeFamily (fam : List Char) : List Char :=
  stripQ ((fam.splitOn ',').headD [] |>.dropWhile Char.isWhitespace |>.reverse |>.dropWhile Char.isWhitespace |>.reverse)

theorem normalize_family_vectors : normalizeFamily "'My Font', serif".toList = "My Font".toList ∧
    normalizeFamily "Arial".toList = "Arial".toList := by decide

/-- `FindMatchingSvgFontFace`: the first face whose normalised family matches. -/
def findFace (family : List Char) (faces : List (Nat × List Char)) : Option Nat :=
  (faces.find? (fun f => normalizeFamily f.2 == family)).map Prod.fst

theorem find_face_first (fam : List Char) (a b : Nat) (n : List Char) (h : normalizeFamily n = fam) :
    findFace fam [(a, n), (b, n)] = some a := by simp [findFace, h]

/-- `EnsureUsableFontMetrics`: `(ascent, descent)`. -/
def usableMetrics (ascent descent top bottom size : Rat) : Rat × Rat :=
  if ascent ≠ 0 ∨ descent ≠ 0 ∨ top ≠ 0 ∨ bottom ≠ 0 then (ascent, descent) else (-size * (4/5), size * (1/5))

theorem usable_metrics_fallback (s : Rat) (hs : 0 < s) :
    (usableMetrics 0 0 0 0 s).1 < 0 ∧ 0 < (usableMetrics 0 0 0 0 s).2 ∧
    (usableMetrics 0 0 0 0 s).2 - (usableMetrics 0 0 0 0 s).1 = s := by
  simp only [usableMetrics, ne_eq, not_true_eq_false, or_self, ite_false]
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- `HasFeatures`: each test passes or is ignored. -/
def hasFeatures (ignF f ignE e ignL l : Bool) : Bool := (ignF || f) && (ignE || e) && (ignL || l)

theorem has_features_ignored (f e l : Bool) : hasFeatures true f true e true l = true ∧
    hasFeatures false false true true true true = false := by cases f <;> cases e <;> cases l <;> decide

/-- `AppendRawTextContent` over a node tree with a visited set (cycle guard). -/
inductive Node | text (s : String) | elem (id : Nat) (children : List Node)

def rawText (visited : List Nat) : Nat → Node → String
  | 0, _ => ""
  | _, .text s => s
  | fuel + 1, .elem id cs =>
    if id ∈ visited then "" else String.join (cs.map (rawText (id :: visited) fuel))

theorem raw_text_cycle (v : List Nat) (fuel id : Nat) (cs : List Node) (h : id ∈ v) :
    rawText v (fuel + 1) (.elem id cs) = "" := by simp [rawText, h]

/-- `AppendPathCommands`: every source command is appended once, in order. -/
def appendCommands {C : Type} (target : Option (List C)) (source : Option (List C)) : Option (List C) :=
  match target, source with
  | some t, some s => some (t ++ s)
  | t, _ => t

theorem append_commands_len {C : Type} (t s : List C) :
    (appendCommands (some t) (some s)).map List.length = some (t.length + s.length) := by simp [appendCommands]

/-- `CreateLocalCullRect`: outward rounding of a non-empty rect. -/
def cull (l t r b : Rat) : Option (Int × Int × Int × Int) :=
  if r - l ≤ 0 ∨ b - t ≤ 0 then none else some (l.floor, t.floor, r.ceil, b.ceil)

theorem cull_contains (l t r b : Rat) (c : Int × Int × Int × Int) (h : cull l t r b = some c) :
    (c.1 : Rat) ≤ l ∧ (c.2.1 : Rat) ≤ t ∧ r ≤ c.2.2.1 ∧ b ≤ c.2.2.2 := by
  unfold cull at h; split at h
  · simp at h
  · simp only [Option.some.injEq] at h; subst h
    exact ⟨Rat.floor_le l, Rat.floor_le t, Rat.le_ceil, Rat.le_ceil⟩

/-- `CreateTextLocalCullRect`: 1px padding before rounding. -/
def textCull (l t r b : Rat) (empty : Bool) : Option (Int × Int × Int × Int) :=
  if empty then none else cull (l - 1) (t - 1) (r + 1) (b + 1)

theorem text_cull_padding (l t r b : Rat) (c : Int × Int × Int × Int) (h : textCull l t r b false = some c) :
    (c.1 : Rat) ≤ l - 1 ∧ r + 1 ≤ c.2.2.1 := by
  simp only [textCull, Bool.false_eq_true, ite_false] at h
  have := cull_contains _ _ _ _ c h; exact ⟨this.1, this.2.2.1⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part45.cs"
  [ ⟨``inherited_baseline_skips_inherit, .impl, s, f, "L91-L108", ["property.dominant-baseline"], "dominant-baseline: inherit defers to the next text ancestor."⟩,
    ⟨``inherited_baseline_auto, .impl, s, f, "L91-L108", ["property.dominant-baseline"], "An inherited auto resolves to the ancestor's default baseline."⟩,
    ⟨``raw_text_cycle, .impl, s, f, "L174-L195", ["element.tref"], "AppendRawTextContent stops at reference cycles."⟩,
    ⟨``face_offset_scales, .impl, s, f, "L197-L233", ["property.dominant-baseline", "element.font-face"], "SVG font baseline offsets scale with the font size."⟩,
    ⟨``face_offset_guard, .impl, s, f, "L197-L233", ["element.font-face"], "No SVG font baseline offset for a zero font size."⟩,
    ⟨``find_face_first, .impl, s, f, "L235-L258", ["element.font-face"], "FindMatchingSvgFontFace returns the first matching face."⟩,
    ⟨``normalize_family_vectors, .impl, s, f, "L260-L276", ["property.font-family"], "NormalizeFontFamilyName takes the first family, unquoted."⟩,
    ⟨``usable_metrics_fallback, .impl, s, f, "L278-L289", [], "Missing font metrics fall back to ascent −0.8em, descent 0.2em."⟩,
    ⟨``baseline_shift_signs, .impl, s, f, "L291-L307", ["property.baseline-shift"], "sub lowers, super raises, positive lengths raise."⟩,
    ⟨``percent_shift_vectors, .impl, s, f, "L309-L341", ["property.baseline-shift"], "Percentage baseline shifts use the font size (12 when unset)."⟩,
    ⟨``has_features_ignored, .impl, s, f, "L343-L349", ["attribute.requiredFeatures"], "Conditional processing passes ignored tests."⟩,
    ⟨``append_commands_len, .impl, s, f, "L351-L362", [], "AppendPathCommands appends every source command."⟩,
    ⟨``cull_contains, .impl, s, f, "L364-L376", [], "CreateLocalCullRect rounds outward."⟩,
    ⟨``text_cull_padding, .impl, s, f, "L378-L394", [], "Text cull rects are padded by 1px before rounding."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerBaselineMetrics
