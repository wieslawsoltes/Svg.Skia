import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs — gradients without stops paint as `none`

  SVG 1.1 §13.2.4: "If no stops are defined, then painting shall occur as if 'none' were
  specified as the paint style." `TryApplyPaintServer` checks `HasNoGradientStops` (no element of
  the `xlink:href` chain has a stop) before anything else and returns `false` (nothing painted)
  without consulting the `url(...)` fallback colour, which only replaces unusable references.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneGradientNoStops

/-- `HasNoGradientStops` over the stop counts of the linked gradient chain. -/
def hasNoStops (chain : List Nat) : Bool := chain.all (· == 0)

inductive Painted | nothing | gradient | fallback (color : Nat)
  deriving DecidableEq, Repr

/-- The gradient branch of `TryApplyPaintServer` (`shaderOk` = a shader could be built). -/
def applyGradient (chain : List Nat) (fallback : Option Nat) (shaderOk : Bool) : Painted :=
  if hasNoStops chain then .nothing
  else if shaderOk then .gradient
  else match fallback with | some c => .fallback c | none => .nothing

/-- A gradient without stops paints nothing, whatever fallback colour is given. -/
theorem no_stops_paints_none (chain : List Nat) (fallback : Option Nat) (shaderOk : Bool)
    (h : ∀ n ∈ chain, n = 0) : applyGradient chain fallback shaderOk = .nothing := by
  have : hasNoStops chain = true := by simp [hasNoStops]; exact h
  simp [applyGradient, this]

/-- Stops inherited through `xlink:href` count: one stop anywhere in the chain is enough. -/
theorem inherited_stops_count (chain : List Nat) (n : Nat) (hn : 0 < n) (h : n ∈ chain) :
    hasNoStops chain = false := by
  simp [hasNoStops]; exact ⟨n, h, by omega⟩

/-- `fill="url(#empty) red"` with a stopless gradient paints nothing (it used to paint red). -/
theorem fallback_not_used_vector : applyGradient [0, 0] (some 0xff0000) false = .nothing := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  [ ⟨``no_stops_paints_none, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L460-L470", ["pservers.GradientStops#1", "pservers.GradientStops"],
      "A gradient without stops paints as none; the url() fallback is not used."⟩,
    ⟨``inherited_stops_count, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L245-L257", ["pservers.GradientStops#1", "attribute.xlink:href"],
      "HasNoGradientStops looks through the whole xlink:href chain."⟩,
    ⟨``fallback_not_used_vector, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L460-L470", ["pservers.GradientStops#1"],
      "Concrete vector: url(#stopless) red paints nothing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneGradientNoStops
