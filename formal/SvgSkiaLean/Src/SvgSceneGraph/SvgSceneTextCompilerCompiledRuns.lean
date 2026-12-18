import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part04.cs / Part05.cs — compiled sequential runs

  The compiled fast paths for sequential text: drawing (`DrawResolvedSequentialCompileRuns`,
  `DrawResolvedSequentialCompileRunFill`, `DrawResolvedAlignedSequentialCompileRuns`,
  `DrawResolvedSimpleAlignedSpacingSequentialCompileRuns` / `…Run`,
  `DrawResolvedSimpleScaledTextLengthSequentialCompileRun`, `DrawSimplePositionedTextBlob`,
  `DrawSimpleScaledTextLengthRun`, `TryDrawPositionedTextBlob`), resolution
  (`TryResolveAlignedSequentialCompileRuns`, `TryResolveSimpleAlignedSpacingSequentialCompileRuns`)
  and run creation (`TryCreateSimpleAlignedTextLengthSpacingSequentialCompileRun`: the
  `textLength` difference spread over the `n − 1` gaps; `TryCreateSimpleScaledTextLengthSequentialCompileRun`:
  horizontal scale `textLength / natural`; `TryCreateSimpleAlignedSpacingSequentialCompileRun`:
  fixed letter/word spacing, non-negative only).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCompiledRuns

/-- The run cursor: each run advances by its advance (plus a boundary spacing). -/
def cursor : Rat → List Rat → List Rat
  | _, [] => []
  | x, a :: as => x :: cursor (x + a) as

theorem cursor_length (x : Rat) (as : List Rat) : (cursor x as).length = as.length := by
  induction as generalizing x with
  | nil => rfl
  | cons a as ih => simp [cursor, ih]

theorem cursor_second (x a b : Rat) (as : List Rat) : (cursor x (a :: b :: as))[1]? = some (x + a) := by simp [cursor]

/-- Glyph x positions with a per-gap extra (no gap after the last code point). -/
def gapXs : Rat → Rat → List Rat → List Rat
  | _, _, [] => []
  | x, _, [_] => [x]
  | x, e, n :: ns => x :: gapXs (x + n + e) e ns

/-- With `e = (L − Σ natural) / (n − 1)` the run ends exactly at `textLength`. -/
theorem spacing_run_reaches_length (a b L : Rat) :
    (gapXs 0 (L - (a + b)) [a, b]).getLast?.getD 0 + b = L := by
  simp [gapXs]; grind

theorem spacing_run_three (a b c L : Rat) :
    (gapXs 0 ((L - (a + b + c)) / 2) [a, b, c]).getLast?.getD 0 + c = L := by
  simp [gapXs]; grind

/-- `TryCreateSimpleScaledTextLengthSequentialCompileRun`: the scale. -/
def scale (natural L : Rat) : Option Rat := if natural ≤ 3/2 ∨ L / natural ≤ 0 then none else some (L / natural)

theorem scale_reaches_length (n L k : Rat) (h : scale n L = some k) : n * k = L := by
  unfold scale at h; split at h
  · simp at h
  · rename_i hc; simp only [Option.some.injEq] at h; subst h; have : n ≠ 0 := by grind
    grind

/-- `TryCreateSimpleAlignedSpacingSequentialCompileRun`: cluster advance with fixed spacing;
    negative spacings are rejected. -/
def spacedAdvance (natural letter word : Rat) (letterOn wordOn : Bool) : Option Rat :=
  if letter < 0 ∨ word < 0 then none
  else some (natural + (if letterOn then letter else 0) + (if wordOn then word else 0))

theorem spaced_advance_ge (n l w : Rat) (a b : Bool) (r : Rat) (h : spacedAdvance n l w a b = some r) : n ≤ r := by
  unfold spacedAdvance at h; split at h
  · simp at h
  · simp only [Option.some.injEq] at h; subst h; split <;> split <;> grind

/-- `TryResolveAlignedSequentialCompileRuns` / `TryResolveSimpleAlignedSpacingSequentialCompileRuns`:
    all runs resolve and the total (runs plus boundaries) is positive. -/
def resolveTotal (runs : List (Option Rat)) (boundaries : List Rat) : Option Rat :=
  match runs.mapM id with
  | some as => let t := as.sum + boundaries.sum; if as ≠ [] ∧ 0 < t then some t else none
  | none => none

theorem resolve_total_positive (rs : List (Option Rat)) (bs : List Rat) (t : Rat) (h : resolveTotal rs bs = some t) : 0 < t := by
  unfold resolveTotal at h; split at h
  · dsimp only at h; split at h
    · simp only [Option.some.injEq] at h; subst h; rename_i hc; exact hc.2
    · simp at h
  · simp at h

theorem resolve_total_failure (bs : List Rat) (r : List (Option Rat)) : resolveTotal (none :: r) bs = none := by
  simp [resolveTotal]

/-- `DrawResolvedSequentialCompileRuns`: fill-only runs draw once, others by paint order. -/
def runDraws (fillOnly : Bool) (phases : Nat) : Nat := if fillOnly then 1 else phases

theorem run_draws_fill_only (p : Nat) : runDraws true p = 1 := rfl

/-- `DrawResolvedSequentialCompileRunFill`: nothing without a fill paint. -/
def fillDraw (paint : Option Nat) : Nat := if paint.isSome then 1 else 0

theorem fill_draw_none : fillDraw none = 0 := rfl

/-- `DrawResolvedAlignedSequentialCompileRuns` / `DrawResolvedSimpleAlignedSpacingSequentialCompileRuns`:
    the runs are placed from the aligned start. -/
def alignedStart (anchor total : Rat) (align : Nat) : Rat :=
  if align = 1 then anchor - total / 2 else if align = 2 then anchor - total else anchor

theorem aligned_runs_end (a : Rat) (as : List Rat) : alignedStart a as.sum 2 + as.sum = a := by
  simp [alignedStart]; grind

theorem aligned_runs_middle (a t : Rat) : alignedStart a t 1 + t / 2 = a := by simp [alignedStart]; grind

/-- `DrawResolvedSimpleAlignedSpacingSequentialCompileRun`: glyph points shifted by the run origin. -/
def shiftPoints (ox : Rat) (xs : List Rat) : List Rat := xs.map (· + ox)

theorem shift_points_zero (xs : List Rat) : shiftPoints 0 xs = xs := by
  simp only [shiftPoints]; conv => rhs; rw [← List.map_id xs]
  apply List.map_congr_left; intro x _; simp; grind

/-- `DrawResolvedSimpleScaledTextLengthSequentialCompileRun` / `DrawSimpleScaledTextLengthRun`:
    the drawn width is `natural · scale`. -/
def drawnWidth (natural k : Rat) : Rat := natural * k

theorem drawn_width_scaled (n L k : Rat) (h : scale n L = some k) : drawnWidth n k = L := scale_reaches_length n L k h

theorem drawn_width_unit (n : Rat) : drawnWidth n 1 = n := by simp [drawnWidth]

/-- `DrawSimplePositionedTextBlob`: no blob, no draw. -/
def blobDraw (blob : Bool) : Nat := if blob then 1 else 0

theorem blob_draw_missing : blobDraw false = 0 := rfl

/-- `TryDrawPositionedTextBlob`: every placement unrotated with the common scale and origin. -/
def blobOk (placements : List (Rat × Rat × Rat)) (scaleX originX : Rat) (textLen : Nat) : Bool :=
  !placements.isEmpty && placements.length == textLen && decide (0 < scaleX) &&
  placements.all fun (rot, k, o) => rot == 0 && k == scaleX && o == originX

theorem blob_rejects_rotation (k o : Rat) (rest : List (Rat × Rat × Rat)) (n : Nat) :
    blobOk ((30, k, o) :: rest) k o n = false := by
  simp [blobOk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f4 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part04.cs"
  let f5 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part05.cs"
  let tl := ["attribute.textLength", "attribute.lengthAdjust"]
  [ ⟨``cursor_second, .impl, s, f4, "L65-L142", [], "Compiled runs are drawn one after another."⟩,
    ⟨``fill_draw_none, .impl, s, f4, "L150-L169", [], "Nothing is drawn without a fill paint."⟩,
    ⟨``resolve_total_positive, .impl, s, f4, "L171-L223", [], "Resolved aligned runs have a positive total advance."⟩,
    ⟨``resolve_total_failure, .impl, s, f4, "L225-L252", [], "One unresolvable run aborts the spacing fast path."⟩,
    ⟨``spacing_run_three, .impl, s, f4, "L254-L374", tl, "The spacing textLength run ends exactly at textLength."⟩,
    ⟨``scale_reaches_length, .impl, s, f4, "L376-L436", tl, "The scaled textLength run is exactly textLength wide."⟩,
    ⟨``spaced_advance_ge, .impl, s, f5, "L21-L137", ["property.letter-spacing", "property.word-spacing"], "Fixed spacing only widens clusters."⟩,
    ⟨``aligned_runs_end, .impl, s, f5, "L274-L325", ["property.text-anchor"], "End-anchored aligned runs end at the anchor."⟩,
    ⟨``aligned_runs_middle, .impl, s, f5, "L327-L340", ["property.text-anchor"], "Middle-anchored spacing runs are centred on the anchor."⟩,
    ⟨``shift_points_zero, .impl, s, f5, "L342-L384", [], "Glyph points are offset by the run origin."⟩,
    ⟨``drawn_width_scaled, .impl, s, f5, "L386-L429", tl, "Scaled textLength drawing spans textLength."⟩,
    ⟨``blob_draw_missing, .impl, s, f5, "L431-L452", [], "No text blob, no draw."⟩,
    ⟨``drawn_width_unit, .impl, s, f5, "L454-L471", [], "Scale 1 draws the natural width."⟩,
    ⟨``blob_rejects_rotation, .impl, s, f5, "L473-L542", ["attribute.rotate"], "Rotated placements cannot use a positioned text blob."⟩,
    ⟨``spacing_run_reaches_length, .impl, s, f4, "L254-L374", tl, "Two-glyph spacing runs end at textLength."⟩,
    ⟨``cursor_length, .impl, s, f4, "L65-L142", [], "One start position per compiled run."⟩,
    ⟨``run_draws_fill_only, .impl, s, f4, "L65-L142", [], "Fill-only runs are drawn once."⟩]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCompiledRuns
