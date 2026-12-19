import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrapSegments

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part17.cs / Part18.cs / Part20.cs — inline-size flows

  Part17: `TryMeasureInlineSizeTextPathFragment`, `TryMeasureInlineSizeTextPathFlowRun`,
  `TryCreateInlineSizeTextPathFlowLayout`.
  Part18: `CreateWrappedInlineSizeTextPathFlowLines`, `TryApplyRootTextLengthToInlineSizeTextPathFlow`
  (proportional targets, the last adjustable run takes the remainder),
  `TryCollectInlineSizeTextPathFlowSegments` with its local `Visit` and `AppendTextPieces`.
  Part20: `TryCreateWrappedInlineSizeTextLayout`, `TryCreateWrappedInlineSizeTextLengthLayout`,
  `TryCreateWrappedTextLengthLineRuns`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineSizeFlows

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrapSegments (Ev build forced newlines build_forced)

/-- `TryMeasureInlineSizeTextPathFragment`: the flow layout is tried before a single fragment. -/
inductive Measure where
  | flow
  | fragment
  deriving DecidableEq

def measureFragment (flowOk fragmentOk rendered : Bool) : Option Measure :=
  if flowOk then some .flow else if fragmentOk && rendered then some .fragment else none

theorem measure_flow_first (f r : Bool) : measureFragment true f r = some .flow := rfl

theorem measure_not_rendered (f : Bool) : measureFragment false f false = none := by
  cases f <;> rfl

/-- `TryMeasureInlineSizeTextPathFlowRun`: run bounds are unioned into the measured bounds. -/
def union (a b : Rat × Rat) : Rat × Rat := (min a.1 b.1, max a.2 b.2)

theorem union_contains (a b : Rat × Rat) : (union a b).1 ≤ b.1 ∧ b.2 ≤ (union a b).2 := by
  unfold union
  constructor
  · rw [Rat.min_def]; split <;> grind
  · rw [Rat.max_def]; split <;> grind

/-- `TryCreateInlineSizeTextPathFlowLayout`: lines with no area or no runs are skipped; the final
    position is the end of the last kept line. -/
abbrev Line := Rat × Nat × Rat × Rat

def kept (ls : List Line) : List Line := ls.filter fun (size, runs, _, _) => decide (0 < size) && runs > 0

def flowFinal (ls : List Line) : Option Rat := (kept ls).getLast?.map fun (_, _, start, adv) => start + adv

theorem flow_final_empty_area (st adv : Rat) (n : Nat) : flowFinal [(0, n, st, adv)] = none := by
  simp [flowFinal, kept]

theorem flow_final_single (size st adv : Rat) (n : Nat) (h : 0 < size) (hn : 0 < n) :
    flowFinal [(size, n, st, adv)] = some (st + adv) := by
  simp [flowFinal, kept, h, hn]

/-- `CreateWrappedInlineSizeTextPathFlowLines`: whitespace detection ignores invalid run indexes. -/
def runIsWhitespace (runs : List (Bool × Bool)) (i : Int) : Bool :=
  if 0 ≤ i ∧ i < runs.length then
    match runs[i.toNat]? with
    | some (isText, ws) => isText && ws
    | none => false
  else false

theorem run_whitespace_negative (rs : List (Bool × Bool)) : runIsWhitespace rs (-1) = false := by
  simp [runIsWhitespace]

/-- `TryApplyRootTextLengthToInlineSizeTextPathFlow`: proportional targets with the remainder on
    the last adjustable run. -/
def dist (len total : Rat) : Rat → List Rat → List Rat
  | _, [] => []
  | acc, [_] => [max 0 (len - acc)]
  | acc, a :: b :: rest => len * (a / total) :: dist len total (acc + len * (a / total)) (b :: rest)

theorem dist_reaches (len total : Rat) (xs : List Rat) (h : xs ≠ []) : ∀ acc : Rat, len - acc ≤ (dist len total acc xs).sum := by
  induction xs with
  | nil => exact absurd rfl h
  | cons a rest ih =>
    intro acc
    cases rest with
    | nil => simp only [dist, List.sum_cons, List.sum_nil]; rw [Rat.max_def]; split <;> grind
    | cons b rest' =>
      have := ih (by simp) (acc + len * (a / total))
      simp only [dist, List.sum_cons] at this ⊢
      grind

theorem dist_length (len total : Rat) (xs : List Rat) : ∀ acc : Rat, (dist len total acc xs).length = xs.length := by
  induction xs with
  | nil => intro; rfl
  | cons a rest ih =>
    intro acc
    cases rest with
    | nil => rfl
    | cons b rest' =>
      have := ih (acc + len * (a / total))
      simp only [dist, List.length_cons] at this ⊢
      omega

/-- `TryCollectInlineSizeTextPathFlowSegments`: runs and segments are both required. -/
def collectOk (visited : Bool) (runs segments : Nat) : Bool := visited && runs > 0 && segments > 0

theorem collect_needs_segments (v : Bool) (r : Nat) : collectOk v r 0 = false := by simp [collectOk]

/-- `Visit`: positioned, textLength, vertical or right-to-left spans and `tref` stop the flow. -/
inductive Node where
  | text
  | textPath
  | span (barrier : Bool)
  | tref

def visit : List Node → Bool
  | [] => true
  | .tref :: _ => false
  | .span true :: _ => false
  | _ :: ns => visit ns

theorem visit_barrier_span (pre ns : List Node) (h : ∀ n ∈ pre, n = .text) : visit (pre ++ .span true :: ns) = false := by
  induction pre with
  | nil => rfl
  | cons n pre ih =>
    have hn := h n (by simp)
    subst hn
    exact ih (fun m hm => h m (by simp [hm]))

/-- `AppendTextPieces` uses the same segment builder: one forced segment per newline. -/
theorem text_pieces_forced (es : List Ev) : forced (build es [] none) = newlines es := by
  have := build_forced es [] none
  simp [forced] at this ⊢
  omega

/-- `TryCreateWrappedInlineSizeTextLayout`: right-to-left lines end at the line end; a line
    overflows beyond the tolerance. -/
def drawX (rtl : Bool) (start size rendered : Rat) : Rat := if rtl then start + size - rendered else start

theorem draw_x_rtl_end (st sz r : Rat) : drawX true st sz r + r = st + sz := by simp [drawX]; grind

def overflows (advance size : Rat) : Bool := decide (size + 3 / 2 < advance)

theorem fits_exactly (s : Rat) : overflows s s = false := by simp [overflows]; grind

/-- `TryCreateWrappedInlineSizeTextLengthLayout`: wrapping needs at least two lines; glyph scaling
    divides the target by the natural line length. -/
def textLengthLines (lines : Nat) : Bool := lines > 1

theorem text_length_single_line : textLengthLines 1 = false := rfl

def lineScale (scaleGlyphs : Bool) (target natural : Rat) : Rat :=
  if scaleGlyphs && decide (0 < natural) then target / natural else 1

theorem line_scale_reaches (t n : Rat) (h : 0 < n) : n * lineScale true t n = t := by
  have : n ≠ 0 := by grind
  simp [lineScale, h]; grind

/-- `TryCreateWrappedTextLengthLineRuns`: invalid cluster advances do not move the pen. -/
def clusterStep (scaleGlyphs : Bool) (natural scale spacing : Rat) : Rat :=
  let a := if scaleGlyphs then natural * scale else natural + spacing
  if 0 < a then a else 0

theorem cluster_step_nonneg (g : Bool) (n s p : Rat) : 0 ≤ clusterStep g n s p := by
  unfold clusterStep; dsimp only; split <;> grind

theorem cluster_step_scaled (n s p : Rat) (h : 0 < n * s) : clusterStep true n s p = n * s := by
  simp [clusterStep, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f7 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part17.cs"
  let f8 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part18.cs"
  let f0 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part20.cs"
  let tp := ["element.textPath"]
  let tl := ["attribute.textLength"]
  [ ⟨``measure_flow_first, .impl, s, f7, "L210-L238", tp, "The text path flow layout is measured first."⟩,
    ⟨``measure_not_rendered, .impl, s, f7, "L210-L238", tp, "Unrendered fragments are not measured."⟩,
    ⟨``union_contains, .impl, s, f7, "L396-L442", tp, "Measured bounds contain every flow run."⟩,
    ⟨``flow_final_empty_area, .impl, s, f7, "L471-L571", tp, "Lines without area are skipped."⟩,
    ⟨``flow_final_single, .impl, s, f7, "L471-L571", tp, "The flow ends after the last kept line."⟩,
    ⟨``run_whitespace_negative, .impl, s, f8, "L21-L110", ["text.WhiteSpace"], "Invalid run indexes are not whitespace."⟩,
    ⟨``dist_reaches, .impl, s, f8, "L183-L272", tl, "Root textLength targets reach the specified length."⟩,
    ⟨``dist_length, .impl, s, f8, "L183-L272", tl, "One target per adjustable run."⟩,
    ⟨``collect_needs_segments, .impl, s, f8, "L274-L550", tp, "Flows need segments."⟩,
    ⟨``visit_barrier_span, .impl, s, f8, "L309-L414", ["attribute.x"], "Positioned spans stop the text path flow."⟩,
    ⟨``text_pieces_forced, .impl, s, f8, "L455-L549", ["text.WhiteSpace"], "Each newline forces one line break segment."⟩,
    ⟨``draw_x_rtl_end, .impl, s, f0, "L21-L117", ["property.direction"], "Right-to-left lines end at the line end."⟩,
    ⟨``fits_exactly, .impl, s, f0, "L21-L117", [], "Lines that fit do not overflow."⟩,
    ⟨``text_length_single_line, .impl, s, f0, "L119-L273", tl, "Single lines use the unwrapped textLength layout."⟩,
    ⟨``line_scale_reaches, .impl, s, f0, "L119-L273", tl ++ ["attribute.lengthAdjust"], "Line glyph scaling reaches the line target."⟩,
    ⟨``cluster_step_nonneg, .impl, s, f0, "L458-L569", tl, "Wrapped textLength cluster steps never move backwards."⟩,
    ⟨``cluster_step_scaled, .impl, s, f0, "L458-L569", ["attribute.lengthAdjust"], "Scaled clusters advance by the scaled natural advance."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineSizeFlows
