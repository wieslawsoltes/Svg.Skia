import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — reference lookup and reference identity

  `Decompress` picks the decoder for `.svgz` content (SVG 1.1 §G.3), `TryHexValue` decodes the
  hex digits of `%HH` escapes, `GetSameDocumentReference` / `GetExternalSvgReference` resolve
  IRI references (§5.3.2 IRI references), `LoadExternalSvgReferenceDocument` chooses the SVG
  loader for an external document, and `ReferenceKey` / `GetReferenceKey` give references an
  identity used for cycle detection.

  URIs are modelled by their parts; element lookups and hashes are parameters.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceReferenceIdentity

/-! ## Decompress (L63-L78) and TryHexValue (L108-L115) -/

inductive Kind where
  | gzip
  | zlib
  | rawDeflate
  deriving DecidableEq

/-- Bytes skipped before decoding, and whether the gzip decoder is used. -/
def decoderPlan : Kind → Nat × Bool
  | .gzip => (0, true)
  | .zlib => (2, false)
  | .rawDeflate => (0, false)

/-- Only zlib streams skip their two-byte header; only gzip uses the gzip decoder. -/
theorem decompress_plan :
    decoderPlan .zlib = (2, false) ∧ decoderPlan .gzip = (0, true) ∧ decoderPlan .rawDeflate = (0, false) :=
  ⟨rfl, rfl, rfl⟩

/-- `TryHexValue` on the UTF-16 code: `0-9`, `a-f`, `A-F`. -/
def hexOf (n : Nat) : Option Nat :=
  if 48 ≤ n ∧ n ≤ 57 then some (n - 48)
  else if 97 ≤ n ∧ n ≤ 102 then some (n - 87)
  else if 65 ≤ n ∧ n ≤ 70 then some (n - 55)
  else none

def tryHexValue (c : Char) : Option Nat := hexOf c.toNat

theorem hex_value_lt_16 (n v : Nat) (h : hexOf n = some v) : v < 16 := by
  unfold hexOf at h
  split at h
  · simp at h; omega
  · split at h
    · simp at h; omega
    · split at h
      · simp at h; omega
      · simp at h

theorem hex_value_examples :
    tryHexValue '7' = some 7 ∧ tryHexValue 'a' = some 10 ∧ tryHexValue 'F' = some 15 ∧
    tryHexValue 'g' = none ∧ tryHexValue '%' = none := by decide

/-! ## Same-document and external references (L219-L255) -/

def blank (s : String) : Bool := s.toList.all Char.isWhitespace

def stripHash (s : String) : String :=
  match s.toList with
  | '#' :: rest => String.ofList rest
  | _ => s

/-- `GetSameDocumentReference`: relative IRIs go through `GetElementById(uri)`, absolute ones
    look up their fragment (without `#`); a blank fragment finds nothing. -/
def sameDocumentReference (hasDoc absolute : Bool) (text fragment : String)
    (byUri byId : String → Option Nat) : Option Nat :=
  if !hasDoc then none
  else if !absolute then byUri text
  else if blank fragment then none
  else byId (stripHash fragment)

theorem same_document_blank_fragment (t : String) (u i : String → Option Nat) :
    sameDocumentReference true true t "" u i = none ∧ sameDocumentReference true true t " " u i = none := by
  simp [sameDocumentReference, blank]

theorem same_document_fragment_lookup (t : String) (u i : String → Option Nat) :
    sameDocumentReference true true t "#a" u i = i "a" := by
  simp [sameDocumentReference, blank, stripHash]

theorem same_document_without_document (a : Bool) (t f : String) (u i : String → Option Nat) :
    sameDocumentReference false a t f u i = none := by simp [sameDocumentReference]

/-- `GetExternalSvgReference`: only absolute IRIs with a fragment, and only when the external
    resolution policy allows the document. -/
def externalReference (absolute allowed : Bool) (fragment : String) (load : Option (String → Option Nat)) :
    Option Nat :=
  if !absolute || blank fragment then none
  else if !allowed then none
  else match load with
    | none => none
    | some byId => byId (stripHash fragment)

theorem external_relative_none (al : Bool) (f : String) (l : Option (String → Option Nat)) :
    externalReference false al f l = none := by simp [externalReference]

theorem external_disallowed_none (f : String) (l : Option (String → Option Nat)) (h : blank f = false) :
    externalReference true false f l = none := by simp [externalReference, h]

/-! ## LoadExternalSvgReferenceDocument (L257-L306) -/

inductive Loader where
  | svg
  | svgz
  | none
  deriving DecidableEq

