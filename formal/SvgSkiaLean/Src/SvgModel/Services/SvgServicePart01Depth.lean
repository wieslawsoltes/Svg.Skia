import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/SvgService.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServicePart01Depth

/-- `GetSystemLanguageTag`: a blank culture name has no tag; otherwise `_` becomes `-`. -/
def languageTag (name : List Char) (blank : Bool) : Option (List Char) :=
  if blank then none else some (name.map fun c => if c = '_' then '-' else c)

theorem language_tag_spec (name : List Char) (blank : Bool) :
    (languageTag name blank = none ↔ blank = true) ∧
    ∀ t, languageTag name blank = some t → t.length = name.length ∧ '_' ∉ t := by
  refine ⟨by cases blank <;> simp [languageTag], ?_⟩
  intro t h
  cases blank <;> simp [languageTag] at h
  subst h
  refine ⟨by simp, ?_⟩
  simp only [List.mem_map, not_exists, not_and]
  intro c _ hc
  by_cases h : c = '_' <;> simp [h] at hc <;> simp_all

inductive Kind
  | anchor | definitionList | missingGlyph | glyph | group | marker | mask | pattern | fragment
  | switch | symbol | circle | ellipse | image | line | path | polyline | polygon | rectangle
  | text | use | other
  deriving DecidableEq

def isContainer : Kind → Bool
  | .anchor | .definitionList | .missingGlyph | .glyph | .group | .marker | .mask | .pattern
  | .fragment | .switch | .symbol => true
  | _ => false

def isKnown : Kind → Bool
  | .anchor | .circle | .ellipse | .fragment | .group | .image | .line | .path | .polyline
  | .polygon | .rectangle | .switch | .text | .use => true
  | _ => false

theorem container_spec (k : Kind) :
    isContainer k = true ↔ k ∈ [Kind.anchor, .definitionList, .missingGlyph, .glyph, .group, .marker,
      .mask, .pattern, .fragment, .switch, .symbol] := by
  cases k <;> decide

theorem known_spec (k : Kind) :
    isKnown k = true ↔ k ∈ [Kind.anchor, .circle, .ellipse, .fragment, .group, .image, .line, .path,
      .polyline, .polygon, .rectangle, .switch, .text, .use] := by
  cases k <;> decide

/-- Known containers are exactly the structural elements that also render. -/
theorem known_container_exact (k : Kind) :
    (isContainer k && isKnown k) = true ↔ k ∈ [Kind.anchor, .group, .fragment, .switch] := by
  cases k <;> decide

inductive ImageRoute | blocked | dataUri | relative | disabled | web deriving DecidableEq

/-- `GetImage` route selection after the URI is resolved. -/
def imageRoute (policyAllows absolute isData resolveAllowed : Bool) : ImageRoute :=
  if !policyAllows then .blocked
  else if absolute && isData then .dataUri
  else if !absolute then .relative
  else if !resolveAllowed then .disabled
  else .web

theorem image_route_spec (p a d r : Bool) :
    (imageRoute p a d r = .web ↔ p = true ∧ a = true ∧ d = false ∧ r = true) ∧
    (imageRoute p a d r = .dataUri ↔ p = true ∧ a = true ∧ d = true) ∧
    (p = false → imageRoute p a d r = .blocked) := by
  cases p <;> cases a <;> cases d <;> cases r <;> decide

inductive Loader | none | svg | svgz | image deriving DecidableEq

/-- `GetImageFromWeb` (fixed): SVG-ish responses are buffered and the gzip magic decides. -/
def webLoader (streamNull svgMime isSvg isSvgz gzipPayload : Bool) : Loader :=
  if streamNull then .none
  else if svgMime || isSvg || isSvgz then (if gzipPayload then .svgz else .svg)
  else .image

theorem web_loader_spec (n m s z g : Bool) :
    (webLoader n m s z g = .svgz ↔ n = false ∧ (m = true ∨ s = true ∨ z = true) ∧ g = true) ∧
    (webLoader n m s z g = .image ↔ n = false ∧ m = false ∧ s = false ∧ z = false) := by
  cases n <;> cases m <;> cases s <;> cases z <;> cases g <;> decide

