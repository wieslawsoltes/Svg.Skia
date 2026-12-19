import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPlanner*.cs — code points, clusters and resolved runs

  `.cs`: `Create`, `CreateVisualRunsForLine`, `CreateLineScopedVisualRuns`.
  Part01: `CreateCodepoints` (UTF-16 offsets accumulate over the input runs), `CreateClusters` /
  `CreateCluster` (clusters partition the code points; mixed-run clusters get source run -1),
  `CreateResolvedRuns`, `CreateBidiSpans` (style runs that override the paragraph's bidi), and
  `GetRunClusters` (a cluster is assigned to at most one visual run).
  Part02: `MergeAdjacentCompatibleRuns`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerRuns

/-- `Create`: no input runs give an empty plan. -/
def create (runs : List String) : Option String := if runs.isEmpty then none else some (String.join runs)

theorem create_empty : create [] = none := rfl

theorem create_text (r : String) (rs : List String) : create (r :: rs) = some (String.join (r :: rs)) := rfl

/-- `CreateCodepoints`: code point start offsets over the concatenated runs. -/
def starts : Nat → List Nat → List Nat
  | _, [] => []
  | o, l :: ls => o :: starts (o + l) ls

theorem starts_length (ls : List Nat) : ∀ o, (starts o ls).length = ls.length := by
  induction ls with
  | nil => intro; rfl
  | cons l ls ih => intro o; simp [starts, ih]

theorem starts_vector : starts 0 [1, 2, 1] = [0, 1, 3] := rfl

/-- `CreateClusters`: boundaries split the code points into consecutive clusters. -/
def clusters : List Bool → Nat → List Nat
  | [], k => [k]
  | b :: bs, k => if b then k :: clusters bs 1 else clusters bs (k + 1)

theorem clusters_partition (bs : List Bool) : ∀ k, (clusters bs k).sum = bs.length + k := by
  induction bs with
  | nil => intro; simp [clusters]
  | cons b bs ih => intro k; cases b <;> simp [clusters, ih] <;> omega

theorem clusters_vector : clusters [false, true] 1 = [2, 1] := rfl

/-- `CreateCluster`: a cluster spanning several source runs has source run -1. -/
def sourceRun (runs : List Int) : Int :=
  match runs with
  | [] => -1
  | r :: rs => if rs.all (· == r) then r else -1

theorem source_run_mixed : sourceRun [0, 1] = -1 := rfl

theorem source_run_same (r : Int) : sourceRun [r, r] = r := by simp [sourceRun]

/-- `CreateBidiSpans`: a style run becomes a span when it is not `normal` and differs from the
    paragraph's bidi mode or direction. -/
def isSpan (normal : Bool) (bidiDiffers dirDiffers : Bool) : Bool := !normal && (bidiDiffers || dirDiffers)

theorem span_normal (a b : Bool) : isSpan true a b = false := rfl

theorem span_override : isSpan false false true = true := rfl

/-- `GetRunClusters`: clusters overlapping the run; with visual assignment each cluster once. -/
def runClusters (run : Nat × Nat) (cs : List (Nat × Nat × Nat)) (assigned : Option (List Nat)) : List Nat :=
  let overlapping := cs.filter fun (_, s, l) => decide (s < run.1 + run.2) && decide (run.1 < s + l)
  match assigned with
  | none => overlapping.map (·.1)
  | some a => (overlapping.map (·.1)).filter (· ∉ a)

theorem run_clusters_assigned (r : Nat × Nat) (cs : List (Nat × Nat × Nat)) (a : List Nat) (x : Nat)
    (hx : x ∈ runClusters r cs (some a)) : x ∉ a := by
  simp [runClusters] at hx; exact hx.2

theorem run_clusters_vector : runClusters (1, 2) [(0, 0, 1), (1, 1, 1), (2, 2, 2)] none = [1, 2] := by decide

/-- `CreateResolvedRuns`: logical order sorts the bidi runs by start; runs without clusters are
    dropped. -/
def insertByStart (r : Nat × Nat) : List (Nat × Nat) → List (Nat × Nat)
  | [] => [r]
  | x :: xs => if r.1 ≤ x.1 then r :: x :: xs else x :: insertByStart r xs

def sortByStart (rs : List (Nat × Nat)) : List (Nat × Nat) := rs.foldr insertByStart []

def resolvedRuns (visual : Bool) (runs : List (Nat × Nat)) (clusterCount : Nat × Nat → Nat) : List (Nat × Nat) :=
  let ordered := if visual then runs else sortByStart runs
  ordered.filter fun r => clusterCount r > 0

theorem resolved_runs_drop_empty : resolvedRuns true [(0, 1), (1, 0)] (fun r => r.2) = [(0, 1)] := by decide

theorem resolved_runs_logical : resolvedRuns false [(3, 1), (0, 3)] (fun _ => 1) = [(0, 3), (3, 1)] := by decide

/-- `CreateVisualRunsForLine`: empty lines or plans give no runs. -/
def lineRuns {R : Type} (length : Nat) (logical : List R) (resolved : List R) : List R :=
  if length = 0 || logical.isEmpty then [] else resolved

theorem line_runs_empty_line {R : Type} (l r : List R) : lineRuns 0 l r = [] := rfl

/-- `CreateLineScopedVisualRuns`: indexes are rebased onto the line. -/
def rebase (lineStart firstCluster : Nat) (run : Nat × Nat × Nat) : Nat × Nat × Nat :=
  (run.1, firstCluster + run.2.1, lineStart + run.2.2)

theorem rebase_vector : (List.range 2).zip ([(0, 0), (2, 3)].map fun r => rebase 10 4 (0, r.1, r.2)) =
    [(0, (0, 4, 10)), (1, (0, 6, 13))] := rfl

/-- `MergeAdjacentCompatibleRuns`: same direction and level, logically contiguous. -/
def merge : List (Bool × Nat × Nat × Nat) → List (Bool × Nat × Nat × Nat)
  | a :: b :: rest =>
    if a.1 = b.1 ∧ a.2.1 = b.2.1 ∧ a.2.2.1 + a.2.2.2 = b.2.2.1 then
      merge ((a.1, a.2.1, a.2.2.1, a.2.2.2 + b.2.2.2) :: rest)
    else a :: merge (b :: rest)
  | rs => rs
termination_by rs => rs.length

theorem merge_contiguous : merge [(false, 0, 0, 2), (false, 0, 2, 3), (true, 1, 5, 1)] = [(false, 0, 0, 5), (true, 1, 5, 1)] := by
  simp [merge]

theorem merge_single (r : Bool × Nat × Nat × Nat) : merge [r] = [r] := by simp [merge]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPlanner"
  let f := "src/Svg.SceneGraph/SvgTextLayoutPlanner.cs"
  let f1 := "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs"
  let f2 := "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part02.cs"
  let bidi := ["text.RelationshipWithBiDirectionality"]
  [ ⟨``create_empty, .impl, s, f, "L161-L201", [], "No input runs give an empty plan."⟩,
    ⟨``create_text, .impl, s, f, "L161-L201", [], "The plan text concatenates the runs."⟩,
    ⟨``line_runs_empty_line, .impl, s, f, "L203-L246", bidi, "Empty lines have no visual runs."⟩,
    ⟨``rebase_vector, .impl, s, f, "L248-L297", bidi, "Line runs are rebased onto the line."⟩,
    ⟨``starts_length, .impl, s, f1, "L306-L337", ["text.CharactersAndGlyphs"], "One start offset per code point."⟩,
    ⟨``starts_vector, .impl, s, f1, "L306-L337", ["text.CharactersAndGlyphs"], "Start offsets accumulate code unit lengths."⟩,
    ⟨``clusters_partition, .impl, s, f1, "L339-L365", ["text.CharactersAndGlyphs"], "Clusters partition the code points."⟩,
    ⟨``clusters_vector, .impl, s, f1, "L339-L365", ["text.CharactersAndGlyphs"], "Boundaries start new clusters."⟩,
    ⟨``source_run_mixed, .impl, s, f1, "L367-L396", [], "Clusters spanning runs have no source run."⟩,
    ⟨``source_run_same, .impl, s, f1, "L367-L396", [], "Single-run clusters keep their source run."⟩,
    ⟨``resolved_runs_drop_empty, .impl, s, f1, "L443-L484", bidi, "Runs without clusters are dropped."⟩,
    ⟨``resolved_runs_logical, .impl, s, f1, "L443-L484", bidi, "Logical runs are sorted by start."⟩,
    ⟨``span_normal, .impl, s, f1, "L486-L521", ["property.unicode-bidi"], "unicode-bidi normal makes no span."⟩,
    ⟨``span_override, .impl, s, f1, "L486-L521", ["property.unicode-bidi"], "Changed direction makes a bidi span."⟩,
    ⟨``run_clusters_assigned, .impl, s, f1, "L523-L548", bidi, "Visual runs never repeat a cluster."⟩,
    ⟨``run_clusters_vector, .impl, s, f1, "L523-L548", bidi, "Run clusters overlap the run."⟩,
    ⟨``merge_contiguous, .impl, s, f2, "L13-L62", bidi, "Contiguous compatible runs merge."⟩,
    ⟨``merge_single, .impl, s, f2, "L13-L62", bidi, "Single runs stay as they are."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerRuns
