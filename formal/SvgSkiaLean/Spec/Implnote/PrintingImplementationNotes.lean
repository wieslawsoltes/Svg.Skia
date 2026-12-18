import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §F.8 Printing implementation notes: static-only devices

  On a static-only device the user agent ignores animation and scripting elements and renders
  the remaining graphics normally (Svg.Skia: `SvgProcessingMode.Static`).

  On interactive devices a hardcopy reproduces the current display state: the current
  zoom/pan view, the paused animation time, and the document as modified by scripts.
-/

namespace SvgSkiaLean.Spec.Implnote.PrintingImplementationNotes

inductive Kind | graphics | animation | script
  deriving DecidableEq, Repr

def staticRender (els : List (Kind × Nat)) : List (Kind × Nat) := els.filter (·.1 == .graphics)

theorem static_ignores_animation_and_script (a b : List (Kind × Nat)) (k : Kind) (n : Nat)
    (hk : k ≠ .graphics) :
    staticRender (a ++ (k, n) :: b) = staticRender (a ++ b) ∧
    staticRender [(.graphics, n)] = [(.graphics, n)] := by
  refine ⟨?_, rfl⟩
  simp [staticRender, List.filter_append, hk]

/-- Display state: current zoom/pan, paused document time, and the live (script-modified)
  document, given as an animation of shapes (points) over time. -/
structure DisplayState (D : Type) where
  zoom : Rat
  panX : Rat
  panY : Rat
  time : Rat
  doc : D

/-- Device position of a user-space point at a device scale (1 = display). -/
def project {D : Type} (st : DisplayState D) (scale : Rat) (p : Rat × Rat) : Rat × Rat :=
  (scale * (st.zoom * p.1 + st.panX), scale * (st.zoom * p.2 + st.panY))

/-- Rendered output: device positions of the points of the frame at the state's time. -/
def renderAt {D : Type} (frame : D → Rat → List (Rat × Rat)) (st : DisplayState D) (scale : Rat) :
    List (Rat × Rat) :=
  (frame st.doc st.time).map (project st scale)

def displayed {D : Type} (frame : D → Rat → List (Rat × Rat)) (st : DisplayState D) :=
  renderAt frame st 1

def hardcopy {D : Type} (frame : D → Rat → List (Rat × Rat)) (st : DisplayState D) (ps : Rat) :=
  renderAt frame st ps

/-- The hardcopy is the displayed picture (same view, frame and document) scaled to the
  printer: every printed point is the displayed point times the printer scale. -/
theorem hardcopy_matches_display {D : Type} (frame : D → Rat → List (Rat × Rat))
    (st : DisplayState D) (ps : Rat) :
    hardcopy frame st ps = (displayed frame st).map fun q => (ps * q.1, ps * q.2) := by
  simp only [hardcopy, displayed, renderAt, List.map_map]
  apply List.map_congr_left
  intro q _
  simp only [Function.comp, project, Prod.mk.injEq]; constructor <;> grind

/-- Zooming, pausing at a time, or mutating the document is reflected in the hardcopy. -/
theorem hardcopy_follows_changes {D : Type} (frame : D → Rat → List (Rat × Rat))
    (st : DisplayState D) (ps z t : Rat) (d : D) :
    hardcopy frame { st with zoom := z } ps = (frame st.doc st.time).map
      (fun p => (ps * (z * p.1 + st.panX), ps * (z * p.2 + st.panY))) ∧
    hardcopy frame { st with time := t } ps = (frame st.doc t).map (project st ps) ∧
    hardcopy frame { st with doc := d } ps = (frame d st.time).map (project st ps) :=
  ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``static_ignores_animation_and_script, .spec, "Spec/Implnote",
      "spec:implnote.html#PrintingImplementationNotes", "-",
      ["implnote.PrintingImplementationNotes#4"],
      "Static devices ignore animation and script elements and render the rest unchanged."⟩,
    ⟨``hardcopy_matches_display, .spec, "Spec/Implnote", "spec:implnote.html#PrintingImplementationNotes",
      "-", ["implnote.PrintingImplementationNotes#1", "implnote.PrintingImplementationNotes#2",
       "implnote.PrintingImplementationNotes#3"],
      "A hardcopy shows the displayed view, paused animation frame and script-modified document."⟩,
    ⟨``hardcopy_follows_changes, .spec, "Spec/Implnote", "spec:implnote.html#PrintingImplementationNotes",
      "-", ["implnote.PrintingImplementationNotes#1", "implnote.PrintingImplementationNotes#2",
       "implnote.PrintingImplementationNotes#3"],
      "Zooming, pausing or scripting before printing changes the hardcopy accordingly."⟩ ]

end SvgSkiaLean.Spec.Implnote.PrintingImplementationNotes
