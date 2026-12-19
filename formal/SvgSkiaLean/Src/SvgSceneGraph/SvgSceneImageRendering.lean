import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs, src/Svg.Custom/Compatibility/SvgComputedStyle.cs — `image-rendering`

  `image-rendering` is an inherited property (SVG 1.1 §11.7.5). CSS Images 3, adopted by SVG 2, adds
  `pixelated` and `crisp-edges`, which scale raster images with nearest-neighbour sampling. Chrome
  does so, and renders `auto`, `optimizeSpeed` and `optimizeQuality` alike, all smooth.
  `SvgComputedStyleMetadata.ImageRendering` makes the property inherited and validated, and
  `GetImageFilterQuality` picks the sampling for direct raster images (`SKFilterQuality.None`,
  replayed as nearest-neighbour, or `High`). All six variants below were compared against Chrome.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneImageRendering

inductive Keyword | auto | optimizeSpeed | optimizeQuality | smooth | highQuality | pixelated | crispEdges
  deriving DecidableEq

inductive Sampling | nearest | smooth
  deriving DecidableEq

/-- `IsNearestNeighbourImageRendering`. -/
def nearestKeyword : Keyword → Bool
  | .pixelated | .crispEdges => true
  | _ => false

/-- Computed value: the element's own declaration, else the parent's (inherited), else `auto`. -/
def computed (own : Option Keyword) (parent : Option Keyword) : Keyword := own.getD (parent.getD .auto)

/-- `GetImageFilterQuality`. -/
def sampling (k : Keyword) : Sampling := if nearestKeyword k then .nearest else .smooth

theorem pixelated_is_nearest : sampling .pixelated = .nearest := rfl
theorem crisp_edges_is_nearest : sampling .crispEdges = .nearest := rfl

/-- Everything except the two CSS Images keywords stays smooth (Chrome renders optimizeSpeed smooth too). -/
theorem other_keywords_smooth (k : Keyword) (h : k ≠ .pixelated) (h' : k ≠ .crispEdges) : sampling k = .smooth := by
  cases k <;> simp_all [sampling, nearestKeyword]

theorem initial_value_smooth : sampling (computed none none) = .smooth := rfl

/-- The property is inherited: an image without its own value samples like its ancestor says. -/
theorem inherited_from_ancestor (parent : Keyword) : sampling (computed none (some parent)) = sampling parent := rfl

/-- An own declaration wins over the inherited one. -/
theorem own_value_wins (own parent : Keyword) : computed (some own) (some parent) = own := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs"
  let r := ["property.image-rendering"]
  [ ⟨``pixelated_is_nearest, .impl, s, f, "L48-L51", r, "pixelated samples nearest-neighbour (Chrome)."⟩,
    ⟨``other_keywords_smooth, .impl, s, f, "L48-L51", r, "Other keywords stay smooth (Chrome)."⟩,
    ⟨``crisp_edges_is_nearest, .impl, s, f, "L53-L58", r, "crisp-edges samples nearest-neighbour."⟩,
    ⟨``initial_value_smooth, .impl, s, f, "L60-L82", r, "Direct images default to smooth sampling."⟩,
    ⟨``inherited_from_ancestor, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L620-L687", r,
      "image-rendering is an inherited computed property."⟩,
    ⟨``own_value_wins, .impl, "Svg.Custom/SvgComputedStyle", "src/Svg.Custom/Compatibility/SvgComputedStyle.cs", "L620-L687", r,
      "An element's own image-rendering wins over the inherited value."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneImageRendering
