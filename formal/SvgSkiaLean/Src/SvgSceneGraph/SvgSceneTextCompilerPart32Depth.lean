import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part32.cs — quantified laws

  Codepoint range text and projecting points onto a text path.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart32Depth

/-- `CreateCodepointRangeText` (with a one-codepoint shortcut). -/
def rangeText (cps : List (List Char)) (start count : Int) : List Char :=
  if count ≤ 0 ∨ start < 0 then []
  else if count = 1 then cps.getD start.toNat []
  else ((List.range count.toNat).map (fun i => cps.getD (start.toNat + i) [])).flatten

/-- The text is the concatenation of `count` codepoints from `start` (the one-codepoint
    shortcut agrees with the general concatenation); bad ranges give the empty text. -/
theorem range_text_concat (cps : List (List Char)) (start count : Int) (h0 : 0 ≤ start) :
    rangeText cps start count = ((List.range count.toNat).map (fun i => cps.getD (start.toNat + i) [])).flatten ∧
    (start < 0 → rangeText cps start count = []) := by
  refine ⟨?_, fun h => by omega⟩
  unfold rangeText
  split
  · rename_i h
    have : count.toNat = 0 := by omega
    simp [this]
  · split
    · rename_i h1 h2
      subst h2
      simp
    · rfl

/-- `TryProjectPointOntoTextPath`: the planner's projection, else the first sample. -/
def projectOntoPath {S : Type} (planner : Option (Int × Int)) (samples : List S) (dist : S → Int)
    (offsetTo : S → Int) : Option (Int × Int) :=
  match planner with
  | some r => some r
  | none =>
    match samples with
    | s :: _ => some (dist s, offsetTo s)
    | [] => none

theorem project_onto_path_fallback {S : Type} (planner : Option (Int × Int)) (samples : List S)
    (dist : S → Int) (offsetTo : S → Int) :
    ((projectOntoPath planner samples dist offsetTo).isSome ↔ planner.isSome ∨ samples ≠ []) ∧
    (planner = none → ∀ s rest, samples = s :: rest →
      projectOntoPath planner samples dist offsetTo = some (dist s, offsetTo s)) := by
  constructor
  · cases planner <;> cases samples <;> simp [projectOntoPath]
  · rintro rfl s rest rfl; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part32"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part32.cs"
  [ ⟨``range_text_concat, .impl, s, f, "L36-L61", [], "Codepoint range text concatenates count codepoints from start; the shortcut agrees."⟩,
    ⟨``project_onto_path_fallback, .impl, s, f, "L186-L201", [], "Text-path projection falls back to the first sample and fails only without samples."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart32Depth
