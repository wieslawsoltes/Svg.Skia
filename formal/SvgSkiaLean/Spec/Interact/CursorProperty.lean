import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.8.1 The `cursor` property

  `cursor: [<funciri>,]* <generic>`. The user agent tries the user-defined cursors in order
  and uses the first one it can handle; if it can handle none, it uses the generic cursor at
  the end of the list. SVG user agents must, in addition to CSS2, handle cursors defined by
  the SVG `cursor` element.
-/

namespace SvgSkiaLean.Spec.Interact.CursorProperty

inductive Generic | auto | crosshair | default | pointer | move | text | wait | help
  deriving DecidableEq, Repr

/-- What a cursor IRI designates. -/
inductive Ref | svgCursorElement (id : String) | external (url : String)
  deriving DecidableEq, Repr

inductive Cursor | custom (r : Ref) | generic (g : Generic)
  deriving DecidableEq, Repr

def resolveCursor (canHandle : Ref → Bool) (refs : List Ref) (g : Generic) : Cursor :=
  match refs.find? canHandle with
  | some r => .custom r
  | none => .generic g

theorem first_handleable_cursor (canHandle : Ref → Bool) (pre post : List Ref) (r : Ref)
    (g : Generic) (hpre : ∀ x ∈ pre, canHandle x = false) (hr : canHandle r = true) :
    resolveCursor canHandle (pre ++ r :: post) g = .custom r := by
  unfold resolveCursor
  rw [List.find?_append, List.find?_eq_none.mpr (by intro x hx; simp [hpre x hx])]
  simp [hr]

theorem generic_fallback (canHandle : Ref → Bool) (refs : List Ref) (g : Generic)
    (h : ∀ x ∈ refs, canHandle x = false) : resolveCursor canHandle refs g = .generic g := by
  unfold resolveCursor
  rw [List.find?_eq_none.mpr (by intro x hx; simp [h x hx])]

/-- An SVG user agent: handles every SVG `cursor` element plus what its platform supports. -/
def svgAgent (platform : String → Bool) : Ref → Bool
  | .svgCursorElement _ => true
  | .external u => platform u

theorem svg_cursor_elements_supported (platform : String → Bool) (id : String) (rest : List Ref)
    (g : Generic) :
    resolveCursor (svgAgent platform) (.svgCursorElement id :: rest) g = .custom (.svgCursorElement id) :=
  first_handleable_cursor _ [] rest _ g (by simp) rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Interact"
  let a := "spec:interact.html#CursorProperty"
  [ ⟨``first_handleable_cursor, .spec, s, a, "-", ["interact.CursorProperty#1", "property.cursor"],
      "Unhandleable cursors are skipped; the first handleable one in the list is used."⟩,
    ⟨``generic_fallback, .spec, s, a, "-", ["interact.CursorProperty#2"],
      "If no user-defined cursor can be handled, the trailing generic cursor is used."⟩,
    ⟨``svg_cursor_elements_supported, .spec, s, a, "-", ["interact.CursorProperty#3"],
      "SVG user agents handle cursors defined by SVG cursor elements."⟩ ]

end SvgSkiaLean.Spec.Interact.CursorProperty
