import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part28.cs — text path run collection and drawing

  `TryCollectTextPathRuns` (nested text paths are skipped, `tref` aborts, a span's offsets go to
  its first run), `TryMeasureInlineSizeTextPathRunsAdvance`, `DrawPositionedTextPathRuns`,
  `DrawStretchedTextPathRuns`, `DrawStretchedTextPathRun`, `DrawStretchedTextPathDecorations` and
  `DrawPositionedTextPathRun`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathDrawing

/-- Content under a text path. -/
inductive Node where
  | text (s : String)
  | textPath
  | tref

def collect : List Node → Option (List String)
  | [] => some []
  | .text s :: ns => (collect ns).map fun r => if s.isEmpty then r else s :: r
  | .textPath :: ns => collect ns
  | .tref :: _ => none

theorem collect_skips_text_path (ns : List Node) : collect (.textPath :: ns) = collect ns := rfl

theorem collect_tref_fails (ns : List Node) (pre : List Node) (h : ∀ n ∈ pre, n = .textPath) :
    collect (pre ++ .tref :: ns) = none := by
  induction pre with
  | nil => rfl
  | cons n pre ih =>
    have hn := h n (by simp)
    subst hn
    simp only [List.cons_append, collect]
    exact ih (fun m hm => h m (by simp [hm]))

/-- A span's `dx` is added to its first run only. -/
def spanOffset (runs : List Rat) (dx : Rat) : List Rat :=
  match runs with
  | [] => []
  | r :: rs => (r + dx) :: rs

theorem span_offset_sum (runs : List Rat) (dx : Rat) (h : runs ≠ []) : (spanOffset runs dx).sum = runs.sum + dx := by
  cases runs with
  | nil => exact absurd rfl h
  | cons r rs => simp [spanOffset]; grind

/-- `TryMeasureInlineSizeTextPathRunsAdvance` loop: absolute x restarts, dx shifts (never below
    zero), then the advance is added. -/
def measureStep (t : Rat) (r : Option Rat × Rat × Rat) : Rat :=
  max 0 ((match r.1 with | some v => max 0 v | none => t) + r.2.1) + r.2.2

def measure (runs : List (Option Rat × Rat × Rat)) : Rat := runs.foldl measureStep 0

theorem measure_plain (advs : List Rat) (h : ∀ a ∈ advs, 0 ≤ a) :
    ∀ t : Rat, 0 ≤ t → (advs.map fun a => ((none : Option Rat), (0 : Rat), a)).foldl measureStep t = t + advs.sum := by
  induction advs with
  | nil => intro t _; simp; grind
  | cons a as ih =>
    intro t ht
    have ha : 0 ≤ a := h a (by simp)
    simp only [List.map_cons, List.foldl_cons, List.sum_cons]
    have hs : measureStep t (none, 0, a) = t + a := by
      simp only [measureStep]; rw [Rat.max_def]; split <;> grind
    rw [hs, ih (fun b hb => h b (by simp [hb])) (t + a) (by grind)]
    grind

/-- Own `textLength` on the text path: only a single run with a positive length. -/
def ownLengthAdvance (runs : Nat) (length : Option Rat) : Option Rat :=
  if runs = 1 then match length with | some l => if 0 < l then some l else none | none => none else none

theorem own_length_multi_run (l : Option Rat) : ownLengthAdvance 2 l = none := rfl

/-- Positioned and stretched run lists: a run drawn through a filter is not drawn directly. -/
def directDraws (filtered : List Bool) : Nat := (filtered.filter (! ·)).length

theorem direct_draws_le (fs : List Bool) : directDraws fs ≤ fs.length := by
  simp [directDraws, List.length_filter_le]

theorem direct_draws_none_filtered (n : Nat) : directDraws (List.replicate n false) = n := by
  simp [directDraws]

theorem direct_draws_all_filtered (n : Nat) : directDraws (List.replicate n true) = 0 := by
  simp [directDraws]

/-- `DrawStretchedTextPathRun` / `DrawPositionedTextPathRun`: the decoration phase is requested only
    when decorations exist. -/
def decorationPhase (requested : Bool) (count : Nat) : Bool := requested && count > 0

theorem stretched_no_decorations (i : Bool) : decorationPhase i 0 = false := by simp [decorationPhase]

def positionedDecorationPhase (requested hasLayers : Bool) : Bool := requested && hasLayers

theorem positioned_excluded_decorations (h : Bool) : positionedDecorationPhase false h = false := rfl

/-- `DrawStretchedTextPathDecorations`: kinds to draw that have paint. -/
def decorationDraws (ds : List (Bool × Bool × Bool)) : Nat :=
  (ds.filter fun (kind, fill, stroke) => kind && (fill || stroke)).length

theorem decoration_draws_le (ds : List (Bool × Bool × Bool)) : decorationDraws ds ≤ ds.length := by
  simp [decorationDraws, List.length_filter_le]

theorem decoration_draws_unpainted : decorationDraws [(true, false, false)] = 0 := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part28.cs"
  let tp := ["element.textPath"]
  [ ⟨``collect_skips_text_path, .impl, s, f, "L89-L191", tp, "Nested text paths are skipped."⟩,
    ⟨``collect_tref_fails, .impl, s, f, "L89-L191", ["element.tref"], "tref aborts text path collection."⟩,
    ⟨``span_offset_sum, .impl, s, f, "L89-L191", ["attribute.dx"], "A span's dx shifts only its first run."⟩,
    ⟨``measure_plain, .impl, s, f, "L296-L342", tp, "Unpositioned text path runs add their advances."⟩,
    ⟨``own_length_multi_run, .impl, s, f, "L296-L342", ["attribute.textLength"], "Own textLength needs a single run."⟩,
    ⟨``direct_draws_le, .impl, s, f, "L344-L371", tp, "Positioned runs are drawn at most once directly."⟩,
    ⟨``direct_draws_all_filtered, .impl, s, f, "L344-L371", ["property.filter"], "Filtered runs are not drawn directly."⟩,
    ⟨``direct_draws_none_filtered, .impl, s, f, "L391-L412", tp, "Unfiltered stretched runs are all drawn."⟩,
    ⟨``stretched_no_decorations, .impl, s, f, "L414-L463", ["property.text-decoration"], "Stretched runs without decorations skip that phase."⟩,
    ⟨``decoration_draws_le, .impl, s, f, "L465-L495", ["property.text-decoration"], "At most one draw per stretched decoration."⟩,
    ⟨``decoration_draws_unpainted, .impl, s, f, "L465-L495", ["property.text-decoration"], "Unpainted decorations are skipped."⟩,
    ⟨``positioned_excluded_decorations, .impl, s, f, "L497-L556", ["property.text-decoration"], "Excluded decorations are not drawn."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathDrawing
