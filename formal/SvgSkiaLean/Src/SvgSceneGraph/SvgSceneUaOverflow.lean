import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.cs — default `overflow` of viewport elements

  SVG 1.1 §6.11 (user agent style sheet): `svg, symbol, image, marker, pattern, foreignObject
  { overflow: hidden }` — and the behaviour must be supported even without CSS.

  The compiler applies this without a style sheet: `SvgFragment.Overflow` and the `symbol`
  branch default to `SvgOverflow.Hidden`, `TryGetSpecifiedOverflow` (markers) returns `Hidden`
  when nothing is specified, `SvgPatternPaintStateResolver` uses `firstOverflow ?? Hidden`, and
  an `image` node is always clipped to its viewport (`node.Clip = … ?? destClip`). A viewport clip
  is set unless the overflow is `visible`, `auto` or `inherit`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneUaOverflow

inductive Overflow | visible | auto | inherit | hidden | scroll
  deriving DecidableEq, Repr

inductive Kind | svg | symbol | marker | pattern
  deriving DecidableEq, Repr

/-- The overflow used when the author specified none (for every viewport kind). -/
def uaDefault (_k : Kind) : Overflow := .hidden

/-- Whether the viewport clip is applied. -/
def clips (o : Overflow) : Bool :=
  match o with
  | .visible | .auto | .inherit => false
  | _ => true

def effective (k : Kind) (specified : Option Overflow) : Overflow := specified.getD (uaDefault k)

/-- Without an author `overflow`, `svg`, `symbol`, `marker` and `pattern` clip to their viewport
    (the UA style sheet's `overflow: hidden`), with no CSS involved. -/
theorem ua_overflow_hidden (k : Kind) : clips (effective k none) = true := by
  cases k <;> rfl

/-- An author value still overrides the UA default. -/
theorem author_overflow_wins (k : Kind) (o : Overflow) : effective k (some o) = o := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  [ ⟨``ua_overflow_hidden, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs", "L364-L374",
      ["styling.UAStyleSheet#1", "styling.UAStyleSheet#2", "property.overflow"],
      "Viewport elements default to overflow:hidden and clip without any style sheet."⟩,
    ⟨``author_overflow_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part06.cs", "L511-L534", ["styling.UAStyleSheet"],
      "An author overflow value overrides the UA default."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneUaOverflow
