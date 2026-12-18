import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInputs

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `feMerge`

  `GetMergeInputFilters` resolves every `feMergeNode`'s `in` (other children are ignored; one
  unresolved input drops the whole merge), with the merge primitive's own `isFirst`. `CreateMerge` converts and
  clips each input and stacks them in document order (SVG 1.1 §15.18: the first node is painted first).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextMerge

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInputs

/-- `GetMergeInputFilters`: children are `none` (not a merge node) or `some (in, inIsBlank)`. -/
def mergeInputs (e : Env) (isFirst : Bool) : List (Option (String × Bool)) → Option (List Res)
  | [] => some []
  | none :: rest => mergeInputs e isFirst rest
  | some (k, b) :: rest =>
    match (getInput e k b isFirst).1 with
    | none => none
    | some r => (mergeInputs e isFirst rest).map (r :: ·)

/-- Non-`feMergeNode` children are ignored. -/
theorem non_merge_children_ignored (e : Env) (f : Bool) (rest : List (Option (String × Bool))) :
    mergeInputs e f (none :: rest) = mergeInputs e f rest := rfl

/-- One unresolved input drops the whole merge. -/
theorem unresolved_input_drops_merge (e : Env) (f : Bool) (k : String) (b : Bool) (rest : List (Option (String × Bool)))
    (h : (getInput e k b f).1 = none) : mergeInputs e f (some (k, b) :: rest) = none := by
  simp [mergeInputs, h]

/-- Resolved inputs are kept in document order, one per merge node. -/
theorem merge_inputs_length (e : Env) (f : Bool) : ∀ (nodes : List (Option (String × Bool))) (rs : List Res),
    mergeInputs e f nodes = some rs → rs.length = (nodes.filterMap id).length := by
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

/-- A first-primitive `feMerge` whose `feMergeNode` has no `in` reads `SourceGraphic`
    (SVG 1.1 §15.7.2; formerly the node read the empty previous result and the merge was dropped);
    a later merge reads the previous result. -/
theorem first_merge_node_reads_source_graphic (e : Env)
    (hs : e.results.lookup "SourceGraphic" = none) (hp : e.pic .source = true) :
    mergeInputs e true [some ("", true)] = some [mk "SourceGraphic" (.picture .source)] := by
  simp [mergeInputs, implicit_first_is_source_graphic e "" hs hp]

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
    ⟨``first_merge_node_reads_source_graphic, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L251-L272", ["filters.CommonAttributes", "attribute.in"],
      "A first-primitive feMergeNode without in reads SourceGraphic."⟩,
    ⟨``merge_order_preserved, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L274-L292", ["filters.feMergeElement"],
      "CreateMerge stacks the converted inputs in document order."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextMerge
