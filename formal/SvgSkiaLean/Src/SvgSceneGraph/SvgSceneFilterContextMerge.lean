import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInputs

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `feMerge`

  `GetMergeInputFilters` resolves every `feMergeNode`'s `in` (other children are ignored; one
  unresolved input drops the whole merge), always with `isFirst: false`. `CreateMerge` converts and
  clips each input and stacks them in document order (SVG 1.1 §15.18: the first node is painted first).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextMerge

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInputs

/-- `GetMergeInputFilters`: children are `none` (not a merge node) or `some (in, inIsBlank)`. -/
def mergeInputs (e : Env) : List (Option (String × Bool)) → Option (List Res)
  | [] => some []
  | none :: rest => mergeInputs e rest
  | some (k, b) :: rest =>
    match (getInput e k b false).1 with
    | none => none
    | some r => (mergeInputs e rest).map (r :: ·)

/-- Non-`feMergeNode` children are ignored. -/
theorem non_merge_children_ignored (e : Env) (rest : List (Option (String × Bool))) :
    mergeInputs e (none :: rest) = mergeInputs e rest := rfl

/-- One unresolved input drops the whole merge. -/
theorem unresolved_input_drops_merge (e : Env) (k : String) (b : Bool) (rest : List (Option (String × Bool)))
    (h : (getInput e k b false).1 = none) : mergeInputs e (some (k, b) :: rest) = none := by
  simp [mergeInputs, h]

/-- Resolved inputs are kept in document order, one per merge node. -/
theorem merge_inputs_length (e : Env) : ∀ (nodes : List (Option (String × Bool))) (rs : List Res),
    mergeInputs e nodes = some rs → rs.length = (nodes.filterMap id).length := by
  intro nodes
  induction nodes with
  | nil => intro rs h; simp [mergeInputs] at h; simp [h]
  | cons n rest ih =>
    intro rs h
    cases n with
    | none => simpa using ih rs h
    | some kb =>
      obtain ⟨k, b⟩ := kb
      simp only [mergeInputs] at h
      split at h
      · simp at h
      · simp only [Option.map_eq_some_iff] at h
        obtain ⟨rs', h', rfl⟩ := h
        simp [ih rs' h']

/-- DEFECT: a first-primitive `feMerge` whose `feMergeNode` has no `in` should read `SourceGraphic`
    (SVG 1.1 §15.7.2), but `GetMergeInputFilters` passes `isFirst: false`, so the node reads the
    (still empty) previous result and the whole merge is dropped. -/
theorem first_merge_node_without_in_dropped (e : Env) (hl : e.last = none)
    (hs : e.results.lookup "SourceGraphic" = none) (hp : e.pic .source = true) :
    mergeInputs e [some ("", true)] = none ∧
    (getInput e "" true true).1 = some (mk "SourceGraphic" (.picture .source)) := by
  refine ⟨?_, by rw [implicit_first_is_source_graphic e "" hs hp]⟩
  simp [mergeInputs, implicit_input_chains, hl]

/-- `CreateMerge`: each input converted/clipped (`conv`), stacked in order. -/
def createMerge {F : Type} (conv : Res → F) (inputs : List Res) : List F := inputs.map conv

theorem merge_order_preserved {F : Type} (conv : Res → F) (inputs : List Res) (i : Nat) :
    (createMerge conv inputs)[i]? = (inputs[i]?).map conv ∧ (createMerge conv inputs).length = inputs.length := by
  simp [createMerge]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``non_merge_children_ignored, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L251-L272", ["filters.feMergeElement", "element.feMergeNode"],
      "Children of feMerge other than feMergeNode are ignored."⟩,
    ⟨``unresolved_input_drops_merge, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L251-L272", ["filters.feMergeElement", "attribute.in"],
      "An unresolved feMergeNode input drops the whole merge."⟩,
    ⟨``merge_inputs_length, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L251-L272", ["filters.feMergeElement"],
      "A resolved merge has one input per feMergeNode."⟩,
    ⟨``first_merge_node_without_in_dropped, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L251-L272", ["filters.CommonAttributes", "attribute.in"],
      "DEFECT: a first-primitive feMergeNode without in reads the empty previous result instead of SourceGraphic."⟩,
    ⟨``merge_order_preserved, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L274-L292", ["filters.feMergeElement"],
      "CreateMerge stacks the converted inputs in document order."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextMerge
