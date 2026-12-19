import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSharedTextLayoutEngine.cs — shared wrapping and visual runs

  `CreateLineScopedVisualRuns` (logical order unless bidi reordering changes it),
  `CreateWrappedLogicalLines` with its local `TrimTrailingWhitespace`, `AdvanceLineArea`,
  `AdvanceFragmentOrLine`, `FlushLine` and `AppendSegment`, `ConcatenateRunText`, `CreateBidiSpans`,
  `TryMapVisualBidiRuns`, `TryCreateRunSlice` (proportional advance), `HasSameRunOrder`, `ToArray`,
  `ResolveFragments`, `GetFragmentArea` and `HasMoreAreas`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSharedTextLayoutWrapping

/-- `CreateLineScopedVisualRuns`: the logical runs unless reordering produces a different order. -/
def lineScoped {R : Type} (logical : List R) (needsOrdering : Bool) (visual : Option (List R)) (same : Bool) : List R :=
  if logical.isEmpty || !needsOrdering then logical
  else match visual with
    | some v => if same then logical else v
    | none => logical

theorem line_scoped_plain {R : Type} (l : List R) (v : Option (List R)) (s : Bool) : lineScoped l false v s = l := by
  simp [lineScoped]

/-- Runs are `(advance, whitespace)`. `TrimTrailingWhitespace` drops trailing whitespace runs. -/
def trimTrailing (preserve : Bool) (runs : List (Rat × Bool)) : List (Rat × Bool) :=
  if preserve then runs else (runs.reverse.dropWhile (·.2)).reverse

theorem trim_trailing_vector : trimTrailing false [(2, false), (1, true), (1, true)] = [(2, false)] := by decide

theorem trim_trailing_preserve (r : List (Rat × Bool)) : trimTrailing true r = r := rfl

/-- `AdvanceLineArea`: beyond the search limit the area has no inline size. -/
def nextArea (line maxLines : Nat) (resolve : Nat → Rat) : Rat := if line + 1 < maxLines then resolve (line + 1) else 0

theorem next_area_exhausted (l : Nat) (r : Nat → Rat) : nextArea l (l + 1) r = 0 := by simp [nextArea]

/-- `AdvanceFragmentOrLine`: the next fragment on the line, else the next line. -/
def advance (fragment fragments line : Nat) : Nat × Nat := if fragment + 1 < fragments then (line, fragment + 1) else (line + 1, 0)

theorem advance_fragment : advance 0 2 5 = (5, 1) ∧ advance 1 2 5 = (6, 0) := ⟨rfl, rfl⟩

/-- `FlushLine`: empty lines are not emitted; the advance is never negative. -/
def flush (runs : List (Rat × Bool)) (adv : Rat) : List (List (Rat × Bool) × Rat) := if runs.isEmpty then [] else [(runs, max 0 adv)]

theorem flush_empty (a : Rat) : flush [] a = [] := rfl

/-- `AppendSegment`. -/
def append (runs : List (Rat × Bool)) (adv : Rat) (seg : List (Rat × Bool)) (segAdv : Rat) : List (Rat × Bool) × Rat :=
  (runs ++ seg, adv + segAdv)

theorem append_advance (r s : List (Rat × Bool)) (a b : Rat) : (append r a s b).2 = a + b := rfl

/-- `CreateWrappedLogicalLines` on one unbounded-height column of width `w`: segments are
    `(advance, whitespace, forced)`; whitespace at a line start is skipped and trailing whitespace
    is trimmed when a line is flushed. -/
def emit (cur : List (Rat × Bool)) : List (List (Rat × Bool)) :=
  let t := trimTrailing false cur
  if t.isEmpty then [] else [t]

def wrap (w : Rat) : List (Rat × Bool × Bool) → List (Rat × Bool) → Rat → List (List (Rat × Bool))
  | [], cur, _ => emit cur
  | (a, ws, forced) :: rest, cur, adv =>
    if forced then emit cur ++ wrap w rest [] 0
    else if ws && cur.isEmpty then wrap w rest cur adv
    else if !ws && !cur.isEmpty && w < adv + a then emit cur ++ wrap w rest [(a, ws)] a
    else if ws && w < adv + a then wrap w rest cur adv
    else wrap w rest (cur ++ [(a, ws)]) (adv + a)

theorem wrap_vector : wrap 10 [(4, false, false), (1, true, false), (4, false, false), (1, true, false), (4, false, false)] [] 0 =
    [[(4, false), (1, true), (4, false)], [(4, false)]] := by
  simp [wrap, emit, trimTrailing]; decide +kernel

theorem wrap_leading_space : wrap 10 [(1, true, false), (4, false, false)] [] 0 = [[(4, false)]] := by
  simp [wrap, emit, trimTrailing]

/-- `ConcatenateRunText`. -/
def concat (texts : List String) : String := String.join texts

theorem concat_vector : concat ["ab", "c"] = "abc" := by decide

/-- `CreateBidiSpans`: non-normal runs that differ from the paragraph become spans. -/
def isSpan (length : Nat) (normal isParagraph sameMode sameDirection : Bool) : Bool :=
  length > 0 && !normal && (!isParagraph || !sameMode || !sameDirection)

theorem span_paragraph_same : isSpan 3 false true true true = false := rfl

theorem span_nested_override : isSpan 3 false false true true = true := rfl

/-- `TryMapVisualBidiRuns`: every character must be mapped exactly once. -/
def mapped (bidiLengths : List Nat) (total : Nat) : Bool := bidiLengths.sum == total

theorem mapped_vector : mapped [2, 3] 5 = true ∧ mapped [2, 2] 5 = false := by decide

/-- `TryCreateRunSlice`: whole runs are kept; slices get a proportional advance. -/
def slice (len : Nat) (adv : Rat) (start count : Nat) : Option Rat :=
  if count = 0 || len < start + count then none
  else if start = 0 && count = len then some adv
  else some (max 0 (adv * count / len))

theorem slice_whole (l : Nat) (a : Rat) (h : 0 < l) : slice l a 0 l = some a := by
  simp [slice]; omega

theorem slice_half : slice 4 8 0 2 = some 4 := by decide +kernel

/-- `HasSameRunOrder`: different counts are different orders. -/
def sameOrder (a b : List (Nat × String)) : Bool := a.length == b.length && a == b

theorem same_order_count : sameOrder [(0, "a")] [] = false := rfl

/-- `ToArray` keeps the runs. -/
theorem to_array_same {R : Type} (l : List R) : l.toArray.toList = l := by simp

/-- `ResolveFragments`: explicit fragments, else the whole positive area. -/
def fragments (explicit : List (Rat × Rat)) (start size : Rat) : List (Rat × Rat) :=
  if !explicit.isEmpty then explicit else if 0 < size then [(start, start + size)] else []

theorem fragments_default (s z : Rat) (h : 0 < z) : fragments [] s z = [(s, s + z)] := by simp [fragments, h]

/-- `GetFragmentArea`: an out-of-range fragment has no inline size. -/
def fragmentSize (frags : List (Rat × Rat)) (i : Nat) : Rat := match frags[i]? with | some f => f.2 - f.1 | none => 0

theorem fragment_size_out_of_range (fs : List (Rat × Rat)) : fragmentSize fs fs.length = 0 := by simp [fragmentSize]

/-- `HasMoreAreas`. -/
def hasMore (line maxLines fragment fragments : Nat) : Bool := decide (fragment + 1 < fragments) || decide (line + 1 < maxLines)

theorem has_more_last : hasMore 4 5 0 1 = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSharedTextLayoutEngine"
  let f := "src/Svg.SceneGraph/SvgSharedTextLayoutEngine.cs"
  let ws := ["text.WhiteSpace"]
  [ ⟨``line_scoped_plain, .impl, s, f, "L40-L74", ["text.RelationshipWithBiDirectionality"], "Text without bidi needs keeps logical order."⟩,
    ⟨``wrap_vector, .impl, s, f, "L91-L258", ws, "Segments fill lines greedily."⟩,
    ⟨``wrap_leading_space, .impl, s, f, "L91-L258", ws, "Whitespace at a line start is skipped."⟩,
    ⟨``trim_trailing_vector, .impl, s, f, "L109-L121", ws, "Trailing whitespace runs are trimmed."⟩,
    ⟨``trim_trailing_preserve, .impl, s, f, "L109-L121", ws, "Preserved whitespace is not trimmed."⟩,
    ⟨``next_area_exhausted, .impl, s, f, "L123-L132", [], "Lines beyond the search limit have no area."⟩,
    ⟨``advance_fragment, .impl, s, f, "L134-L144", [], "Fragments are used before the next line."⟩,
    ⟨``flush_empty, .impl, s, f, "L146-L164", [], "Empty lines are not emitted."⟩,
    ⟨``append_advance, .impl, s, f, "L166-L174", [], "Appending adds the segment advance."⟩,
    ⟨``concat_vector, .impl, s, f, "L260-L269", [], "Run texts concatenate."⟩,
    ⟨``span_paragraph_same, .impl, s, f, "L271-L303", ["property.unicode-bidi"], "The paragraph's own bidi needs no span."⟩,
    ⟨``span_nested_override, .impl, s, f, "L271-L303", ["property.unicode-bidi"], "Nested bidi overrides become spans."⟩,
    ⟨``mapped_vector, .impl, s, f, "L305-L357", [], "Visual runs must cover every character."⟩,
    ⟨``slice_whole, .impl, s, f, "L359-L385", [], "Whole-run slices keep the run."⟩,
    ⟨``slice_half, .impl, s, f, "L359-L385", [], "Partial slices get a proportional advance."⟩,
    ⟨``same_order_count, .impl, s, f, "L411-L431", [], "Different run counts are different orders."⟩,
    ⟨``to_array_same, .impl, s, f, "L433-L442", [], "Copies keep the runs."⟩,
    ⟨``fragments_default, .impl, s, f, "L444-L454", [], "Areas without fragments are one fragment."⟩,
    ⟨``fragment_size_out_of_range, .impl, s, f, "L456-L473", [], "Missing fragments have no size."⟩,
    ⟨``has_more_last, .impl, s, f, "L475-L482", [], "The last fragment of the last line has no successor."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSharedTextLayoutWrapping
