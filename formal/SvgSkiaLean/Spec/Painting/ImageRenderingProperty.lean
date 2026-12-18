import SvgSkiaLean.Spec.Painting.ColorRenderingProperty

/-!
  # SVG 1.1 §11.7.5 `image-rendering`: optimizeSpeed

  With `optimizeSpeed` the user agent emphasises rendering speed over quality: it uses the
  fastest resampling algorithm among those that are at least as good as nearest-neighbour.
-/

namespace SvgSkiaLean.Spec.Painting.ImageRenderingProperty

open SvgSkiaLean.Spec.Painting.ColorRenderingProperty (pick pick_minimal)

structure Resampler where
  name : String
  cost : Nat
  /-- quality rank: 0 below nearest-neighbour, 1 nearest, 2 bilinear, 3 bicubic -/
  rank : Nat
  deriving DecidableEq, Repr

def nearest : Resampler := ⟨"nearest neighbour", 1, 1⟩

/-- `optimizeSpeed`: cheapest admissible algorithm; nearest-neighbour is always admissible. -/
def chooseSpeed (rs : List Resampler) : Resampler :=
  pick (·.cost) nearest (rs.filter (1 ≤ ·.rank))

theorem optimize_speed_resampling (rs : List Resampler) :
    1 ≤ (chooseSpeed rs).rank ∧ (chooseSpeed rs).cost ≤ nearest.cost ∧
    ∀ r ∈ rs, 1 ≤ r.rank → (chooseSpeed rs).cost ≤ r.cost := by
  have h := pick_minimal (·.cost) (rs.filter (1 ≤ ·.rank)) nearest
  refine ⟨?_, h.2.1, fun r hr hk => h.2.2 r (List.mem_filter.mpr ⟨hr, by simpa using hk⟩)⟩
  rcases h.1 with h1 | h1
  · simp only [chooseSpeed]; rw [h1]; decide
  · have := (List.mem_filter.mp h1).2; simpa [chooseSpeed] using this

theorem below_nearest_never_chosen :
    chooseSpeed [⟨"skip pixels", 0, 0⟩, ⟨"bilinear", 3, 2⟩] = nearest := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:painting.html#ImageRenderingProperty"
  [ ⟨``optimize_speed_resampling, .spec, "Spec/Painting", a, "-",
      ["painting.ImageRenderingProperty#6", "painting.ImageRenderingProperty#7"],
      "optimizeSpeed takes the fastest resampler that is at least nearest-neighbour quality."⟩,
    ⟨``below_nearest_never_chosen, .spec, "Spec/Painting", a, "-", ["painting.ImageRenderingProperty#7"],
      "A faster algorithm worse than nearest-neighbour is never chosen."⟩ ]

end SvgSkiaLean.Spec.Painting.ImageRenderingProperty
