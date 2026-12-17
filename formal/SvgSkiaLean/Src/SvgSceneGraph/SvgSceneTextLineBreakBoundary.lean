import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs — typographic break boundaries.

  `IsInlineSizeTypographicBreakBoundary(cur, next)` forbids a break next to a combining/joining
  codepoint or a ZERO WIDTH JOINER (U+200D); `IsInlineSizeEmergencyBreakSuppressed` mirrors it
  for line-break classes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextLineBreakBoundary

def zwj : Nat := 0x200D

/-- `combining` abstracts `IsCombiningOrJoiningCodepoint`. -/
def isBoundary (combining : Nat → Bool) (cur next : Nat) : Bool :=
  !combining cur && !combining next && cur != zwj && next != zwj

theorem boundary_symmetric (combining : Nat → Bool) (a b : Nat) :
    isBoundary combining a b = isBoundary combining b a := by
  unfold isBoundary; cases combining a <;> cases combining b <;> simp [Bool.and_comm]

theorem never_break_after_zwj (combining : Nat → Bool) (n : Nat) : isBoundary combining zwj n = false := by
  simp [isBoundary]

theorem never_break_before_zwj (combining : Nat → Bool) (c : Nat) : isBoundary combining c zwj = false := by
  simp [isBoundary]

theorem never_break_before_combining (combining : Nat → Bool) (c n : Nat) (h : combining n = true) :
    isBoundary combining c n = false := by
  simp [isBoundary, h]

inductive BreakClass | combining | zeroWidthJoiner | other
  deriving DecidableEq, Repr

def emergencySuppressed (cur next : BreakClass) : Bool :=
  cur == .combining || cur == .zeroWidthJoiner || next == .combining || next == .zeroWidthJoiner

theorem emergency_suppression_symmetric (a b : BreakClass) :
    emergencySuppressed a b = emergencySuppressed b a := by
  cases a <;> cases b <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs"
  [
    ⟨``boundary_symmetric, .impl, s, f, "L63-L69", ["text.CharactersAndGlyphs"],
      "Typographic break boundaries are symmetric."⟩,
    ⟨``never_break_after_zwj, .impl, s, f, "L63-L69", ["text.CharactersAndGlyphs"],
      "No line break after a zero width joiner."⟩,
    ⟨``never_break_before_zwj, .impl, s, f, "L63-L69", ["text.CharactersAndGlyphs"],
      "No line break before a zero width joiner."⟩,
    ⟨``never_break_before_combining, .impl, s, f, "L63-L69", ["text.CharactersAndGlyphs"],
      "No line break before a combining mark."⟩,
    ⟨``emergency_suppression_symmetric, .impl, s, f, "L71-L79", [],
      "Emergency-break suppression is symmetric."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextLineBreakBoundary
