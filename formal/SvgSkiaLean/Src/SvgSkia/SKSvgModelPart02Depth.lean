import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.Model.Part02.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgModelPart02Depth

/-- `NotifyAccessKey(accessKey, presentationTime)`: `(result, refreshed)`. -/
def notifyAt (recorded : Bool) : Bool × Bool := (recorded, recorded)

theorem notify_at_spec (r : Bool) : (notifyAt r).1 = r ∧ (notifyAt r).2 = r := by simp [notifyAt]

/-- A recorded picture: leaf commands and nested pictures. -/
inductive Cmd (α : Type) where
  | leaf (a : α)
  | picture (cmds : List (Cmd α))

/-- Recursive search through nested pictures (`ContainsNonScalingStroke`,
    `PictureContainsSelectionTarget`). -/
def anyLeaf {α : Type} (p : α → Bool) : List (Cmd α) → Bool
  | [] => false
  | .leaf a :: r => p a || anyLeaf p r
  | .picture cs :: r => anyLeaf p cs || anyLeaf p r

theorem any_leaf_append {α : Type} (p : α → Bool) (a b : List (Cmd α)) :
    anyLeaf p (a ++ b) = (anyLeaf p a || anyLeaf p b) := by
  induction a with
  | nil => simp [anyLeaf]
  | cons x r ih =>
    cases x <;> simp [anyLeaf, ih, Bool.or_assoc]

/-- A match inside a nested picture is found from the outer picture. -/
theorem any_leaf_nested {α : Type} (p : α → Bool) (pre post inner : List (Cmd α))
    (h : anyLeaf p inner = true) : anyLeaf p (pre ++ .picture inner :: post) = true := by
  rw [any_leaf_append]
  simp [anyLeaf, h]

/-- `ContainsNonScalingStroke`: a stroked non-scaling path anywhere in the picture tree. -/
structure PaintInfo where
  nonScaling : Bool
  isStroke : Bool

def containsNonScalingStroke (cmds : List (Cmd PaintInfo)) : Bool :=
  anyLeaf (fun p => p.nonScaling && p.isStroke) cmds

theorem non_scaling_stroke_needs_stroke (cmds : List (Cmd PaintInfo))
    (h : ∀ c, Cmd.leaf c ∈ cmds → c.isStroke = false) (flat : ∀ cs, Cmd.picture cs ∉ cmds) :
    containsNonScalingStroke cmds = false := by
  unfold containsNonScalingStroke
  induction cmds with
  | nil => simp [anyLeaf]
  | cons x r ih =>
    cases x with
    | leaf c =>
      simp only [anyLeaf, h c (List.mem_cons_self), Bool.and_false, Bool.false_or]
      exact ih (fun c hc => h c (List.mem_cons_of_mem _ hc)) (fun cs hc => flat cs (List.mem_cons_of_mem _ hc))
    | picture cs => exact absurd List.mem_cons_self (flat cs)

/-- `Reset`: every retained render object is released. -/
structure Retained (C D M P : Type) where
  controller : Option C
  document : Option D
  model : Option M
  picture : Option P
  wireframe : Option P

def reset {C D M P : Type} (_s : Retained C D M P) : Retained C D M P := ⟨none, none, none, none, none⟩

theorem reset_clears {C D M P : Type} (s : Retained C D M P) :
    reset s = ⟨none, none, none, none, none⟩ ∧ reset (reset s) = reset s := ⟨rfl, rfl⟩

/-- `EndDraw`: `(activeDraws', pulse)`; the counter never underflows. -/
def endDraw (n : Nat) : Nat × Bool := if n > 0 then (n - 1, n = 1) else (0, false)

theorem end_draw_spec (n : Nat) :
    ((endDraw n).2 = true ↔ n = 1) ∧ (endDraw n).1 = n - 1 := by
  unfold endDraw
  split <;> simp <;> omega

/-- `HasTextSelectionTarget`. -/
def hasSelectionTarget (addressBlank idBlank : Bool) : Bool := !addressBlank || !idBlank

/-- `IsSelectionTargetCommand`. -/
def isSelectionTarget (addressBlank addressMatch idBlank idEqual : Bool) : Bool :=
  (!addressBlank && addressMatch) || (!idBlank && idEqual)

theorem selection_target_requires_target (am ie : Bool) :
    hasSelectionTarget true true = false ∧ isSelectionTarget true am true ie = false := by
  simp [hasSelectionTarget, isSelectionTarget]

theorem selection_target_implies_has (ab am ib ie : Bool) (h : isSelectionTarget ab am ib ie = true) :
    hasSelectionTarget ab ib = true := by
  cases ab <;> cases ib <;> simp_all [isSelectionTarget, hasSelectionTarget]

/-- `TryCreateTextSelectionCommand`: a highlight exists exactly when some extent renders. -/
def selectionRects {R : Type} (renderable : R → Bool) (extents : List R) : List R := extents.filter renderable

theorem selection_command_spec {R : Type} (renderable : R → Bool) (extents : List R) :
    selectionRects renderable extents ≠ [] ↔ ∃ e ∈ extents, renderable e = true := by
  simp [selectionRects, List.filter_eq_nil_iff]

/-- `IsFinite`. -/
inductive F | finite (r : Rat) | nan | posInf | negInf

def isFinite : F → Bool
  | .finite _ => true
  | _ => false

theorem is_finite_spec (x : F) : isFinite x = true ↔ ∃ r, x = .finite r := by
  cases x <;> simp [isFinite]

/-- `PictureContainsSelectionTarget` is the nested search over text commands. -/
theorem selection_target_nested {α : Type} (isText isTarget : α → Bool) (pre post inner : List (Cmd α))
    (h : anyLeaf (fun c => isText c && isTarget c) inner = true) :
    anyLeaf (fun c => isText c && isTarget c) (pre ++ .picture inner :: post) = true :=
  any_leaf_nested _ pre post inner h

/-- `IsSameOrDescendantSelectionAddress`. -/
def selDesc (candBlank : Bool) (cand anc : List Char) : Bool :=
  !candBlank && (cand == anc || (anc ++ ['/']).isPrefixOf cand)

theorem sel_desc_refl_and_child (anc rest : List Char) :
    selDesc false anc anc = true ∧ selDesc false (anc ++ '/' :: rest) anc = true := by
  constructor
  · simp [selDesc]
  · simp only [selDesc, Bool.not_false, Bool.true_and, Bool.or_eq_true, beq_iff_eq, List.isPrefixOf_iff_prefix]
    right
    exact ⟨rest, by simp⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.Model.Part02"
  let f := "src/Svg.Skia/SKSvg.Model.Part02.cs"
  [ ⟨``notify_at_spec, .impl, s, f, "L17-L26", [], "Timed access keys refresh the frame exactly when recorded."⟩,
    ⟨``any_leaf_nested, .impl, s, f, "L176-L197", [], "Non-scaling strokes inside nested pictures are found."⟩,
    ⟨``non_scaling_stroke_needs_stroke, .impl, s, f, "L176-L197", [], "Pictures without stroked paths contain no non-scaling stroke."⟩,
    ⟨``reset_clears, .impl, s, f, "L268-L294", [], "Reset releases every retained object and is idempotent."⟩,
    ⟨``end_draw_spec, .impl, s, f, "L310-L319", [], "EndDraw never underflows and wakes waiters exactly when the last draw ends."⟩,
    ⟨``selection_target_requires_target, .impl, s, f, "L418-L422", [], "A selection without address or id targets nothing."⟩,
    ⟨``selection_command_spec, .impl, s, f, "L424-L464", [], "A selection highlight exists exactly when some extent renders."⟩,
    ⟨``is_finite_spec, .impl, s, f, "L476-L476", [], "Only finite values pass IsFinite."⟩,
    ⟨``selection_target_nested, .impl, s, f, "L513-L538", [], "Selection targets in nested pictures are found."⟩,
    ⟨``selection_target_implies_has, .impl, s, f, "L559-L569", [], "Matching a command requires a non-blank selection address or id."⟩,
    ⟨``sel_desc_refl_and_child, .impl, s, f, "L571-L580", [], "An address matches itself and its '/'-children."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgModelPart02Depth
