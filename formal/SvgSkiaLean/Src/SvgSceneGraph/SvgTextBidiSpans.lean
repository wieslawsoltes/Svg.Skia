import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.cs — `CreateCodepoints(text, …, spans)`,
  `TryGetSpanBoundaryControls`

  SVG 1.1 §10.7.4: the bidirectional algorithm is applied once per independent block of text
  (a paragraph), and for a `tspan` that does not start a new text chunk, `direction` only has an
  effect when `unicode-bidi` is `embed` or `bidi-override`.

  * `SvgSharedTextLayoutEngine.CreateLineScopedVisualRuns` concatenates the text of all logical
    runs of the paragraph (`ConcatenateRunText`) and calls `CreateVisualRuns(text, …, spans)`
    once: the bidi algorithm sees the whole block.
  * `CreateCodepoints(text, baseDirection, mode, spans)` copies every source character in order
    and only inserts synthetic controls at span boundaries.
  * `TryGetSpanBoundaryControls` adds no control for `unicode-bidi: normal` (the span's
    `direction` is ignored); `embed` → LRE/RLE … PDF, `bidi-override` → LRO/RLO … PDF chosen by the
    span's direction.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiSpans

inductive Direction | ltr | rtl
  deriving DecidableEq, Repr

inductive Mode | normal | embed | bidiOverride | isolate | isolateOverride | plaintext
  deriving DecidableEq, Repr

/-- The Unicode control characters used. -/
inductive Ctl | lre | rle | lro | rlo | pdf | lri | rli | fsi | pdi
  deriving DecidableEq, Repr

/-- `TryGetSpanBoundaryControls` (`none` = not wrapped). -/
def spanControls (mode : Mode) (dir : Direction) : Option (List Ctl × List Ctl) :=
  let ltr := dir == .ltr
  match mode with
  | .normal => none
  | .embed => some ([if ltr then .lre else .rle], [.pdf])
  | .bidiOverride => some ([if ltr then .lro else .rlo], [.pdf])
  | .isolate => some ([if ltr then .lri else .rli], [.pdi])
  | .isolateOverride => some (if ltr then [.lri, .lro] else [.rli, .rlo], [.pdf, .pdi])
  | .plaintext => some ([.fsi], [.pdi])

/-- `unicode-bidi: normal`: the span's `direction` has no effect on the bidi input. -/
theorem normal_span_direction_ignored (d₁ d₂ : Direction) :
    spanControls .normal d₁ = spanControls .normal d₂ := rfl

/-- `embed` and `bidi-override` make the span's `direction` effective. -/
theorem embed_override_use_direction :
    spanControls .embed .ltr ≠ spanControls .embed .rtl ∧
    spanControls .bidiOverride .ltr ≠ spanControls .bidiOverride .rtl := by decide

/-- A bidi input element: a source character or a synthetic control. -/
inductive Item (α : Type) | src (c : α) | ctl (k : Ctl)

def isSource {α : Type} : Item α → Option α
  | .src c => some c
  | .ctl _ => none

/-- A span of the paragraph: its characters, `unicode-bidi` and `direction`. -/
structure Span (α : Type) where
  chars : List α
  mode : Mode
  dir : Direction

def wrapSpan {α : Type} (s : Span α) : List (Item α) :=
  match spanControls s.mode s.dir with
  | some (o, c) => o.map .ctl ++ s.chars.map .src ++ c.map .ctl
  | none => s.chars.map .src

/-- `CreateCodepoints(text, …, spans)`: the one bidi input of the whole paragraph. -/
def paragraphInput {α : Type} : List (Span α) → List (Item α)
  | [] => []
  | s :: ss => wrapSpan s ++ paragraphInput ss

theorem filter_map_none_nil {α β : Type} (l : List α) :
    l.filterMap (fun _ => (none : Option β)) = [] := by
  induction l <;> simp_all

/-- The bidi algorithm runs over the whole block: the paragraph input contains every character
    of every span, in logical order, and nothing else but boundary controls. -/
theorem paragraph_input_is_whole_block {α : Type} (spans : List (Span α)) :
    (paragraphInput spans).filterMap isSource = (spans.map Span.chars).flatten := by
  induction spans with
  | nil => rfl
  | cons s ss ih =>
    simp only [paragraphInput, List.filterMap_append, ih, List.map_cons, List.flatten_cons]
    congr 1
    unfold wrapSpan
    split <;> simp [List.filterMap_append, List.filterMap_map, Function.comp_def, isSource,
      filter_map_none_nil]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  [ ⟨``normal_span_direction_ignored, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs", "L13-L58",
      ["text.RelationshipWithBiDirectionality#2", "property.unicode-bidi"],
      "A span with unicode-bidi:normal adds no bidi control: its direction has no effect."⟩,
    ⟨``embed_override_use_direction, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs", "L13-L58",
      ["text.RelationshipWithBiDirectionality#2", "property.direction"],
      "embed and bidi-override make the span's direction effective."⟩,
    ⟨``paragraph_input_is_whole_block, .impl, s, "src/Svg.SceneGraph/SvgTextBidiResolver.cs", "L499-L545",
      ["text.RelationshipWithBiDirectionality#1", "text.RelationshipWithBiDirectionality"],
      "The bidi algorithm runs once over the whole paragraph text, spans only add controls."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiSpans
