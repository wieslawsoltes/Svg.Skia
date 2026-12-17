import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # SVG 1.1 §16.8 Cursors: the `cursor` property and the `cursor` element

  `cursor: [<funciri> ,]* <keyword>` — the first loadable custom cursor is used, else the
  keyword (initial `auto`, inherited). A `cursor` element's hotspot `(x, y)` (default `(0,0)`)
  is the precise pointer position: the cursor image is drawn at `pointer - hotspot`.
-/

namespace SvgSkiaLean.Spec.Interact.Cursors
open SvgSkiaLean.Core.Models.Geometry

def cursorKeywords : List String :=
  ["auto", "crosshair", "default", "pointer", "move", "e-resize", "ne-resize", "nw-resize",
   "n-resize", "se-resize", "sw-resize", "s-resize", "w-resize", "text", "wait", "help"]

/-- Resolve a `cursor` value: first loadable IRI, else the fallback keyword. -/
def resolveCursor (loadable : String → Bool) (iris : List String) (keyword : String) : String :=
  (iris.find? loadable).getD keyword

theorem cursor_resolution :
    resolveCursor (fun i => i == "#c2") ["#c1", "#c2"] "pointer" = "#c2" ∧
    resolveCursor (fun _ => false) ["#c1"] "pointer" = "pointer" ∧
    cursorKeywords.length = 16 ∧ cursorKeywords.Nodup ∧ cursorKeywords.head? = some "auto" := by
  decide

/-- Where the cursor image is drawn for a pointer position and hotspot. -/
def cursorImageOrigin (pointer hotspot : Point) : Point := ⟨pointer.x - hotspot.x, pointer.y - hotspot.y⟩

theorem hotspot_alignment (p : Point) (hx hy : Rat) :
    cursorImageOrigin p ⟨0, 0⟩ = p ∧
    (cursorImageOrigin p ⟨hx, hy⟩).x + hx = p.x ∧ (cursorImageOrigin p ⟨hx, hy⟩).y + hy = p.y := by
  obtain ⟨x, y⟩ := p
  simp only [cursorImageOrigin, Point.mk.injEq]; refine ⟨⟨?_, ?_⟩, ?_, ?_⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Interact"
  [ ⟨``cursor_resolution, .spec, s, "spec:interact.html#CursorProperty", "-",
      ["interact.CursorProperty", "property.cursor", "interact.Cursors", "interact.CursorIntro"],
      "cursor uses the first loadable custom cursor, else the keyword (16 keywords, default auto)."⟩,
    ⟨``hotspot_alignment, .spec, s, "spec:interact.html#CursorElement", "-",
      ["interact.CursorElement", "element.cursor", "interact.InterfaceSVGCursorElement",
       "interact.DOMInterfaces", "attribute.x", "attribute.y"],
      "The cursor hotspot (x,y), default (0,0), is aligned with the pointer position."⟩ ]

end SvgSkiaLean.Spec.Interact.Cursors
