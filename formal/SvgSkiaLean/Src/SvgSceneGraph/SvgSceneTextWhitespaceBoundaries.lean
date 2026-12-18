import SvgSkiaLean.Core.LawEntry

/-!
  # White space across text element boundaries (SvgSceneTextCompiler.Part41/Part43/Part16/Part08)

  Compared with Chrome by screenshot: consecutive spaces collapse across `tspan` boundaries, a
  `tspan`'s leading space is kept unless a space precedes it (positioning does not trim it), and
  only white space at the very end of the `text` element is dropped.

  * `TryUseAlreadyPreparedText` is a fast path that must return the text unchanged only when the
    full `PrepareText` would; it skipped the collapse-mode edge trim, so `a <tspan> b</tspan>`
    drew two spaces.
  * The child trim flag no longer includes `StartsPositionedTextChunk`, which trimmed the leading
    space of `<tspan dx="..">` / `x` / `baseline-shift` children (Lean witness
    `SvgSceneTextCompilerPathSampling.defect_relative_shift_starts_chunk`).
  * `IsTerminalContentNode` now looks past the end of a `tspan`: a node is terminal only when no
    non-white-space content follows it at any enclosing level.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextWhitespaceBoundaries

/-- Characters: `true` = white space. -/
abbrev Txt := List Bool

/-- The fast path, for collapsing white space: it may keep the text only when a requested edge
    trim would remove nothing (and no other normalisation applies, abstracted as `clean`). -/
def shortcutKeeps (clean trimLeading trimTrailing : Bool) (t : Txt) : Bool :=
  clean && !(trimLeading && t.head? = some true) && !(trimTrailing && t.getLast? = some true)

/-- The full path's edge trimming for collapsing white space. -/
def trimEdges (trimLeading trimTrailing : Bool) (t : Txt) : Txt :=
  let t1 := if trimLeading then t.dropWhile id else t
  if trimTrailing then (t1.reverse.dropWhile id).reverse else t1

/-- Soundness of the fast path: whenever it keeps the text, the full path's edge trimming would
    not have changed it either. -/
theorem shortcut_sound (clean tl tt : Bool) (t : Txt) (h : shortcutKeeps clean tl tt t = true) :
    trimEdges tl tt t = t := by
  simp only [shortcutKeeps, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨⟨_, h1⟩, h2⟩ := h
  unfold trimEdges
  have hl : (if tl then t.dropWhile id else t) = t := by
    cases tl
    · rfl
    · cases t with
      | nil => rfl
      | cons c cs => cases c <;> simp_all
  rw [hl]
  cases tt
  · rfl
  · simp only [ite_true]
    cases hr : t.reverse with
    | nil => simp_all
    | cons c cs =>
        have : t.getLast? = some c := by
          rw [← List.head?_reverse, hr]; rfl
        cases c <;> simp_all

/-- The child trim flag after the fix: start of text or a preceding space, never positioning. -/
def childTrim (trimLeading previousEndedWithSpace : Bool) (_positioned : Bool) : Bool :=
  trimLeading || previousEndedWithSpace

theorem child_trim_ignores_positioning (t p : Bool) :
    childTrim t p true = childTrim t p false ∧ childTrim false false true = false := by
  simp [childTrim]

/-- `IsTerminalContentNode`: for each enclosing level (innermost first), whether non-white-space
    content follows the node at that level. -/
def terminal (followers : List Bool) : Bool := followers.all (· == false)

/-- Content after an enclosing `tspan` (e.g. `c` in `a <tspan> b </tspan>c`) keeps the trailing
    space: the node is not terminal. -/
theorem ancestor_content_not_terminal (inner outer : List Bool) :
    terminal (inner ++ true :: outer) = false := by
  simp [terminal]

/-- With no enclosing element (the owner is unknown), a locally last node is terminal. -/
theorem terminal_without_owner : terminal [false] = true := rfl

/-- White space alone after the node (and nothing else) leaves it terminal. -/
theorem only_whitespace_after_terminal (n : Nat) : terminal (List.replicate n false) = true := by
  simp [terminal]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``shortcut_sound, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part41.cs", "L21-L81", ["text.WhiteSpace"],
      "The prepared-text fast path keeps text only when edge trimming would not change it."⟩,
    ⟨``child_trim_ignores_positioning, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part08.cs", "L391-L418", ["text.WhiteSpace", "attribute.dx"],
      "A tspan's leading space is trimmed only at the text start or after a space, as in Chrome."⟩,
    ⟨``ancestor_content_not_terminal, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part43.cs", "L571-L612", ["text.WhiteSpace"],
      "Content after an enclosing tspan keeps a node's trailing space."⟩,
    ⟨``only_whitespace_after_terminal, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part43.cs", "L614-L631", ["text.WhiteSpace"],
      "Only white space after a node leaves it terminal, so trailing text white space is dropped."⟩,
    ⟨``terminal_without_owner, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part16.cs", "L217-L233", ["text.WhiteSpace"],
      "Content lists remember their owner so terminal detection can walk the enclosing elements."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextWhitespaceBoundaries
