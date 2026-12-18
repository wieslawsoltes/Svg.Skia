import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — `GetImage`, `GetImageFromDataUri`; feImage dispatch

  SVG 1.1 §17.1.4: `image` and `feImage` may reference any local or non-local resource; the
  Conforming SVG Viewer rules (§G.7) require base64 `data:` URLs wherever whole documents (raster
  images, SVG documents, fonts, colour profiles) may be referenced.

  * `GetImage` resolves the reference against the base URI, then: a `data:` URI goes to
    `GetImageFromDataUri`; an absolute URI is loaded (`GetImageFromWeb`: `.svg`/`.svgz` or an SVG
    MIME type → `LoadSvg`/`LoadSvgz`, anything else → `LoadImage`).
  * `GetImageFromDataUri` splits the header at `;`; a final `base64` token (any case) selects
    `Convert.FromBase64String`; `image/svg+xml` → SVG document (gzip/zlib → SVGZ), `image/*` →
    raster image; non-base64 payloads are percent-decoded.
  * `SvgSceneFilterContext.CreateImage` (feImage) first renders a local `#fragment` element
    (`TryCreateLocalFragmentImage`), otherwise uses `GetImage` (raster or SVG document); anything
    else yields a transparent black image.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceImageResources

inductive Mime | svg | image | other
  deriving DecidableEq, Repr

inductive Loaded | svgDocument | rasterImage | nothing
  deriving DecidableEq, Repr

/-- `GetImageFromDataUri`: (mime, base64?) → decoder and result kind. -/
def dataUri (mime : Mime) (base64 : Bool) : Loaded × Bool :=
  match mime with
  | .svg => (.svgDocument, base64)
  | .image => (.rasterImage, base64)
  | .other => (.nothing, false)

/-- Base64 `data:` URLs of SVG documents and raster images are decoded and loaded. -/
theorem base64_data_urls_supported :
    dataUri .svg true = (.svgDocument, true) ∧ dataUri .image true = (.rasterImage, true) := by
  decide

/-- `GetImage` for a resolved absolute reference: `data:` → data decoder, otherwise loaded by
    extension/MIME type. -/
inductive UriKind | data (m : Mime) (b64 : Bool) | external (svgExtOrMime : Bool) | unresolved

def getImage : UriKind → Loaded
  | .data m b => (dataUri m b).1
  | .external true => .svgDocument
  | .external false => .rasterImage
  | .unresolved => .nothing

/-- `image` can reference non-local raster images, non-local SVG documents and `data:` resources. -/
theorem image_references_any_resource :
    getImage (.external false) = .rasterImage ∧ getImage (.external true) = .svgDocument ∧
    getImage (.data .image true) = .rasterImage ∧ getImage (.data .svg false) = .svgDocument := by
  decide

/-- `feImage`: a local fragment renders the referenced element; other references go through
    `GetImage`; failures give transparent black (no error). -/
inductive FeImageResult | element | raster | document | transparentBlack
  deriving DecidableEq, Repr

def feImage (localFragment : Bool) (k : UriKind) : FeImageResult :=
  if localFragment then .element else
  match getImage k with
  | .rasterImage => .raster
  | .svgDocument => .document
  | .nothing => .transparentBlack

theorem fe_image_references_any_resource :
    feImage true .unresolved = .element ∧ feImage false (.external false) = .raster ∧
    feImage false (.external true) = .document ∧ feImage false (.data .image true) = .raster ∧
    feImage false .unresolved = .transparentBlack := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  [ ⟨``base64_data_urls_supported, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L359-L464",
      ["conform.ConformingSVGViewers#13", "struct.ImageElement"],
      "Base64 data: URLs of SVG documents and raster images are decoded and loaded."⟩,
    ⟨``image_references_any_resource, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L278-L357",
      ["linking.processingIRI#13", "struct.ImageElement"],
      "image may reference raster images, SVG documents and data: resources."⟩,
    ⟨``fe_image_references_any_resource, .impl, "Svg.SceneGraph/SvgSceneFilterContext",
      "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L81-L105",
      ["linking.processingIRI#10", "filters.feImageElement"],
      "feImage may reference local elements, raster images and SVG documents."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceImageResources
