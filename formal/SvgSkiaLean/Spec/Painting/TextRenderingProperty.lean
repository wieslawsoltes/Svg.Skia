import SvgSkiaLean.Spec.Painting.ColorRenderingProperty

/-!
  # SVG 1.1 §11.7.4 `text-rendering`: optimizeSpeed and geometricPrecision

  Text rasterisation strategies have a cost, a legibility loss and a geometric error.
  `optimizeSpeed` emphasises speed over legibility and geometric precision (a cheapest
  strategy); `geometricPrecision` emphasises geometric precision over legibility and speed
  (a strategy of least geometric error, e.g. unhinted outlines at fractional positions).
-/

namespace SvgSkiaLean.Spec.Painting.TextRenderingProperty

open SvgSkiaLean.Spec.Painting.ColorRenderingProperty (pick pick_minimal)

structure TextStrategy where
  name : String
  cost : Nat
  legibilityLoss : Nat
  geometricError : Nat
  deriving DecidableEq, Repr

inductive TextRendering | auto | optimizeSpeed | optimizeLegibility | geometricPrecision
  deriving DecidableEq, Repr

def choose (v : TextRendering) (s : TextStrategy) (ss : List TextStrategy) : TextStrategy :=
  match v with
  | .optimizeSpeed => pick (·.cost) s ss
  | .geometricPrecision => pick (·.geometricError) s ss
  | _ => pick (·.legibilityLoss) s ss

theorem text_rendering_priorities (s : TextStrategy) (ss : List TextStrategy) :
    ∀ c ∈ s :: ss, (choose .optimizeSpeed s ss).cost ≤ c.cost ∧
      (choose .geometricPrecision s ss).geometricError ≤ c.geometricError := by
  intro c hc
  have h1 := pick_minimal (·.cost) ss s
  have h2 := pick_minimal (·.geometricError) ss s
  rcases List.mem_cons.mp hc with rfl | hc
  · exact ⟨h1.2.1, h2.2.1⟩
  · exact ⟨h1.2.2 c hc, h2.2.2 c hc⟩

def hinted : TextStrategy := ⟨"hinted, pixel-snapped", 2, 0, 3⟩
def unhinted : TextStrategy := ⟨"unhinted, fractional", 3, 1, 0⟩
def aliased : TextStrategy := ⟨"aliased bitmap", 1, 4, 4⟩

theorem text_rendering_example :
    choose .optimizeSpeed hinted [unhinted, aliased] = aliased ∧
    choose .geometricPrecision hinted [unhinted, aliased] = unhinted ∧
    choose .optimizeLegibility hinted [unhinted, aliased] = hinted := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:painting.html#TextRenderingProperty"
  [ ⟨``text_rendering_priorities, .spec, "Spec/Painting", a, "-",
      ["painting.TextRenderingProperty#2", "painting.TextRenderingProperty#4"],
      "optimizeSpeed minimises cost; geometricPrecision minimises geometric error."⟩,
    ⟨``text_rendering_example, .spec, "Spec/Painting", a, "-",
      ["painting.TextRenderingProperty#2", "painting.TextRenderingProperty#4"],
      "Each text-rendering keyword selects the strategy matching its stated priority."⟩ ]

end SvgSkiaLean.Spec.Painting.TextRenderingProperty
