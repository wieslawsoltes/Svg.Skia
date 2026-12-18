import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part03.cs — aligned sequential text and direct text paths

  `TryCompileAlignedSequentialText` (tries the simple spacing and simple textLength fast paths
  first, then lays the resolved runs out from the anchored start), the fast paths
  `TryCompileSimpleAlignedSpacingSequentialText` (one run uses its own advance, several runs the
  total), `TryCompileSimpleAlignedTextLengthSpacingSequentialText`,
  `TryCompileSimpleScaledTextLengthSequentialText`, and the direct text path compiler
  `TryCompileDirectTextPathText` / `TryCollectDirectTextPathChildren` /
  `TryCreateDirectTextPathRenderGroup`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAlignedSequential

/-- `SKTextAlign` as produced by `GetTextAnchorAlign`. -/
inductive Align where
  | left
  | center
  | right
  deriving DecidableEq

/-- `GetAlignedStartCoordinate`. -/
def alignedStart (anchor total : Rat) : Align → Rat
  | .center => anchor - total * (1 / 2)
  | .right => anchor - total
  | .left => anchor

/-- The run walk: each run starts where the previous one ended (`Advance + BoundaryAdvance`). -/
def runStarts : Rat → List Rat → List Rat
  | _, [] => []
  | x, a :: as => x :: runStarts (x + a) as

def runEnd (x : Rat) (advances : List Rat) : Rat := x + advances.sum

/-- Initial coordinate: the first `x` (or 0) plus the baseline shift and the initial offsets. -/
def initialX (xs : List Rat) (shift dx : Rat) : Rat := xs.headD 0 + shift + dx

theorem initial_x_default (s d : Rat) : initialX [] s d = s + d := by simp [initialX]; grind

/-- `TryCompileAlignedSequentialText`: laid out from the aligned start; the right-anchored text
    ends exactly at the anchor. -/
theorem aligned_right_ends_at_anchor (a : Rat) (advs : List Rat) :
    runEnd (alignedStart a advs.sum .right) advs = a := by simp [runEnd, alignedStart]; grind

theorem aligned_center_balanced (a : Rat) (advs : List Rat) :
    alignedStart a advs.sum .center + advs.sum * (1 / 2) = a := by simp [alignedStart]; grind

theorem run_starts_length (advs : List Rat) : ∀ x : Rat, (runStarts x advs).length = advs.length := by
  induction advs with
  | nil => intro; rfl
  | cons a as ih => intro x; simp [runStarts, ih]

/-- Fast-path order of `TryCompileAlignedSequentialText`. -/
inductive Path where
  | spacing
  | textLength
  | general
  | none
  deriving DecidableEq

def chooseAligned (spacingOk lengthOk generalOk : Bool) : Path :=
  if spacingOk then .spacing else if lengthOk then .textLength else if generalOk then .general else .none

theorem choose_aligned_spacing_first (l g : Bool) : chooseAligned true l g = .spacing := rfl

theorem choose_aligned_general (g : Bool) : chooseAligned false false g = if g then .general else .none := by
  cases g <;> rfl

/-- `TryCompileSimpleAlignedSpacingSequentialText`: one run is anchored with its own advance,
    several runs with the total advance. -/
def spacingAdvance (runAdvances : List Rat) : Rat :=
  match runAdvances with
  | [a] => a
  | as => as.sum

theorem spacing_advance_single (a : Rat) : spacingAdvance [a] = a := rfl

theorem spacing_advance_sum (as : List Rat) : spacingAdvance as = as.sum := by
  unfold spacingAdvance; split
  · simp; grind
  · rfl

/-- `TryCompileSimpleAlignedTextLengthSpacingSequentialText`: the resolved run is offset by the
    aligned start, so its bounds move with it. -/
def offsetBounds (left right : Rat) (start : Rat) : Rat × Rat := (left + start, right + start)

theorem offset_bounds_width (l r s : Rat) : (offsetBounds l r s).2 - (offsetBounds l r s).1 = r - l := by
  simp [offsetBounds]; grind

/-- `TryCompileSimpleScaledTextLengthSequentialText`: the scaled run is drawn at the aligned start. -/
theorem scaled_left_at_anchor (a t : Rat) : alignedStart a t .left = a := rfl

/-- Empty cull rectangles succeed without recording a model. -/
def recorded (cullEmpty : Bool) (commands : Nat) : Option Nat :=
  if cullEmpty then none else if commands > 0 then some commands else none

theorem recorded_empty_cull (n : Nat) : recorded true n = none := rfl

/-- `TryCompileDirectTextPathText`: inline-size text and container barriers are not handled; only
    the first text path uses the current-position offset. -/
def directOk (inlineSize barriers : Bool) (collected : Bool) (groups : List Bool) : Bool :=
  !inlineSize && !barriers && collected && groups.all id

theorem direct_inline_size (b c : Bool) (g : List Bool) : directOk true b c g = false := rfl

def useOffsets (n : Nat) : List Bool := (List.range n).map (· == 0)

theorem use_offsets_first_only (n i : Nat) (h : i < n) (hi : 0 < i) : (useOffsets n)[i]'(by simp [useOffsets]; omega) = false := by
  simp [useOffsets]; omega

/-- `TryCollectDirectTextPathChildren`: content kinds. -/
inductive Child where
  | alignPath (renderable recursive : Bool)
  | otherPath
  | element
  | text (whitespace : Bool)
  deriving DecidableEq

def collectStep : Child → Option Nat
  | .alignPath true false => some 1
  | .alignPath _ _ => some 0
  | .otherPath => none
  | .element => none
  | .text ws => if ws then some 0 else none

def collectPaths : List Child → Option Nat
  | [] => some 0
  | c :: cs => match collectStep c, collectPaths cs with
    | some a, some b => some (a + b)
    | _, _ => none

def collectOk (cs : List Child) : Bool := !cs.isEmpty && match collectPaths cs with | some n => n > 0 | none => false

theorem collect_rejects_text (cs : List Child) (h : Child.text false ∈ cs) : collectPaths cs = none := by
  induction cs with
  | nil => simp at h
  | cons c cs ih =>
    simp only [List.mem_cons] at h
    rcases h with h | h
    · subst h; simp [collectPaths, collectStep]
    · simp [collectPaths, ih h]

theorem collect_single_path : collectOk [.text true, .alignPath true false] = true := rfl

theorem collect_recursive_only : collectOk [.alignPath true true] = false := rfl

/-- `TryCreateDirectTextPathRenderGroup`: geometry, runs and placements are required. -/
def groupOk (geometry : Bool) (runs : Nat) (placed : Bool) : Bool := geometry && runs > 0 && placed

theorem group_needs_runs (g p : Bool) : groupOk g 0 p = false := by simp [groupOk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part03.cs"
  let ta := ["property.text-anchor"]
  [ ⟨``aligned_right_ends_at_anchor, .impl, s, f, "L21-L111", ta, "End-anchored sequential runs end at the anchor."⟩,
    ⟨``aligned_center_balanced, .impl, s, f, "L21-L111", ta, "Middle-anchored sequential runs are centred on the anchor."⟩,
    ⟨``run_starts_length, .impl, s, f, "L21-L111", [], "Each resolved run gets one start."⟩,
    ⟨``choose_aligned_spacing_first, .impl, s, f, "L21-L111", [], "The simple spacing path is tried first."⟩,
    ⟨``choose_aligned_general, .impl, s, f, "L21-L111", [], "The general path is the last resort."⟩,
    ⟨``spacing_advance_single, .impl, s, f, "L113-L204", ta, "A single spacing run is anchored with its own advance."⟩,
    ⟨``spacing_advance_sum, .impl, s, f, "L113-L204", ta, "Spacing runs are anchored with the total advance."⟩,
    ⟨``initial_x_default, .impl, s, f, "L113-L204", ["attribute.x"], "Missing x starts at zero plus shifts."⟩,
    ⟨``offset_bounds_width, .impl, s, f, "L206-L253", ["attribute.textLength"], "Offsetting the textLength run keeps its width."⟩,
    ⟨``scaled_left_at_anchor, .impl, s, f, "L255-L301", ["attribute.textLength"], "Start-anchored scaled runs start at the anchor."⟩,
    ⟨``recorded_empty_cull, .impl, s, f, "L255-L301", [], "Empty cull rectangles record no model."⟩,
    ⟨``direct_inline_size, .impl, s, f, "L303-L386", ["element.textPath"], "Inline-size text is not compiled as direct text paths."⟩,
    ⟨``use_offsets_first_only, .impl, s, f, "L303-L386", ["element.textPath"], "Only the first text path uses the current position offset."⟩,
    ⟨``collect_rejects_text, .impl, s, f, "L388-L425", ["element.textPath"], "Loose text prevents direct text path compilation."⟩,
    ⟨``collect_single_path, .impl, s, f, "L388-L425", ["element.textPath"], "Whitespace around a text path is ignored."⟩,
    ⟨``collect_recursive_only, .impl, s, f, "L388-L425", ["element.textPath"], "Recursive text paths are skipped."⟩,
    ⟨``group_needs_runs, .impl, s, f, "L427-L470", ["element.textPath"], "A text path group needs runs."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAlignedSequential
