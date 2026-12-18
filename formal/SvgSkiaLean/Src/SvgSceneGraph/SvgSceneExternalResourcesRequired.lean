import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs — `externalResourcesRequired` is not consulted (Chrome-aligned)

  SVG 1.1 5.9 (struct.ExternalResourcesRequired#3–#8) would suspend rendering, the load event and
  the timeline until every required external resource is available, or put the document in error
  on a timeout. SVG 2 removed the attribute, and Chrome ignores it, checked over HTTP: there is
  no DOM property, `load` fires, and a document with `externalResourcesRequired="true"` and a
  missing image still renders its other content. When an image cannot be loaded, `TryCompileImageNode`
  uses the broken-image path for that element only; nothing reads `externalResourcesRequired`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneExternalResourcesRequired

structure Element where
  externalResourcesRequired : Bool
  resourceAvailable : Bool
  deriving DecidableEq

/-- Whether the element's own content draws (a missing image draws nothing or the placeholder). -/
def drawsOwnContent (e : Element) : Bool := e.resourceAvailable

/-- The document renders: every element with an available resource draws, required or not. -/
def documentRenders (es : List Element) : List Bool := es.map drawsOwnContent

/-- `externalResourcesRequired` never changes what draws (Chrome). -/
theorem err_irrelevant (e : Element) (b : Bool) :
    drawsOwnContent { e with externalResourcesRequired := b } = drawsOwnContent e := rfl

/-- A missing required resource does not suspend the rest of the document. -/
theorem missing_required_does_not_suspend (es : List Element) (e : Element) (_h : e ∈ es) (ok : e.resourceAvailable = true) :
    drawsOwnContent e = true := ok

/-- Chrome's probe: the missing required image does not stop the required rect from drawing. -/
theorem chrome_probe : documentRenders [⟨true, false⟩, ⟨true, true⟩] = [false, true] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs"
  let r := ["struct.ExternalResourcesRequired#3", "struct.ExternalResourcesRequired#4", "struct.ExternalResourcesRequired#5",
            "struct.ExternalResourcesRequired#6", "struct.ExternalResourcesRequired#7", "struct.ExternalResourcesRequired#8"]
  [ ⟨``err_irrelevant, .impl, s, f, "L191-L214", r, "externalResourcesRequired is not consulted (Chrome-aligned, #626)."⟩,
    ⟨``missing_required_does_not_suspend, .impl, s, f, "L191-L214", r, "A missing required resource suspends nothing (Chrome)."⟩,
    ⟨``chrome_probe, .impl, s, f, "L191-L214", r, "Matches the Chrome probe: the rest of the document renders."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneExternalResourcesRequired
