import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs — soft wrap delegation and white space

  Soft wrap opportunities for `inline-size` text come from `SvgTextLineBreakPlanner`
  (`SvgTextLineBreakPlanner*.lean`); `AllowsInlineSizeSoftWrapOpportunity` only forwards the
  options. The unused UAX #14 classifier that lived in this file was removed (#660): nothing
  called it, and its Hangul syllable rules were unreachable because the CJK range check
  classified U+AC00–U+D7A3 first. `IsWhitespaceScalar` remains for word spacing.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakClasses

/-- `InlineSizeLineBreakOptions` / `SvgTextLineBreakOptions`: the six break switches. -/
structure Opts where
  overflowWrapAnywhere : Bool
  breakAll : Bool
  keepAll : Bool
  lineBreakAnywhere : Bool
  loose : Bool
  strict : Bool

/-- `AllowsInlineSizeSoftWrapOpportunity` copies each option into the planner's options. -/
def forward (o : Opts) : Opts :=
  ⟨o.overflowWrapAnywhere, o.breakAll, o.keepAll, o.lineBreakAnywhere, o.loose, o.strict⟩

/-- The delegation forwards every option unchanged, so the planner decides exactly as configured. -/
theorem forward_options_unchanged (o : Opts) : forward o = o := rfl

/-- `IsWhitespaceScalar`: negative scalars (no code point) are never white space. -/
def wsScalar (ws : Nat → Bool) (s : Int) : Bool := decide (0 ≤ s) && ws s.toNat

theorem ws_scalar_space (w : Nat → Bool) (n : Nat) : wsScalar w n = w n := by simp [wsScalar]

theorem ws_scalar_negative (w : Nat → Bool) (s : Int) (h : s < 0) : wsScalar w s = false := by
  simp [wsScalar]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs"
  [ ⟨``forward_options_unchanged, .impl, s, f, "L9-L24", ["text.TextLayoutIntroduction"],
      "Inline-size soft wrap delegates to the line-break planner with the options unchanged."⟩,
    ⟨``ws_scalar_space, .impl, s, f, "L26-L29", ["text.WhiteSpace"],
      "Non-negative scalars are white space iff the character is."⟩,
    ⟨``ws_scalar_negative, .impl, s, f, "L26-L29", ["text.WhiteSpace"],
      "A missing code point (negative scalar) is not white space."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakClasses
