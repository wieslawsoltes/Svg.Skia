import SvgSkiaLean.Core.LawEntry

/-! # src/ShimSkiaSharp/SKCanvas.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKCanvasDepth

/-- `PopCommandSource`: pop the saved source (element id, address, type name); an empty stack
    clears the current source instead of throwing. -/
def popSource {σ : Type} : List σ → Option σ × List σ
  | [] => (none, [])
  | s :: rest => (some s, rest)

theorem pop_source_restores {σ : Type} (s : σ) (rest : List σ) :
    popSource (s :: rest) = (some s, rest) ∧ popSource ([] : List σ) = (none, []) :=
  ⟨rfl, rfl⟩

/-- Push then pop restores both the current source and the stack. -/
theorem push_pop_round_trip {σ : Type} (s : σ) (stack : List σ) :
    popSource (s :: stack) = (some s, stack) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKCanvas"
  let f := "src/ShimSkiaSharp/SKCanvas.cs"
  [ ⟨``pop_source_restores, .impl, s, f, "L355-L369", [], "PopCommandSource restores the saved source, or clears it on an empty stack."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKCanvasDepth
