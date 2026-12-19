import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part07.cs / Part08.cs / Part09.cs — inline advance and string drawing

  `AdvanceInvisibleTextRun` (SVG 1.1 §10.5: unpainted glyphs still advance the text position:
  the first run takes `x + dx`, the cursor moves by the measured advance), `DrawTextString`
  (the measured advance is used when no glyph was painted), the dispatch of `DrawTextRuns` and
  `AppendTextRunsPath`, `AppendPositionedTextStringPath` (one point and rotation per code
  point), `TryDrawWrappedInlineSizeTextLengthLayout` / `TryDrawFlattenedTextLengthLayout`
  (cursor committed only on success), `GetInlineAdvanceDirection`, `GetLogicalStartTextAlign`,
  `UsesVerticalRightToLeftInlineDirection`, `UsesCssVerticalWritingMode`,
  `GetDefaultDominantBaseline` (`central` for CSS vertical modes) and `GetBaselineShiftVector`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineAdvance

/-- `ApplyInlineAdvance`: horizontal text moves x; vertical text moves y in the inline direction. -/
def applyAdvance (vertical : Bool) (dir : Int) (p : Rat × Rat) (a : Rat) : Rat × Rat :=
  if vertical then (p.1, p.2 + a * dir) else (p.1 + a, p.2)

/-- `AdvanceInvisibleTextRun` (non-positioned branch). -/
def invisibleAdvance (useInitial : Bool) (x dx : Option Rat) (cur : Rat) (advance : Rat) : Rat :=
  let start := (if useInitial then x.getD cur else cur) + (if useInitial then dx.getD 0 else 0)
  start + advance

/-- An invisible run moves the cursor exactly as a painted run with the same advance does. -/
theorem invisible_advance_later (x dx : Option Rat) (c a : Rat) : invisibleAdvance false x dx c a = c + a := by
  simp [invisibleAdvance]; grind

theorem invisible_advance_first (x d c a : Rat) : invisibleAdvance true (some x) (some d) c a = x + d + a := rfl

/-- `DrawTextString`: the painted advance, or the measured one when nothing was painted. -/
def stringAdvance (painted : Bool) (drawn measured : Rat) : Rat := if painted then drawn else measured

theorem string_advance_unpainted (d m : Rat) : stringAdvance false d m = m := rfl

/-- `DrawTextRuns` dispatch order. -/
inductive Run | rotatedShaped | vertical | mixedScript | scaledLength | positioned | svgFont | smallCaps | browser | plain
  deriving DecidableEq, Repr

def drawRunsPath (rot vert mixed scaled positioned svgFont caps browser : Bool) : Run :=
  if rot then .rotatedShaped else if vert then .vertical else if mixed then .mixedScript
  else if scaled then .scaledLength else if positioned then .positioned else if svgFont then .svgFont
  else if caps then .smallCaps else if browser then .browser else .plain

theorem draw_runs_plain : drawRunsPath false false false false false false false false = .plain ∧
    drawRunsPath true true true true true true true true = .rotatedShaped := ⟨rfl, rfl⟩

/-- `AppendTextRunsPath`: a uniform rotation path is built unrotated and then rotated. -/
def appendRunsPath (uniform : Option Rat) (unrotated : Rat) (other : Rat) : Rat :=
  match uniform with | some _ => unrotated | none => other

theorem append_runs_uniform (r u o : Rat) : appendRunsPath (some r) u o = u := rfl

/-- `AppendPositionedTextStringPath`: code point i uses point i and rotation i. -/
def pointRotations (points : List (Rat × Rat)) (rot : List Rat) : List ((Rat × Rat) × Rat) :=
  points.zipIdx.map fun (p, i) => (p, rot.getD i 0)

theorem point_rotations_length (ps : List (Rat × Rat)) (r : List Rat) : (pointRotations ps r).length = ps.length := by
  simp [pointRotations]

/-- `TryDrawWrappedInlineSizeTextLengthLayout` / `TryDrawFlattenedTextLengthLayout`. -/
def commit (layoutEnd : Option (Rat × Rat)) (cur : Rat × Rat) : Rat × Rat := layoutEnd.getD cur

theorem commit_wrapped_failure (c : Rat × Rat) : commit none c = c := rfl

theorem commit_flattened_success (e c : Rat × Rat) : commit (some e) c = e := rfl

/-- `UsesVerticalRightToLeftInlineDirection` / `GetInlineAdvanceDirection` /
    `GetLogicalStartTextAlign`. -/
def verticalRtl (vertical rtl cssVertical : Bool) : Bool := vertical && rtl && cssVertical