/-- File URIs load `.svgz` decompressed and anything else as SVG. Remote documents need an SVG
    MIME type or a `.svg`/`.svgz` path, and the payload decides: gzip data (magic `1F 8B`) is
    decompressed, anything else is parsed as XML (fixed: the MIME type used to win). -/
def loaderFor (isFile svgzPath svgPath svgMime gzipPayload : Bool) : Loader :=
  if isFile then (if svgzPath then .svgz else .svg)
  else if !(svgMime || svgPath || svgzPath) then .none
  else if gzipPayload then .svgz else .svg

theorem loader_examples :
    loaderFor true true false false false = .svgz ∧ loaderFor true false false false false = .svg ∧
    loaderFor false true false false true = .svgz ∧ loaderFor false false false false true = .none := by decide

/-- A remote `.svgz` served as `image/svg+xml` with gzip content is decompressed. -/
theorem remote_svgz_with_svg_mime_decompressed : loaderFor false true false true true = .svgz := by decide

/-- `IsGzipPayload`: the payload's first two bytes decide. -/
def isGzip (bytes : List Nat) : Bool := match bytes with | 0x1F :: 0x8B :: _ => true | _ => false
theorem gzip_magic_detected : isGzip [0x1F, 0x8B, 8] = true ∧ isGzip [0x3C, 0x73] = false ∧ isGzip [0x1F] = false := by
  decide

/-! ## ReferenceKey (L313-L343) -/

structure Key where
  scope : Option Nat
  absolute : Bool
  absoluteUri : String
  original : String

/-- `ReferenceKey.Value` (L325). -/
def Key.value (k : Key) : String := if k.absolute then k.absoluteUri else k.original

/-- `ReferenceKey.Equals` (L327-L331): same scope (by reference) and ordinal-equal value. -/
def Key.equals (a b : Key) : Bool := a.scope == b.scope && a.value == b.value

/-- `Equals(object)` (L333-L336): `none` stands for an object of another type. -/
def Key.equalsObj (a : Key) (o : Option Key) : Bool :=
  match o with
  | none => false
  | some b => a.equals b

/-- `GetHashCode` (L338-L342): `(scopeHash * 397) ^ valueHash`, with the scope hash, the string
    hash and `^` as parameters. -/
def Key.hash (sh : Nat → Int) (strHash : String → Int) (mix : Int → Int → Int) (k : Key) : Int :=
  let s := match k.scope with
    | none => 0
    | some n => sh n
  mix (s * 397) (strHash k.value)

theorem value_absolute (sc : Option Nat) (au o : String) : (Key.mk sc true au o).value = au := rfl

theorem value_relative (sc : Option Nat) (au o : String) : (Key.mk sc false au o).value = o := rfl

theorem equals_refl_symm (a b : Key) : a.equals a = true ∧ a.equals b = b.equals a := by
  simp only [Key.equals]
  constructor
  · simp
  · rw [Bool.beq_comm (a := a.scope), Bool.beq_comm (a := a.value)]

theorem equals_obj_other_type (a : Key) : a.equalsObj none = false := rfl

theorem equals_obj_key (a b : Key) : a.equalsObj (some b) = a.equals b := rfl

/-- Equal keys hash equally. -/
theorem equal_keys_equal_hash (sh : Nat → Int) (h : String → Int) (m : Int → Int → Int) (a b : Key)
    (e : a.equals b = true) : a.hash sh h m = b.hash sh h m := by
  simp only [Key.equals, Bool.and_eq_true, beq_iff_eq] at e
  unfold Key.hash; rw [e.1, e.2]

/-! ## GetReferenceKey (L345-L375) and GetReferenceKeys (L377-L386) -/

/-- `base` is the owning document URL when its base URI is absolute; `sameDocument` says the
    absolute resource IRI names that document; `doc` is the scope used without a base. -/
def referenceKey (absolute sameDocument : Bool) (absUri fragment original : String)
    (base : Option String) (doc : Nat) : Key :=
  if absolute then
    match base with
    | some b => if sameDocument then ⟨none, true, b ++ fragment, original⟩ else ⟨none, true, absUri, original⟩
    | none => ⟨none, true, absUri, original⟩
  else if original.startsWith "#" then
    match base with
    | some b => ⟨none, true, b ++ original, original⟩
    | none => ⟨some doc, false, absUri, original⟩
  else ⟨some doc, false, absUri, original⟩

theorem absolute_keys_unscoped (s : Bool) (au fr o : String) (b : Option String) (d : Nat) :
    (referenceKey true s au fr o b d).scope = none := by
  unfold referenceKey; simp only [ite_true]; split <;> (try split) <;> rfl

/-- In a based document, `#id` and the document's own absolute `…#id` share one identity. -/
theorem local_fragment_matches_absolute (b au : String) (d d' : Nat) :
    (referenceKey false false "" "" "#id" (some b) d).equals
      (referenceKey true true au "#id" (b ++ "#id") (some b) d') = true := by
  simp [referenceKey, Key.equals, Key.value]

/-- Without a base URI, equal fragments of different documents stay distinct. -/
theorem unbased_fragments_scoped (d1 d2 : Nat) (h : d1 ≠ d2) :
    (referenceKey false false "" "" "#id" none d1).equals (referenceKey false false "" "" "#id" none d2) = false := by
  simp [referenceKey, Key.equals]; intro e; exact absurd e h

/-- `GetReferenceKeys` keys every URI of the set. -/
theorem reference_keys_cover {α : Type} (key : α → Key) (uris : List α) (u : α) (h : u ∈ uris) :
    key u ∈ uris.map key := List.mem_map_of_mem h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  let f := "src/Svg.Model/Services/SvgService.cs"
  [ ⟨``decompress_plan, .impl, s, f, "L63-L78", ["conform.ConformingSVGViewers"], "Only zlib skips a header; only gzip uses GZipStream."⟩,
    ⟨``hex_value_lt_16, .impl, s, f, "L108-L115", ["linking.IRIandURI"], "Hex digits decode below 16."⟩,
    ⟨``hex_value_examples, .impl, s, f, "L108-L115", ["linking.IRIandURI"], "Hex digit examples."⟩,
    ⟨``same_document_blank_fragment, .impl, s, f, "L219-L231", ["linking.IRIReference"], "Blank fragments find nothing."⟩,
    ⟨``same_document_fragment_lookup, .impl, s, f, "L219-L231", ["linking.IRIReference"], "Fragments are looked up without '#'."⟩,
    ⟨``same_document_without_document, .impl, s, f, "L219-L231", ["linking.IRIReference"], "No document, no element."⟩,
    ⟨``external_relative_none, .impl, s, f, "L233-L255", ["linking.IRIReference"], "Relative IRIs are not external."⟩,
    ⟨``external_disallowed_none, .impl, s, f, "L233-L255", ["linking.processingIRI"], "Disallowed documents are not loaded."⟩,
    ⟨``loader_examples, .impl, s, f, "L264-L316", ["conform.ConformingSVGViewers"], "External document loader choice."⟩,
    ⟨``remote_svgz_with_svg_mime_decompressed, .impl, s, f, "L264-L316", ["conform.ConformingSVGViewers"],
      "Remote gzip payloads are decompressed whatever the MIME type (fixed)."⟩,
    ⟨``gzip_magic_detected, .impl, s, f, "L257-L262", [], "Gzip payloads are detected by their magic bytes."⟩,
    ⟨``value_absolute, .impl, s, f, "L335-L335", ["linking.IRIReference"], "Absolute keys use AbsoluteUri."⟩,
    ⟨``value_relative, .impl, s, f, "L335-L335", ["linking.IRIReference"], "Relative keys use OriginalString."⟩,
    ⟨``equals_refl_symm, .impl, s, f, "L337-L341", ["linking.IRIReference"], "Key equality is reflexive and symmetric."⟩,
    ⟨``equals_obj_other_type, .impl, s, f, "L343-L346", ["linking.IRIReference"], "Other objects are never equal."⟩,
    ⟨``equals_obj_key, .impl, s, f, "L343-L346", ["linking.IRIReference"], "Boxed keys compare as keys."⟩,
    ⟨``equal_keys_equal_hash, .impl, s, f, "L348-L352", ["linking.IRIReference"], "Equal keys hash equally."⟩,
    ⟨``absolute_keys_unscoped, .impl, s, f, "L355-L385", ["linking.IRIReference"], "Absolute keys carry no scope."⟩,
    ⟨``local_fragment_matches_absolute, .impl, s, f, "L355-L385", ["linking.IRIReference"], "#id equals the document's own IRI."⟩,
    ⟨``unbased_fragments_scoped, .impl, s, f, "L355-L385", ["linking.IRIReference"], "Unbased fragments stay per document."⟩,
    ⟨``reference_keys_cover, .impl, s, f, "L387-L396", ["linking.IRIReference"], "Every URI gets a key."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceReferenceIdentity
