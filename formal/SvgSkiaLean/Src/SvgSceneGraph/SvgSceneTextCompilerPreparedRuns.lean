import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.cs / Benchmarks.cs — prepared runs and benchmarks

  `CurrentSvgPreparedTextEngine.TryPrepareSequentialText` (run advance plus boundary spacing,
  total = sum), `TryPrepareFlatTextRun`, both `TryPrepareSequentialTextRuns`,
  `MeasureLineStatsCached`, `CanPrepareSequentialTextRuns` / `CanPrepareSequentialTextRun`, and
  the benchmark entry points (`TryBenchmarkAlignedCodepointPlacements`,
  `CreateTextPathCodepointPlacementBenchmarkInput`, `BenchmarkResolveTextPathGeometry`,
  `TryBenchmarkTextPathCodepointPlacements`, `BenchmarkTextPathMidpointLookup`,
  `BenchmarkTextPathPlacementEmission`, `BuildTextPathBenchmarkPlacementPlan` with its
  `textLength` adjustment). Measurements and path lookups are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPreparedRuns

/-- `TryPrepareSequentialText`: per run `(advance + boundary)`, total = sum. -/
def prepare (runs : List (Rat × Rat)) : Option (List Rat × Rat) :=
  if runs.isEmpty then none else some (runs.map (fun r => r.1 + r.2), (runs.map (fun r => r.1 + r.2)).sum)

theorem prepare_total (rs : List (Rat × Rat)) (ps : List Rat) (t : Rat) (h : prepare rs = some (ps, t)) :
    t = ps.sum ∧ ps.length = rs.length := by
  unfold prepare at h; split at h
  · simp at h
  · simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨rfl, rfl⟩ := h; simp

/-- `TryPrepareFlatTextRun`: the engine result is passed through. -/
def flatRun {P : Type} (engine : Option P) : Bool × Option P := (engine.isSome, engine)

theorem flat_run_failure {P : Type} : flatRun (none : Option P) = (false, none) := rfl

/-- `CanPrepareSequentialTextRun`. -/
def canPrepareRun (vertical ownLength ignore skia : Bool) : Bool :=
  if vertical || (!ignore && ownLength) then false else skia

theorem can_prepare_run_vertical (o i s : Bool) : canPrepareRun true o i s = false := by simp [canPrepareRun]

/-- `CanPrepareSequentialTextRuns`. -/
def canPrepareRuns (rs : List Bool) : Bool := !rs.isEmpty && rs.all id

theorem can_prepare_runs_iff (rs : List Bool) : canPrepareRuns rs = true ↔ rs ≠ [] ∧ false ∉ rs := by
  cases rs with
  | nil => simp [canPrepareRuns]
  | cons a as => cases a <;> simp [canPrepareRuns]

/-- `TryPrepareSequentialTextRuns(runs, …)`: eligibility, engine success, one prepared run per run. -/
def prepareRuns (eligible : Bool) (engine : Option (List Rat × Rat)) (count : Nat) : Option (List Rat × Rat) :=
  if !eligible then none else match engine with
    | some p => if p.1.length = count then some p else none
    | none => none

theorem prepare_runs_count (e : Bool) (g : Option (List Rat × Rat)) (n : Nat) (p : List Rat × Rat)
    (h : prepareRuns e g n = some p) : p.1.length = n := by
  unfold prepareRuns at h; split at h
  · simp at h
  · split at h
    · split at h
      · simp only [Option.some.injEq] at h; subst h; assumption
      · simp at h
    · simp at h

/-- `TryPrepareSequentialTextRuns(textBase, …)`: container barriers or collection failure abort. -/
def prepareFromText (barriers : Bool) (collected : Option Nat) (prepare : Nat → Option Rat) : Option Rat :=
  if barriers then none else collected.bind prepare

theorem prepare_from_text_barrier (c : Option Nat) (p : Nat → Option Rat) : prepareFromText true c p = none := rfl

/-- `MeasureLineStatsCached`: the cache is consulted only with a key; otherwise measure. -/
def lineStats (emptyText : Bool) (key : Option Nat) (cache : Nat → Option Rat) (measure : Rat) : Rat :=
  if emptyText then measure else match key with
    | none => measure
    | some k => (cache k).getD measure

theorem line_stats_transparent (k : Option Nat) (c : Nat → Option Rat) (m : Rat) (h : ∀ x, c x = none ∨ c x = some m) :
    lineStats false k c m = m := by
  unfold lineStats; cases k with
  | none => rfl
  | some x => rcases h x with h | h <;> simp [h]

/-- `TryBenchmarkAlignedCodepointPlacements` / `TryBenchmarkTextPathCodepointPlacements`: the
    placement count is 0 on failure. -/
def benchCount (placements : Option Nat) : Bool × Nat := (placements.isSome, placements.getD 0)

theorem bench_count_failure : benchCount none = (false, 0) := rfl

theorem bench_count_success (n : Nat) : benchCount (some n) = (true, n) := rfl

/-- `BenchmarkResolveTextPathGeometry`: sample count, 0 without geometry. -/
def benchGeometry (samples : Option Nat) : Nat := samples.getD 0

theorem bench_geometry_missing : benchGeometry none = 0 := rfl

/-- `CreateTextPathCodepointPlacementBenchmarkInput`: every midpoint must resolve. -/
def resolveAll (lookup : Rat → Option (Rat × Rat)) (mids : List Rat) : Option (List (Rat × Rat)) :=
  mids.mapM lookup

theorem resolve_all_length (lookup : Rat → Option (Rat × Rat)) (ms : List Rat) (ps : List (Rat × Rat))
    (h : resolveAll lookup ms = some ps) : ps.length = ms.length := by
  unfold resolveAll at h
  induction ms generalizing ps with
  | nil => simp at h; simp [← h]
  | cons m ms ih =>
    simp only [List.mapM_cons] at h
    cases hm : lookup m with
    | none => simp [hm] at h
    | some p =>
      cases hr : ms.mapM lookup with
      | none => simp [hm, hr] at h
      | some rest => simp [hm, hr] at h; subst h; simp [ih rest hr]

/-- `BenchmarkTextPathMidpointLookup`: failed lookups contribute nothing to the checksum. -/
def midpointChecksum (lookups : List (Option Rat)) : Rat := (lookups.map (·.getD 0)).sum

theorem midpoint_checksum_skips (ls : List (Option Rat)) : midpointChecksum (none :: ls) = midpointChecksum ls := by
  simp [midpointChecksum] <;> grind

/-- `BenchmarkTextPathPlacementEmission`: the glyph origin is half an advance before the midpoint
    along the baseline direction (vertical offset 0). -/
def emit (raw dir : Rat × Rat) (v adv : Rat) : Rat × Rat :=
  (raw.1 + (-dir.2) * v - dir.1 * adv * (1/2), raw.2 + dir.1 * v - dir.2 * adv * (1/2))

theorem emit_centered (raw dir : Rat × Rat) (adv : Rat) :
    (emit raw dir 0 adv).1 + dir.1 * adv / 2 = raw.1 ∧ (emit raw dir 0 adv).2 + dir.2 * adv / 2 = raw.2 := by
  simp only [emit]; constructor <;> grind

/-- `BuildTextPathBenchmarkPlacementPlan`: `lengthAdjust="spacing"` distributes the difference
    over the `n − 1` gaps, `spacingAndGlyphs` scales; both reach the specified length. -/
def planAdjust (spacing : Bool) (n : Nat) (natural target : Rat) : Rat × Rat :=
  if spacing ∧ 1 < n then ((target - natural) / (n - 1 : Nat), 1)
  else if 0 < natural then (0, target / natural) else (0, 1)

theorem plan_adjust_spacing (n : Nat) (nat t : Rat) (h : 1 < n) :
    nat + ((n - 1 : Nat) : Rat) * (planAdjust true n nat t).1 = t := by
  simp only [planAdjust, h, and_self, ite_true]
  have : ((n - 1 : Nat) : Rat) ≠ 0 := by
    have : n - 1 ≠ 0 := by omega
    exact_mod_cast this
  grind

theorem plan_adjust_scale (n : Nat) (nat t : Rat) (h : 0 < nat) : nat * (planAdjust false n nat t).2 = t := by
  simp only [planAdjust, Bool.false_eq_true, false_and, ite_false, h, ite_true]
  have : nat ≠ 0 := by grind
  grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let p := "src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.cs"
  let b := "src/Svg.SceneGraph/SvgSceneTextCompiler.Benchmarks.cs"
  [ ⟨``prepare_total, .impl, s, p, "L310-L335", [], "Prepared sequential text totals the run advances."⟩,
    ⟨``flat_run_failure, .impl, s, p, "L387-L402", [], "TryPrepareFlatTextRun passes through the engine result."⟩,
    ⟨``prepare_from_text_barrier, .impl, s, p, "L404-L420", [], "Container barriers prevent prepared sequential text."⟩,
    ⟨``prepare_runs_count, .impl, s, p, "L422-L438", [], "Prepared runs match the source runs one to one."⟩,
    ⟨``line_stats_transparent, .impl, s, p, "L449-L476", [], "The line-stats cache is transparent."⟩,
    ⟨``can_prepare_runs_iff, .impl, s, p, "L478-L497", [], "All runs must be preparable, and there must be one."⟩,
    ⟨``can_prepare_run_vertical, .impl, s, p, "L499-L512", ["property.writing-mode"], "Vertical runs are not prepared."⟩,
    ⟨``bench_count_failure, .impl, s, b, "L126-L146", [], "Failed aligned benchmarks report no placements."⟩,
    ⟨``resolve_all_length, .impl, s, b, "L148-L203", ["element.textPath"], "Benchmark input resolves one point per midpoint."⟩,
    ⟨``bench_geometry_missing, .impl, s, b, "L205-L210", [], "Missing text-path geometry has no samples."⟩,
    ⟨``bench_count_success, .impl, s, b, "L212-L236", [], "Text-path benchmarks report the placement count."⟩,
    ⟨``midpoint_checksum_skips, .impl, s, b, "L238-L254", [], "Failed midpoint lookups are skipped."⟩,
    ⟨``emit_centered, .impl, s, b, "L256-L293", ["text.TextpathLayoutRules"], "Glyphs are centred on their path midpoint."⟩,
    ⟨``plan_adjust_spacing, .impl, s, b, "L295-L456", ["attribute.textLength", "attribute.lengthAdjust"], "Spacing adjustment reaches the specified textLength."⟩,
    ⟨``plan_adjust_scale, .impl, s, b, "L295-L456", ["attribute.lengthAdjust"], "spacingAndGlyphs scaling reaches the specified textLength."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPreparedRuns
