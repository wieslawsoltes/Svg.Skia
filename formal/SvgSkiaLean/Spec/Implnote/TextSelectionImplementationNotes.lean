import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §F.7 Text selection implementation notes

  * Among the candidate selections (sets of characters) the user agent chooses the one that
    most closely matches the visual rendering order: the candidate whose difference from the
    visually delimited character set is smallest.
  * On pointer-device systems a selection gesture must exist that starts a text selection even
    over text carrying event handlers or links (which would otherwise receive the event).
-/

namespace SvgSkiaLean.Spec.Implnote.TextSelectionImplementationNotes

abbrev Sel := List Nat

/-- Size of the symmetric difference between two selections. -/
def dist (a b : Sel) : Nat := (a.filter (· ∉ b)).length + (b.filter (· ∉ a)).length

/-- Characters whose visual position lies between the start and end selection positions. -/
def visualSel (visualPos : Nat → Nat) (n start stop : Nat) : Sel :=
  (List.range n).filter fun i => start ≤ visualPos i && visualPos i < stop

/-- Keep the candidate closest to the target (first one on ties). -/
def choose (target : Sel) : Sel → List Sel → Sel
  | best, [] => best
  | best, c :: cs => choose target (if dist c target < dist best target then c else best) cs

theorem choose_mem (target : Sel) : ∀ (cs : List Sel) (best : Sel),
    choose target best cs = best ∨ choose target best cs ∈ cs
  | [], best => Or.inl rfl
  | c :: cs, best => by
    simp only [choose]
    rcases choose_mem target cs (if dist c target < dist best target then c else best) with h | h
    · rw [h]; split
      · exact Or.inr (by simp)
      · exact Or.inl rfl
    · exact Or.inr (by simp [h])

theorem choose_closest (target : Sel) : ∀ (cs : List Sel) (best : Sel),
    dist (choose target best cs) target ≤ dist best target ∧
    ∀ c ∈ cs, dist (choose target best cs) target ≤ dist c target
  | [], best => ⟨Nat.le_refl _, by simp⟩
  | c :: cs, best => by
    simp only [choose]
    have ih := choose_closest target cs (if dist c target < dist best target then c else best)
    have hb : dist (if dist c target < dist best target then c else best) target ≤ dist best target ∧
        dist (if dist c target < dist best target then c else best) target ≤ dist c target := by
      split <;> omega
    refine ⟨Nat.le_trans ih.1 hb.1, fun x hx => ?_⟩
    rcases List.mem_cons.mp hx with rfl | hx
    · exact Nat.le_trans ih.1 hb.2
    · exact ih.2 x hx

theorem bidi_example :
    let vis := visualSel (fun i => [0, 1, 4, 3, 2][i]!) 5 1 4
    vis = [1, 3, 4] ∧ choose vis [1, 2, 3] [[1, 3, 4]] = [1, 3, 4] := by decide

inductive Gesture | plainPress | selectionGesture
  deriving DecidableEq, Repr

inductive Action | dispatchToHandler | followLink | startSelection
  deriving DecidableEq, Repr

def pointerDown (g : Gesture) (hasHandler hasLink : Bool) : Action :=
  match g with
  | .selectionGesture => .startSelection
  | .plainPress => if hasHandler then .dispatchToHandler else if hasLink then .followLink
    else .startSelection

theorem selection_always_possible (hasHandler hasLink : Bool) :
    ∃ g, pointerDown g hasHandler hasLink = .startSelection :=
  ⟨.selectionGesture, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Implnote"
  let a := "spec:implnote.html#TextSelectionImplementationNotes"
  [ ⟨``choose_closest, .spec, s, a, "-", ["implnote.TextSelectionImplementationNotes#1"],
      "The chosen selection option is the one closest to the visually selected characters."⟩,
    ⟨``choose_mem, .spec, s, a, "-", ["implnote.TextSelectionImplementationNotes#1"],
      "The chosen selection is one of the candidate options."⟩,
    ⟨``bidi_example, .spec, s, a, "-", ["implnote.TextSelectionImplementationNotes#1"],
      "With bidi reordering the visually matching option is chosen."⟩,
    ⟨``selection_always_possible, .spec, s, a, "-", ["implnote.TextSelectionImplementationNotes#2"],
      "A selection gesture starts text selection even over handlers or links."⟩ ]

end SvgSkiaLean.Spec.Implnote.TextSelectionImplementationNotes