def inlineDir (vertical rtl css : Bool) : Int := if verticalRtl vertical rtl css then -1 else 1

def logicalStartRight (vertical rtl css : Bool) : Bool := verticalRtl vertical rtl css

theorem vertical_rtl_requires (v r c : Bool) (h : verticalRtl v r c = true) : v = true ∧ r = true ∧ c = true := by
  simp [verticalRtl] at h; exact ⟨h.1.1, h.1.2, h.2⟩

theorem inline_dir_horizontal (r c : Bool) : inlineDir false r c = 1 := rfl

theorem logical_start_left (r c : Bool) : logicalStartRight false r c = false := rfl

/-- Moving by `a` then `−a` along the inline direction returns to the start. -/
theorem apply_advance_inverse (v : Bool) (d : Int) (p : Rat × Rat) (a : Rat) :
    applyAdvance v d (applyAdvance v d p a) (-a) = p := by
  cases v <;> simp [applyAdvance] <;> ext <;> simp <;> grind

/-- `UsesCssVerticalWritingMode` (trimmed, lower-cased value). -/
def cssVertical (wm : Option String) : Bool := wm == some "vertical-rl" || wm == some "vertical-lr"

theorem css_vertical_legacy : cssVertical (some "tb-rl") = false ∧ cssVertical (some "vertical-lr") = true := by decide

/-- `GetDefaultDominantBaseline`. -/
def defaultBaselineCentral (css : Bool) : Bool := css

theorem default_baseline_legacy : defaultBaselineCentral (cssVertical (some "tb")) = false := by decide

/-- `GetBaselineShiftVector`: perpendicular to the inline direction. -/
def shiftVector (vertical : Bool) (b : Rat) : Rat × Rat := if vertical then (-b, 0) else (0, b)

theorem shift_vector_perpendicular (v : Bool) (b : Rat) (dir : Int) :
    (shiftVector v b).1 * (if v then 0 else 1) + (shiftVector v b).2 * (if v then (dir : Rat) else 0) = 0 := by
  cases v <;> simp [shiftVector] <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let p7 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part07.cs"
  let p8 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part08.cs"
  let p9 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs"
  let wm := ["property.writing-mode"]
  [ ⟨``invisible_advance_later, .impl, s, p7, "L344-L378", ["text.TextLayoutIntroduction"], "Invisible runs advance the cursor like painted runs."⟩,
    ⟨``invisible_advance_first, .impl, s, p7, "L344-L378", ["attribute.x", "attribute.dx"], "The first invisible run takes x + dx."⟩,
    ⟨``commit_wrapped_failure, .impl, s, p8, "L424-L514", ["attribute.textLength"], "A failed wrapped textLength draw keeps the cursor."⟩,
    ⟨``commit_flattened_success, .impl, s, p8, "L516-L593", ["attribute.textLength"], "A flattened textLength draw moves the cursor to the layout end."⟩,
    ⟨``string_advance_unpainted, .impl, s, p9, "L93-L155", ["text.TextLayoutIntroduction"], "Unpainted strings use the measured advance."⟩,
    ⟨``append_runs_uniform, .impl, s, p9, "L184-L308", ["attribute.rotate"], "Uniformly rotated runs reuse the unrotated path advance."⟩,
    ⟨``point_rotations_length, .impl, s, p9, "L310-L347", ["attribute.rotate"], "Each positioned code point gets one point and rotation."⟩,
    ⟨``draw_runs_plain, .impl, s, p9, "L349-L509", [], "DrawTextRuns tries the special layouts before the plain run."⟩,
    ⟨``inline_dir_horizontal, .impl, s, p9, "L521-L524", wm, "Horizontal text advances forwards."⟩,
    ⟨``logical_start_left, .impl, s, p9, "L526-L531", wm, "Horizontal text starts left."⟩,
    ⟨``vertical_rtl_requires, .impl, s, p9, "L533-L544", wm ++ ["property.direction"], "Reversed vertical inline direction needs CSS vertical rtl text."⟩,
    ⟨``css_vertical_legacy, .impl, s, p9, "L546-L552", wm, "Only CSS vertical-rl/lr values are CSS vertical modes."⟩,
    ⟨``default_baseline_legacy, .impl, s, p9, "L554-L557", ["property.dominant-baseline"], "Legacy vertical modes keep the alphabetic baseline."⟩,
    ⟨``shift_vector_perpendicular, .impl, s, p9, "L578-L584", ["property.baseline-shift"], "The baseline shift is perpendicular to the inline direction."⟩,
    ⟨``apply_advance_inverse, .impl, s, p9, "L559-L570", wm, "Inline advances are invertible."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineAdvance
