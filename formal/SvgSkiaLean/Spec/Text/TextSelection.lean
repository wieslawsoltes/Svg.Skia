import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.16 Text selection and clipboard operations

  Characters of a `text` element have logical indices `0 … n-1` and visual positions `vis i`
  (after bidi reordering).
  * Viewers with a pointer device and a system clipboard must support text selection and
    copying the selection to the clipboard (with a user interface to initiate the copy).
  * Selection is modal: while it proceeds, events for other graphics elements are ignored and
    the highlight is updated at every pointer move.
  * Every character logically between the start and end of selection is highlighted,
    regardless of canvas position or graphics drawn above it.
  * Bidi text is selected in logical order, giving discontinuous visual highlighting; with the
    optional visual-order selection, only the visually selected characters are copied.
-/

namespace SvgSkiaLean.Spec.Text.TextSelection

/-- Logically selected characters between start and end characters (inclusive). -/
def logicalSel (n s e : Nat) : List Nat :=
  (List.range n).filter fun i => min s e ≤ i && i ≤ max s e

/-- Highlighted characters; occluding graphics and canvas positions play no role. -/
def highlighted (n s e : Nat) (_vis : Nat → Nat) (_occluded : Nat → Bool) : List Nat := logicalSel n s e

theorem logical_range_highlighted (n s e i : Nat) (vis vis' : Nat → Nat) (occ occ' : Nat → Bool)
    (hi : i < n) (h1 : min s e ≤ i) (h2 : i ≤ max s e) :
    i ∈ highlighted n s e vis occ ∧ highlighted n s e vis occ = highlighted n s e vis' occ' := by
  refine ⟨?_, rfl⟩
  simp [highlighted, logicalSel, hi, h1, h2]

inductive Event | pointerMove (charUnderPointer : Nat) | otherElement (id : Nat) | release
  deriving DecidableEq, Repr

structure SelState where
  start : Nat
  stop : Nat
  active : Bool
  dispatched : List Nat
  deriving DecidableEq, Repr

/-- Modal selection: moves update the end character, other events are swallowed. -/
def step (st : SelState) : Event → SelState
  | .pointerMove c => if st.active then { st with stop := c } else st
  | .otherElement id => if st.active then st else { st with dispatched := id :: st.dispatched }
  | .release => { st with active := false }

theorem selection_is_modal (st : SelState) (h : st.active = true) (id c : Nat) :
    (step st (.otherElement id)).dispatched = st.dispatched ∧
    (step st (.pointerMove c)).stop = c ∧ (step st (.pointerMove c)).start = st.start := by
  simp [step, h]

/-- Copy the characters of a selection, in logical order. -/
def copyText (text : List Char) (sel : List Nat) : List Char :=
  (List.range text.length).filterMap fun i => if i ∈ sel then text[i]? else none

structure Caps where
  pointer : Bool
  clipboard : Bool
  deriving DecidableEq, Repr

/-- Commands the viewer offers for a non-empty selection. -/
def commands (c : Caps) (sel : List Nat) : List String :=
  (if c.pointer then ["select"] else []) ++
  (if c.clipboard && !sel.isEmpty then ["copy"] else [])

theorem selection_and_copy_supported (c : Caps) (sel : List Nat) (hp : c.pointer = true)
    (hc : c.clipboard = true) (hs : sel ≠ []) :
    "select" ∈ commands c sel ∧ "copy" ∈ commands c sel := by
  cases sel with
  | nil => exact absurd rfl hs
  | cons _ _ => simp [commands, hp, hc]

theorem bidi_logical_discontinuous :
    let vis : Nat → Nat := fun i => [0, 1, 4, 3, 2][i]!
    logicalSel 5 1 2 = [1, 2] ∧ (logicalSel 5 1 2).map vis = [1, 4] := by decide

/-- Optional visual-order selection: characters whose visual position is in `[a, b]`. -/
def visualSel (n : Nat) (vis : Nat → Nat) (a b : Nat) : List Nat :=
  (List.range n).filter fun i => a ≤ vis i && vis i ≤ b

theorem copy_only_visually_selected (text : List Char) (vis : Nat → Nat) (a b : Nat) (ch : Char) :
    ch ∈ copyText text (visualSel text.length vis a b) ↔
      ∃ i, ∃ h : i < text.length, text[i] = ch ∧ a ≤ vis i ∧ vis i ≤ b := by
  simp only [copyText, visualSel, List.mem_filterMap, List.mem_range, List.mem_filter,
    Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · rintro ⟨i, hi, hx⟩
    split at hx
    · rename_i hm
      obtain ⟨-, h1, h2⟩ := hm
      exact ⟨i, hi, by simpa [hi] using hx, h1, h2⟩
    · cases hx
  · rintro ⟨i, hi, rfl, h1, h2⟩
    exact ⟨i, hi, by simp [hi, h1, h2]⟩

/-- Selection is in logical order: the selected characters are exactly a contiguous logical
  range, and the highlighted glyph positions are its image under the (bidi) visual order — so
  they may be discontinuous on the canvas. -/
theorem selection_logical_order (n s e : Nat) (vis : Nat → Nat) (i j : Nat) :
    (i ∈ logicalSel n s e ↔ i < n ∧ min s e ≤ i ∧ i ≤ max s e) ∧
    (j ∈ (logicalSel n s e).map vis ↔ ∃ k, (k < n ∧ min s e ≤ k ∧ k ≤ max s e) ∧ vis k = j) := by
  have hm : ∀ k, k ∈ logicalSel n s e ↔ k < n ∧ min s e ≤ k ∧ k ≤ max s e := by
    intro k; simp [logicalSel]
  refine ⟨hm i, ?_⟩
  simp only [List.mem_map, hm]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#TextSelection"
  [ ⟨``selection_and_copy_supported, .spec, s, a, "-", ["text.TextSelection#1", "text.TextSelection#4"],
      "With a pointer and a clipboard, selection and a copy command are offered."⟩,
    ⟨``selection_is_modal, .spec, s, a, "-", ["text.TextSelection#2"],
      "During selection other elements receive no events and the highlight follows the pointer."⟩,
    ⟨``logical_range_highlighted, .spec, s, a, "-", ["text.TextSelection#3"],
      "All logically selected characters are highlighted regardless of canvas or occlusion."⟩,
    ⟨``bidi_logical_discontinuous, .spec, s, a, "-", ["text.TextSelection#5"],
      "Bidi text is selected in logical order; highlighted glyphs may be discontinuous."⟩,
    ⟨``selection_logical_order, .spec, s, a, "-", ["text.TextSelection#5"],
      "Logical selection of bidi text highlights visually discontinuous glyphs."⟩,
    ⟨``copy_only_visually_selected, .spec, s, a, "-", ["text.TextSelection#6"],
      "Visual-order selection copies exactly the visually selected characters."⟩ ]

end SvgSkiaLean.Spec.Text.TextSelection