/-- Regression for the fix: a gzip `.svgz` served as `image/svg+xml` is decompressed,
    never parsed as plain XML. -/
theorem svgz_as_svg_mime_decompressed (isSvg isSvgz : Bool) :
    webLoader false true isSvg isSvgz true = .svgz := by
  cases isSvg <;> cases isSvgz <;> decide

/-- `GetImageFromDataUri` loader choice from the parsed header. -/
def dataLoader (svgMime imageMime base64 compressed : Bool) : Loader :=
  if svgMime then (if base64 && compressed then .svgz else .svg)
  else if imageMime then (if base64 && compressed then .svgz else .image)
  else .none

theorem data_loader_spec (sv im b c : Bool) :
    (dataLoader sv im b c = .none ↔ sv = false ∧ im = false) ∧
    (dataLoader sv im b c = .svgz ↔ (sv = true ∨ im = true) ∧ b = true ∧ c = true) ∧
    (b = false → dataLoader sv im b c ≠ .svgz) := by
  cases sv <;> cases im <;> cases b <;> cases c <;> decide

/-- Header split: a leading `type/subtype` entry is the MIME type, a trailing `base64` flag. -/
def splitHeader (hs : List String) (hasSlash : String → Bool) : Option String × Bool × List String :=
  let (mime, rest) := match hs with
    | h :: t => if hasSlash h then (some h, t) else (none, hs)
    | [] => (none, [])
  match rest.getLast? with
  | some "base64" => (mime, true, rest.dropLast)
  | _ => (mime, false, rest)

theorem split_header_params_shorter (hs : List String) (hasSlash : String → Bool) :
    (splitHeader hs hasSlash).2.2.length ≤ hs.length := by
  unfold splitHeader
  cases hs with
  | nil => simp
  | cons h t =>
    by_cases hh : hasSlash h = true
    · simp only [hh, ↓reduceIte]
      split <;> simp <;> omega
    · simp only [hh, Bool.false_eq_true, ↓reduceIte]
      split <;> simp

/-- `GetEffectiveDocumentLoadOptions`: a document uses itself, other elements their owner. -/
def effectiveDocument {α : Type} (self : Option α) (owner : Option α) : Option α :=
  match self with
  | some d => some d
  | none => owner

theorem effective_document_spec {α : Type} (self owner : Option α) :
    effectiveDocument self owner = self.or owner := by
  cases self <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService.Part01"
  let f := "src/Svg.Model/Services/SvgService.Part01.cs"
  [ ⟨``language_tag_spec, .impl, s, f, "L144-L150", [], "Blank culture names give no tag; other names keep length and lose every '_'."⟩,
    ⟨``container_spec, .impl, s, f, "L171-L188", [], "IsContainerElement accepts exactly the eleven container element types."⟩,
    ⟨``known_spec, .impl, s, f, "L190-L210", [], "IsKnownElement accepts exactly the fourteen rendered element types."⟩,
    ⟨``known_container_exact, .impl, s, f, "L171-L210", [], "Known containers are a, g, svg and switch."⟩,
    ⟨``image_route_spec, .impl, s, f, "L278-L316", [], "The resource policy blocks first; only absolute non-data URIs with resolving enabled go to the web."⟩,
    ⟨``web_loader_spec, .impl, s, f, "L323-L359", [], "SVG-ish web responses decompress exactly when the payload is gzip."⟩,
    ⟨``svgz_as_svg_mime_decompressed, .impl, s, f, "L323-L359", [], "A gzip .svgz served as image/svg+xml is decompressed."⟩,
    ⟨``data_loader_spec, .impl, s, f, "L362-L465", [], "Data URIs load as SVG, SVGZ (base64 and compressed) or image; other MIME types load nothing."⟩,
    ⟨``split_header_params_shorter, .impl, s, f, "L362-L465", [], "Header parameters never outnumber the header entries."⟩,
    ⟨``effective_document_spec, .impl, s, f, "L583-L587", [], "A document is its own load-options source, else its owner document."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServicePart01Depth
