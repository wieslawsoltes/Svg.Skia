import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.11.2 `SVGSVGElement`: viewport, redraw suspension, intersection lists

  * `viewport` is expressed in the parent's coordinate system; without one the user agent
    provides reasonable defaults.
  * `suspendRedraw(t)` returns a handle; redraw does not occur until the matching
    `unsuspendRedraw(handle)`, an `unsuspendRedrawAll()`, or the time-out. Calls need not be
    balanced; handles must come from earlier `suspendRedraw` calls (others are ignored). In
    non-interactive environments (print) redraw is never suspended.
  * `getIntersectionList(rect, ref)` excludes elements not descending from `ref` (if non-null)
    and returns a static, non-live `NodeList`.
-/

namespace SvgSkiaLean.Spec.Struct.InterfaceSVGSVGElement

structure Rect where
  x : Rat
  y : Rat
  w : Rat
  h : Rat
  deriving DecidableEq, Repr

/-- Default viewport (CSS initial containing block 300 × 150) when the parent has no
  coordinate system. -/
def defaultViewport : Rect := ⟨0, 0, 300, 150⟩

def viewportAttr (parentBox : Option Rect) (fromParent : Rect → Rect) : Rect :=
  match parentBox with
  | some b => fromParent b
  | none => defaultViewport

theorem viewport_defaults (f : Rect → Rect) (b : Rect) :
    viewportAttr (some b) f = f b ∧ viewportAttr none f = defaultViewport ∧
    0 < defaultViewport.w ∧ 0 < defaultViewport.h := by
  refine ⟨rfl, rfl, by decide, by decide⟩

structure RedrawState where
  interactive : Bool
  nextId : Nat
  /-- active suspensions: (handle, expiry time) -/
  active : List (Nat × Nat)
  deriving DecidableEq, Repr

def suspendRedraw (s : RedrawState) (now timeout : Nat) : RedrawState × Nat :=
  if s.interactive then ({ s with nextId := s.nextId + 1, active := (s.nextId, now + timeout) :: s.active }, s.nextId)
  else ({ s with nextId := s.nextId + 1 }, s.nextId)

def unsuspendRedraw (s : RedrawState) (id : Nat) : RedrawState :=
  { s with active := s.active.filter (·.1 != id) }

def unsuspendRedrawAll (s : RedrawState) : RedrawState := { s with active := [] }

def redrawAllowed (s : RedrawState) (now : Nat) : Bool :=
  !s.interactive || s.active.all fun a => a.2 ≤ now

theorem suspend_blocks_redraw (s : RedrawState) (now t : Nat) (hi : s.interactive = true)
    (ht : 0 < t) : redrawAllowed (suspendRedraw s now t).1 now = false := by
  simp [suspendRedraw, redrawAllowed, hi]; omega

theorem redraw_resumes (s : RedrawState) (now t later : Nat) (hs : s.active = [])
    (hi : s.interactive = true) :
    let r := suspendRedraw s now t
    redrawAllowed (unsuspendRedraw r.1 r.2) now = true ∧
    redrawAllowed (unsuspendRedrawAll r.1) now = true ∧
    (now + t ≤ later → redrawAllowed r.1 later = true) := by
  simp [suspendRedraw, unsuspendRedraw, unsuspendRedrawAll, redrawAllowed, hs, hi]

theorem non_interactive_never_suspended (s : RedrawState) (now t : Nat) (hi : s.interactive = false) :
    redrawAllowed (suspendRedraw s now t).1 now = true := by
  simp [suspendRedraw, redrawAllowed, hi]

theorem unbalanced_calls_tolerated (s : RedrawState) (now : Nat) (id : Nat)
    (hid : ∀ a ∈ s.active, a.1 ≠ id) :
    unsuspendRedraw s id = s ∧ redrawAllowed (unsuspendRedrawAll s) now = true := by
  refine ⟨?_, by simp [unsuspendRedrawAll, redrawAllowed]⟩
  have : s.active.filter (·.1 != id) = s.active := by
    rw [List.filter_eq_self]; intro a ha; simpa using hid a ha
  simp [unsuspendRedraw, this]

theorem handle_from_suspend (s : RedrawState) (now t : Nat) (hi : s.interactive = true) :
    let r := suspendRedraw s now t
    (∃ e, (r.2, e) ∈ r.1.active) ∧ ∀ a ∈ (unsuspendRedraw r.1 r.2).active, a.1 ≠ r.2 := by
  refine ⟨⟨now + t, by simp [suspendRedraw, hi]⟩, fun a ha => ?_⟩
  simp only [unsuspendRedraw, List.mem_filter, bne_iff_ne] at ha
  exact ha.2

structure Elem where
  id : Nat
  ancestors : List Nat
  hitsRect : Bool
  deriving DecidableEq, Repr

def getIntersectionList (doc : List Elem) (ref : Option Nat) : List Nat :=
  (doc.filter fun e => e.hitsRect && ref.all (· ∈ e.ancestors)).map (·.id)

theorem intersection_list_filtered (doc : List Elem) (ref : Nat) :
    ∀ i ∈ getIntersectionList doc (some ref),
      ∃ e ∈ doc, e.id = i ∧ e.hitsRect = true ∧ ref ∈ e.ancestors := by
  intro i hi
  simp only [getIntersectionList, List.mem_map, List.mem_filter, Bool.and_eq_true,
    Option.all_some, decide_eq_true_eq] at hi
  obtain ⟨e, ⟨he, hh, hr⟩, rfl⟩ := hi
  exact ⟨e, he, rfl, hh, hr⟩

/-- A NodeList: a static snapshot or a live query. -/
inductive NodeList | static (items : List Nat) | live (query : List Elem → List Nat)

def NodeList.items (nl : NodeList) (current : List Elem) : List Nat :=
  match nl with
  | .static is => is
  | .live q => q current

def intersectionNodeList (doc : List Elem) (ref : Option Nat) : NodeList :=
  .static (getIntersectionList doc ref)

theorem node_list_not_live (doc doc' : List Elem) (ref : Option Nat) :
    (intersectionNodeList doc ref).items doc' = getIntersectionList doc ref ∧
    (intersectionNodeList [⟨7, [], true⟩] none).items [] = [7] ∧
    (NodeList.live (getIntersectionList · none)).items [] = [] := ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  let a := "spec:struct.html#InterfaceSVGSVGElement"
  [ ⟨``viewport_defaults, .spec, s, a, "-", ["struct.InterfaceSVGSVGElement#1"],
      "viewport uses the parent's coordinates, else a reasonable non-degenerate default."⟩,
    ⟨``suspend_blocks_redraw, .spec, s, a, "-", ["struct.InterfaceSVGSVGElement#2"],
      "After suspendRedraw no redraw occurs before release or time-out."⟩,
    ⟨``redraw_resumes, .spec, s, a, "-", ["struct.InterfaceSVGSVGElement#2"],
      "Redraw resumes after unsuspendRedraw(handle), unsuspendRedrawAll, or the time-out."⟩,
    ⟨``non_interactive_never_suspended, .spec, s, a, "-", ["struct.InterfaceSVGSVGElement#3"],
      "In non-interactive environments redraw is never suspended."⟩,
    ⟨``unbalanced_calls_tolerated, .spec, s, a, "-",
      ["struct.InterfaceSVGSVGElement#4", "struct.InterfaceSVGSVGElement#6"],
      "Unknown handles are ignored and unsuspendRedrawAll releases everything: no balance needed."⟩,
    ⟨``handle_from_suspend, .spec, s, a, "-",
      ["struct.InterfaceSVGSVGElement#5", "struct.InterfaceSVGSVGElement#6"],
      "suspendRedraw's handle names its suspension; passing it to unsuspendRedraw releases it."⟩,
    ⟨``intersection_list_filtered, .spec, s, a, "-", ["struct.InterfaceSVGSVGElement#7"],
      "getIntersectionList with a reference element returns only its intersecting descendants."⟩,
    ⟨``node_list_not_live, .spec, s, a, "-", ["struct.InterfaceSVGSVGElement#8"],
      "The returned NodeList is a static snapshot unaffected by later document changes."⟩ ]

end SvgSkiaLean.Spec.Struct.InterfaceSVGSVGElement
