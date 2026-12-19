import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.7.2 `color-rendering`: speed versus quality

  A rendering hint is modelled as the choice among available implementation strategies, each
  with a cost (rendering time) and an error (colour precision loss). `optimizeSpeed` picks a
  cheapest strategy, emphasising speed over quality, and so may give up the precision of
  `color-interpolation-filters: linearRGB`; `optimizeQuality` picks a most precise one. The
  generic `pick` (first minimiser of a measure) is reused by the other rendering hints.
-/

namespace SvgSkiaLean.Spec.Painting.ColorRenderingProperty

/-- First minimiser of `f` among `best :: cs`. -/
def pick {α : Type} (f : α → Nat) : α → List α → α
  | best, [] => best
  | best, c :: cs => pick f (if f c < f best then c else best) cs

theorem pick_minimal {α : Type} (f : α → Nat) : ∀ (cs : List α) (best : α),
    (pick f best cs = best ∨ pick f best cs ∈ cs) ∧
    f (pick f best cs) ≤ f best ∧ ∀ c ∈ cs, f (pick f best cs) ≤ f c
  | [], best => ⟨Or.inl rfl, Nat.le_refl _, by simp⟩
  | c :: cs, best => by
    simp only [pick]
    have ih := pick_minimal f cs (if f c < f best then c else best)
    have hb : f (if f c < f best then c else best) ≤ f best ∧
        f (if f c < f best then c else best) ≤ f c := by split <;> omega
    refine ⟨?_, Nat.le_trans ih.2.1 hb.1, fun x hx => ?_⟩
    · rcases ih.1 with h | h
      · rw [h]; split
        · exact Or.inr (by simp)
        · exact Or.inl rfl
      · exact Or.inr (by simp [h])
    · rcases List.mem_cons.mp hx with rfl | hx
      · exact Nat.le_trans ih.2.1 hb.2
      · exact ih.2.2 x hx

structure Strategy where
  name : String
  cost : Nat
  error : Nat
  deriving DecidableEq, Repr

inductive ColorRendering | auto | optimizeSpeed | optimizeQuality
  deriving DecidableEq, Repr

def choose (v : ColorRendering) (s : Strategy) (ss : List Strategy) : Strategy :=
  match v with
  | .optimizeSpeed => pick (·.cost) s ss
  | _ => pick (·.error) s ss

theorem optimize_speed_fastest (s : Strategy) (ss : List Strategy) :
    ∀ c ∈ s :: ss, (choose .optimizeSpeed s ss).cost ≤ c.cost := by
  intro c hc
  have h := pick_minimal (·.cost) ss s
  rcases List.mem_cons.mp hc with rfl | hc
  · exact h.2.1
  · exact h.2.2 c hc

/-- Exact linearRGB interpolation versus a cheaper sRGB-space approximation. -/
def linearRgb : Strategy := ⟨"linearRGB", 3, 0⟩
def srgbApprox : Strategy := ⟨"sRGB approximation", 1, 5⟩

theorem speed_may_sacrifice_linear_rgb :
    choose .optimizeSpeed linearRgb [srgbApprox] = srgbApprox ∧
    0 < (choose .optimizeSpeed linearRgb [srgbApprox]).error ∧
    choose .optimizeQuality linearRgb [srgbApprox] = linearRgb := by decide

/-- Whenever a cheaper colour strategy than exact linearRGB is available, `optimizeSpeed`
  gives up linearRGB precision for it: the chosen strategy is strictly faster. -/
theorem speed_over_linear_rgb (ss : List Strategy) (h : ∃ c ∈ ss, c.cost < linearRgb.cost) :
    (choose .optimizeSpeed linearRgb ss).cost < linearRgb.cost ∧
    choose .optimizeSpeed linearRgb ss ≠ linearRgb := by
  obtain ⟨c, hc, hlt⟩ := h
  have := optimize_speed_fastest linearRgb ss c (List.mem_cons_of_mem _ hc)
  exact ⟨by omega, fun e => by rw [e] at this; omega⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:painting.html#ColorRenderingProperty"
  [ ⟨``speed_over_linear_rgb, .spec, "Spec/Painting", a, "-", ["painting.ColorRenderingProperty#1"],
      "Given any faster colour strategy, optimizeSpeed sacrifices linearRGB precision for speed."⟩,
    ⟨``optimize_speed_fastest, .spec, "Spec/Painting", a, "-", ["painting.ColorRenderingProperty#3"],
      "color-rendering optimizeSpeed selects a fastest colour strategy (speed over quality)."⟩,
    ⟨``speed_may_sacrifice_linear_rgb, .spec, "Spec/Painting", a, "-",
      ["painting.ColorRenderingProperty#1"],
      "Optimising for speed may give up linearRGB interpolation precision."⟩ ]

end SvgSkiaLean.Spec.Painting.ColorRenderingProperty
