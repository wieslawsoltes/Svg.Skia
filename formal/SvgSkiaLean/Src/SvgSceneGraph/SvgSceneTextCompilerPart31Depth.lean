import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs — quantified laws

  Cluster text extraction and stretch-run shaping resolver selection.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart31Depth

/-- `TryGetClusterText`: the text from a cluster start to the next start (or the end). -/
def clusterText (text : List Char) (starts : List Nat) (cs : Nat) : Option (List Char) :=
  let idx := (starts.takeWhile (· < cs)).length
  if starts[idx]? ≠ some cs then none else
  let stop := (starts[idx + 1]?).getD text.length
  if stop ≤ cs ∨ stop > text.length then none
  else some ((text.drop cs).take (stop - cs))

/-- A cluster's text is non-empty, starts at a listed cluster start, and is a contiguous piece
    of the text beginning at that start. -/
theorem cluster_text_slice (text : List Char) (starts : List Nat) (cs : Nat) (c : List Char)
    (h : clusterText text starts cs = some c) :
    c ≠ [] ∧ cs ∈ starts ∧ text = text.take cs ++ c ++ text.drop (cs + c.length) := by
  unfold clusterText at h
  simp only at h
  split at h
  · simp at h
  · rename_i hs
    simp only [ne_eq, Decidable.not_not] at hs
    split at h
    · simp at h
    · rename_i hr
      simp only [Option.some.injEq] at h
      subst h
      have hlen : ((text.drop cs).take ((starts[(starts.takeWhile (· < cs)).length + 1]?).getD text.length - cs)).length =
          (starts[(starts.takeWhile (· < cs)).length + 1]?).getD text.length - cs := by
        simp only [List.length_take, List.length_drop]; omega
      refine ⟨?_, List.mem_of_getElem? hs, ?_⟩
      · intro he; rw [he] at hlen; simp at hlen; omega
      · rw [hlen, List.append_assoc, ← List.drop_drop, List.take_append_drop, List.take_append_drop]

inductive Loader | directed | plain | none
  deriving DecidableEq

/-- `TryShapeStretchTextRun`: the directed resolver gets the direction, the plain resolver does
    not, and a loader without either cannot shape. -/
def shapeStretch {R : Type} (loader : Loader) (directed : Bool → Option R) (plain : Option R) (rtl : Bool) : Option R :=
  match loader with
  | .directed => directed rtl
  | .plain => plain
  | .none => none

theorem shape_stretch_resolvers {R : Type} (loader : Loader) (directed : Bool → Option R) (plain : Option R) :
    (loader = .none → ∀ rtl, shapeStretch loader directed plain rtl = none) ∧
    (loader = .plain → shapeStretch loader directed plain true = shapeStretch loader directed plain false) ∧
    (loader = .directed → ∀ rtl, shapeStretch loader directed plain rtl = directed rtl) := by
  refine ⟨?_, ?_, ?_⟩ <;> rintro rfl <;> intros <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part31"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs"
  [ ⟨``cluster_text_slice, .impl, s, f, "L189-L213", [], "Cluster text is a non-empty slice of the text starting at a listed cluster start."⟩,
    ⟨``shape_stretch_resolvers, .impl, s, f, "L215-L235", [], "Stretch runs use the direction-aware resolver first; plain resolvers ignore direction."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart31Depth
