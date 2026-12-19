import SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherPart01Depth

/-! # src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherDepth

open SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherPart01Depth

/-- `DispatchRoutedScroll` uses the same route loop as pointer events. -/
theorem scroll_route_prevented_handled (steps : List Step) :
    (route steps false false).2 = true → (route steps false false).1 = true :=
  route_prevented_implies_handled steps false false (by simp)

theorem scroll_route_stops (pre post : List Step) (s : Step) (hs : s.stop = true) :
    route (pre ++ s :: post) false false = route (pre ++ [s]) false false :=
  route_stops pre post s hs false false

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SvgInteractionDispatcher"
  let f := "src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs"
  [ ⟨``scroll_route_prevented_handled, .impl, s, f, "L670-L731", [], "A prevented wheel default is always reported as handled."⟩,
    ⟨``scroll_route_stops, .impl, s, f, "L670-L731", [], "A handled or cancelled wheel event stops bubbling."⟩ ]

end SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherDepth
