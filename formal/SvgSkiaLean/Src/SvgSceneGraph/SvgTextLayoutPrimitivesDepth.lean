import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPrimitives.cs — quantified laws

  White-space model predicates, character-break policy and codepoint run construction.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPrimitivesDepth

inductive Collapse | collapse | discard | preserve | preserveBreaks | preserveSpaces | breakSpaces
  deriving DecidableEq

inductive Wrap | wrap | nowrap
  deriving DecidableEq

/-- `CollapsesTextWhitespace`. -/
def collapsesWhitespace (preserves discards : Bool) : Bool := !preserves || discards

theorem collapses_whitespace_iff (p d : Bool) :
    collapsesWhitespace p d = false ↔ p = true ∧ d = false := by
  cases p <;> cases d <;> simp [collapsesWhitespace]

/-- `TrimsTrailingWhitespace` over the trim flags (`DiscardBefore = 1`, `DiscardAfter = 2`,
    `DiscardInner = 4`). -/
def trimsTrailing (trim : Nat) : Bool := trim.testBit 1 || trim.testBit 2

theorem trims_trailing_flags (trim : Nat) :
    trimsTrailing 0 = false ∧ trimsTrailing 1 = false ∧ trimsTrailing (trim ||| 2) = true ∧
    trimsTrailing (trim ||| 4) = true := by
  have h2 : Nat.testBit 2 1 = true := by decide
  have h4 : Nat.testBit 4 2 = true := by decide
  refine ⟨by decide, by decide, ?_, ?_⟩ <;> simp [trimsTrailing, Nat.testBit_or, h2, h4]

/-- `HangsEndOfLineWhitespace`. -/
def hangsEndOfLine (c : Collapse) (w : Wrap) : Bool :=
  c = .collapse || c = .preserveBreaks || (c = .preserve && w = .wrap)

theorem hangs_end_of_line_iff (c : Collapse) (w : Wrap) :
    hangsEndOfLine c w = true ↔ c = .collapse ∨ c = .preserveBreaks ∨ (c = .preserve ∧ w = .wrap) := by
  cases c <;> cases w <;> simp [hangsEndOfLine]

/-- `SvgTextLineBreakPolicy.AllowsCharacterBreaks`. -/
def allowsCharacterBreaks (overflowWrapAnywhere wordBreakAll lineBreakAnywhere : Bool) : Bool :=
  overflowWrapAnywhere || wordBreakAll || lineBreakAnywhere

theorem policy_allows_character_breaks_iff (o w l : Bool) :
    allowsCharacterBreaks o w l = false ↔ o = false ∧ w = false ∧ l = false := by
  cases o <;> cases w <;> cases l <;> simp [allowsCharacterBreaks]

/-- `SvgTextCodepointRun(style, text, …)`: the style is required; missing text becomes empty. -/
def mkRun {S : Type} (style : Option S) (text : Option String) : Except String (S × String) :=
  match style with
  | none => .error "style"
  | some s => .ok (s, text.getD "")

theorem mk_run_cases {S : Type} (style : Option S) (text : Option String) :
    (style = none → ∃ m, mkRun style text = .error m) ∧
    (∀ s, style = some s → mkRun style text = .ok (s, text.getD "")) ∧
    (∀ s, style = some s → text = none → mkRun style text = .ok (s, "")) := by
  refine ⟨fun h => ⟨"style", by simp [mkRun, h]⟩, fun s h => by simp [mkRun, h], fun s h ht => by simp [mkRun, h, ht]⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPrimitives"
  let f := "src/Svg.SceneGraph/SvgTextLayoutPrimitives.cs"
  [ ⟨``collapses_whitespace_iff, .impl, s, f, "L172-L172", [], "Whitespace is kept only when preserved and not discarded."⟩,
    ⟨``trims_trailing_flags, .impl, s, f, "L178-L180", [], "Trailing whitespace is trimmed for discard-after or discard-inner."⟩,
    ⟨``hangs_end_of_line_iff, .impl, s, f, "L182-L185", [], "End-of-line whitespace hangs for collapse, preserve-breaks, or wrapping preserve."⟩,
    ⟨``policy_allows_character_breaks_iff, .impl, s, f, "L281-L281", [], "Character breaks need overflow-wrap anywhere, word-break break-all or line-break anywhere."⟩,
    ⟨``mk_run_cases, .impl, s, f, "L403-L419", [], "Codepoint runs require a style and default missing text to empty."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPrimitivesDepth
