import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.Part01.cs — image URIs, load options and parameters

  `GetImageUri` truncates over-long IRIs (the `Uri` length limit) and resolves everything except
  `data:` URIs against the owner (SVG 1.1 §5.7 image, §5.3.2 IRIs); `GetImageDocumentUri` drops
  the fragment; `ExtendImageReferences` adds the current document to the image reference set
  used for recursion checks; `GetCrossOrigin` reads a non-blank `crossorigin`; `ApplyParameters`
  clones the load options and applies the `currentColor` parameter; load-option lookups fall
  back to defaults; `AllowsExternalResource` rejects null arguments.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceImageUris

def blank (s : List Char) : Bool := s.all Char.isWhitespace

/-! ## GetImageUri (L227-L241) and GetImageDocumentUri (L243-L256) -/

def maxUriLength : Nat := 65519

def safeUri (s : List Char) : List Char := if s.length > maxUriLength then s.take maxUriLength else s

theorem safe_uri_bounded (s : List Char) : (safeUri s).length ≤ maxUriLength := by
  unfold safeUri; split
  · simp only [List.length_take]; omega
  · omega

theorem safe_uri_short_unchanged (s : List Char) (h : s.length ≤ maxUriLength) : safeUri s = s := by
  simp [safeUri]; omega

structure Uri where
  absolute : Bool
  scheme : List Char
  doc : List Char
  fragment : List Char
  deriving DecidableEq

/-- Absolute `data:` URIs are returned as they are; everything else goes through `resolve`. -/
def imageUri (resolve : Uri → Uri) (u : Uri) : Uri :=
  if u.absolute && u.scheme == "data".toList then u else resolve u

theorem image_uri_data_unchanged (r : Uri → Uri) (d f : List Char) :
    imageUri r ⟨true, "data".toList, d, f⟩ = ⟨true, "data".toList, d, f⟩ := by simp [imageUri]

theorem image_uri_relative_resolved (r : Uri → Uri) (s d f : List Char) :
    imageUri r ⟨false, s, d, f⟩ = r ⟨false, s, d, f⟩ := by simp [imageUri]

def imageDocumentUri (u : Uri) : Uri := if !u.absolute || u.fragment = [] then u else { u with fragment := [] }

theorem image_document_uri_idempotent (u : Uri) : imageDocumentUri (imageDocumentUri u) = imageDocumentUri u := by
  unfold imageDocumentUri; split <;> simp_all

theorem image_document_uri_no_fragment (u : Uri) (h : u.absolute = true) : (imageDocumentUri u).fragment = [] := by
  unfold imageDocumentUri; split <;> simp_all

/-! ## ExtendImageReferences (L258-L271) -/

def extendReferences (refs : Option (List Uri)) (base : Option Uri) : Option (List Uri) :=
  match base with
  | none => refs
  | some b => some (refs.getD [] ++ [imageDocumentUri b])

theorem extend_without_base (r : Option (List Uri)) : extendReferences r none = r := rfl

theorem extend_adds_document (r : Option (List Uri)) (b : Uri) (l : List Uri) (h : extendReferences r (some b) = some l) :
    imageDocumentUri b ∈ l ∧ ∀ x ∈ r.getD [], x ∈ l := by
  simp [extendReferences] at h; subst h; simp; intro x hx; exact Or.inl hx

/-! ## LoadImage (L465-L482) and GetCrossOrigin (L484-L491) -/

def crossOrigin (owner : Bool) (attr : Option (List Char)) : Option (List Char) :=
  if !owner then none
  else match attr with
    | some v => if blank v then none else some v
    | none => none

theorem cross_origin_blank_null (v : List Char) (h : blank v = true) : crossOrigin true (some v) = none := by
  simp [crossOrigin, h]

theorem cross_origin_value : crossOrigin true (some "anonymous".toList) = some "anonymous".toList := by decide

/-- `LoadImage`: image-aware loaders get a context (URI, cross-origin, owner). -/
inductive LoadCall where
  | withContext (u : Uri) (co : Option (List Char))
  | plain
  deriving DecidableEq

def loadImageCall (imageAware : Bool) (u : Uri) (co : Option (List Char)) : LoadCall :=
  if imageAware then .withContext u co else .plain

theorem load_image_context (u : Uri) (co : Option (List Char)) :
    loadImageCall true u co = .withContext u co ∧ loadImageCall false u co = .plain := ⟨rfl, rfl⟩

/-! ## Load options and parameters (L527-L584) -/

structure Options where
  mode : Nat
  allowExternal : Bool
  deriving DecidableEq

def defaultOptions : Options := ⟨0, false⟩

/-- `GetEffectiveDocumentLoadOptions(element)` (L580-L584): the owner document's options, else
    defaults. `doc = none` when there is no owner document. -/
def effectiveOptions (doc : Option (Option Options)) : Options :=
  match doc with
  | some (some o) => o
  | _ => defaultOptions

theorem effective_options_default : effectiveOptions none = defaultOptions ∧ effectiveOptions (some none) = defaultOptions :=
  ⟨rfl, rfl⟩

/-- `GetDocumentLoadOptions` (L544-L552): null throws, otherwise a copy of the effective options. -/
def documentLoadOptions (doc : Option (Option Options)) : Except String Options :=
  match doc with
  | none => .error "ArgumentNullException"
  | some o => .ok (effectiveOptions (some o))

theorem document_load_options_null : documentLoadOptions none = .error "ArgumentNullException" := rfl

theorem document_load_options_copy (o : Options) : documentLoadOptions (some (some o)) = .ok o := rfl

/-- `AllowsExternalResource` (L554-L570). -/
def allowsExternal (owner uri : Bool) (policy : Bool) : Except String Bool :=
  if !owner then .error "ArgumentNullException(svgOwnerElement)"
  else if !uri then .error "ArgumentNullException(uri)"
  else .ok policy

theorem allows_external_null_args (p : Bool) :
    allowsExternal false true p = .error "ArgumentNullException(svgOwnerElement)" ∧
    allowsExternal true false p = .error "ArgumentNullException(uri)" := ⟨rfl, rfl⟩

theorem allows_external_policy (p : Bool) : allowsExternal true true p = .ok p := rfl

structure Doc where
  options : Options
  color : Option Nat
  deriving DecidableEq

/-- `ApplyParameters` (L527-L542). -/
def applyParameters (doc : Option Doc) (paramOptions : Option Options) (currentColor : Option Nat)
    (canApplyColor : Bool) : Option Doc :=
  match doc with
  | none => none
  | some d =>
    let d := { d with options := paramOptions.getD defaultOptions }
    match currentColor with
    | some c => if canApplyColor then some { d with color := some c } else some d
    | none => some d

theorem apply_parameters_null (o : Option Options) (c : Option Nat) (b : Bool) : applyParameters none o c b = none := rfl

theorem apply_parameters_color (d : Doc) (o : Option Options) (c : Nat) :
    (applyParameters (some d) o (some c) true).map (·.color) = some (some c) ∧
    (applyParameters (some d) o (some c) false).map (·.color) = some d.color := by
  simp [applyParameters]

theorem apply_parameters_default_options (d : Doc) (c : Option Nat) (b : Bool) :
    (applyParameters (some d) none c b).map (·.options) = some defaultOptions := by
  unfold applyParameters; cases c <;> simp <;> split <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  let f := "src/Svg.Model/Services/SvgService.Part01.cs"
  [ ⟨``safe_uri_bounded, .impl, s, f, "L227-L241", ["struct.ImageElement"], "Image IRIs are truncated to 65519 chars."⟩,
    ⟨``safe_uri_short_unchanged, .impl, s, f, "L227-L241", ["struct.ImageElement"], "Short IRIs are kept."⟩,
    ⟨``image_uri_data_unchanged, .impl, s, f, "L227-L241", ["struct.ImageElement"], "data: URIs are not resolved."⟩,
    ⟨``image_uri_relative_resolved, .impl, s, f, "L227-L241", ["linking.processingIRI"], "Relative IRIs are resolved."⟩,
    ⟨``image_document_uri_idempotent, .impl, s, f, "L243-L256", ["linking.IRIReference"], "Dropping the fragment is idempotent."⟩,
    ⟨``image_document_uri_no_fragment, .impl, s, f, "L243-L256", ["linking.IRIReference"], "Document URIs have no fragment."⟩,
    ⟨``extend_without_base, .impl, s, f, "L258-L271", ["struct.ImageElement"], "No base URI adds nothing."⟩,
    ⟨``extend_adds_document, .impl, s, f, "L258-L271", ["struct.ImageElement"], "The document joins the reference set."⟩,
    ⟨``load_image_context, .impl, s, f, "L465-L482", ["struct.ImageElement"], "Image-aware loaders get a context."⟩,
    ⟨``cross_origin_blank_null, .impl, s, f, "L484-L491", ["struct.ImageElement"], "Blank crossorigin is null."⟩,
    ⟨``cross_origin_value, .impl, s, f, "L484-L491", ["struct.ImageElement"], "crossorigin values pass through."⟩,
    ⟨``apply_parameters_null, .impl, s, f, "L527-L542", ["color.ColorProperty"], "Null documents stay null."⟩,
    ⟨``apply_parameters_color, .impl, s, f, "L527-L542", ["color.ColorProperty"], "currentColor applies only when allowed."⟩,
    ⟨``apply_parameters_default_options, .impl, s, f, "L527-L542", ["color.ColorProperty"], "Missing options become defaults."⟩,
    ⟨``document_load_options_null, .impl, s, f, "L544-L552", ["linking.processingIRI"], "Null documents throw."⟩,
    ⟨``document_load_options_copy, .impl, s, f, "L544-L552", ["linking.processingIRI"], "Options are copied."⟩,
    ⟨``allows_external_null_args, .impl, s, f, "L554-L570", ["linking.processingIRI"], "Null arguments throw."⟩,
    ⟨``allows_external_policy, .impl, s, f, "L554-L570", ["linking.processingIRI"], "The policy decides."⟩,
    ⟨``effective_options_default, .impl, s, f, "L580-L584", ["linking.processingIRI"], "Missing options are defaults."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceImageUris
