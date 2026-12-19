import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs — external resource policy

  * Secure processing modes downgrade `Enabled`/`SameOrigin` to same-document-and-data only.
  * Policies: `Enabled` allows everything; `SameOrigin` adds data URIs, same-document references
    and same-origin resources (same scheme/host/port, or files under the document's directory);
    `SameDocumentAndDataOnly` allows data URIs and fragments; `Disabled` only fragments.
  * References may be wrapped in `url(…)` with optional quotes; relative references resolve
    against the nearest `xml:base` chain and the document base, keeping fragments.
-/

namespace SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolution

inductive Policy | enabled | sameOrigin | dataOnly | disabled
  deriving DecidableEq

inductive Mode | staticMode | animated | secureStatic | secureAnimated
  deriving DecidableEq

/-- `GetEffectiveExternalResourcePolicy`. -/
def effective (m : Mode) (p : Policy) : Policy :=
  if (m = .secureStatic ∨ m = .secureAnimated) ∧ (p = .enabled ∨ p = .sameOrigin) then .dataOnly else p

theorem secure_mode_downgrades : effective .secureStatic .enabled = .dataOnly := by decide
theorem secure_mode_keeps_disabled : effective .secureAnimated .disabled = .disabled := by decide
theorem static_mode_unchanged (p : Policy) : effective .staticMode p = p := by cases p <;> decide
theorem default_policy_enabled : effective .staticMode .enabled = .enabled := by decide

structure Res where
  data : Bool
  sameDocument : Bool
  sameOrigin : Bool

/-- `AllowsExternalResource`. -/
def allows (p : Policy) (r : Res) : Bool :=
  match p with
  | .enabled => true
  | .sameOrigin => r.data || r.sameDocument || r.sameOrigin
  | .dataOnly => r.data || r.sameDocument
  | .disabled => r.sameDocument

theorem fragments_always_allowed (p : Policy) (r : Res) (h : r.sameDocument = true) : allows p r = true := by
  cases p <;> simp [allows, h]
theorem disabled_blocks_data : allows .disabled ⟨true, false, false⟩ = false := rfl
theorem policies_monotone (r : Res) :
    allows .disabled r = true → allows .dataOnly r = true ∧ allows .sameOrigin r = true ∧ allows .enabled r = true := by
  intro h; simp [allows] at *; simp [h]

/-- `AllowsStylesheetResource`. -/
def allowsSheet (p : Policy) (data sameOrigin : Bool) (minDataOnly : Bool) : Bool :=
  match p with
  | .disabled => false
  | .dataOnly => data && minDataOnly
  | .sameOrigin => data || sameOrigin
  | .enabled => true

theorem disabled_no_sheets (d s m : Bool) : allowsSheet .disabled d s m = false := rfl
theorem data_sheet_needs_minimum (s : Bool) : allowsSheet .dataOnly true s false = false := rfl

/-- `UnwrapUrlReference`. -/
def unwrap (v : List Char) : List Char :=
  match v with
  | 'u' :: 'r' :: 'l' :: '(' :: rest =>
    if rest.getLast? = some ')' then
      let inner := rest.dropLast
      match inner with
      | q :: body => if (q = '"' ∨ q = '\'') ∧ body.getLast? = some q then body.dropLast else inner
      | [] => []
    else v
  | _ => v

theorem url_unwrapped : unwrap "url(#a)".toList = "#a".toList := by decide
theorem quoted_url_unwrapped : unwrap "url('img.png')".toList = "img.png".toList := by decide
theorem plain_reference_kept : unwrap "img.png".toList = "img.png".toList := by decide

/-- `TryResolveResourceUri`: blank references fail. -/
def tryResolve (blank parses : Bool) : Bool := !blank && parses
theorem blank_reference_fails (p : Bool) : tryResolve true p = false := rfl

/-- `ResolveRelativeUri`: the fragment is kept verbatim. -/
def splitFragment (s : List Char) : List Char × List Char := (s.takeWhile (· != '#'), s.dropWhile (· != '#'))
theorem fragment_kept : splitFragment "a.svg#x".toList = ("a.svg".toList, "#x".toList) := by decide
theorem fragment_only : (splitFragment "#x".toList).1 = [] := by decide

/-- `TryGetXmlBase`: `base` attribute first, then the `xml:base` custom attribute. -/
def xmlBase (attr custom : Option String) : Option String := attr.orElse fun _ => custom
theorem base_attribute_first (a : String) (c : Option String) : xmlBase (some a) c = some a := rfl

/-- `IsDataUri`. -/
def isData (absolute : Bool) (scheme : String) : Bool := absolute && scheme == "data"
theorem relative_not_data : isData false "data" = false := rfl

/-- `IsSameDocumentResource`: relative fragment/empty references, or the same document URI. -/
def sameDocument (absolute : Bool) (s : List Char) (sameDocUri : Option Bool) : Bool :=
  if !absolute then s.isEmpty || s.head? = some '#' else sameDocUri.getD false
theorem fragment_same_document : sameDocument false "#a".toList none = true := by decide
theorem relative_file_not_same_document : sameDocument false "b.svg".toList none = false := by decide

/-- `IsSameOriginResource` (element form): relative references fall back to same-document. -/
def sameOriginElem (absolute sameDoc originTest : Bool) : Bool := if absolute then originTest else sameDoc
theorem relative_uses_same_document (s o : Bool) : sameOriginElem false s o = s := rfl

/-- `IsSameOriginResource` (URI form). -/
def sameOriginUri (baseAbsolute resAbsolute anyFile underDir sameSchemeHostPort : Bool) : Bool :=
  if !baseAbsolute || !resAbsolute then false else if anyFile then underDir else sameSchemeHostPort
theorem relative_base_not_same_origin (a f u s : Bool) : sameOriginUri false a f u s = false := rfl
theorem file_uses_directory (u s : Bool) : sameOriginUri true true true u s = u := rfl

/-- `GetDocumentUri`: fragments are stripped. -/
def documentUri (s : List Char) : List Char := s.takeWhile (· != '#')
theorem document_uri_drops_fragment : documentUri "http://a/b.svg#x".toList = "http://a/b.svg".toList := by decide

/-- `IsFileResourceUnderBaseDirectory` / `EnsureTrailingDirectorySeparator` / `GetPathComparison`. -/
def withSep (p : List Char) : List Char := if p.getLast? = some '/' ∨ p.getLast? = some '\\' then p else p ++ ['/']
def underDir (dir res : List Char) : Bool := !dir.isEmpty && (withSep dir).isPrefixOf res
theorem sibling_prefix_rejected : underDir "/a/b".toList "/a/bc/x".toList = false := by decide
theorem child_accepted : underDir "/a/b".toList "/a/b/x".toList = true := by decide
theorem separator_idempotent (p : List Char) : withSep (withSep p) = withSep p := by
  unfold withSep; split <;> simp_all
def ignoreCase (sep : Char) : Bool := sep = '\\'
theorem windows_ignores_case : ignoreCase '\\' = true ∧ ignoreCase '/' = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgExternalResourceResolver"
  let f := "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs"
  [ ⟨``default_policy_enabled, .impl, s, f, "L15-L20", [], "Default load options enable external resources."⟩,
    ⟨``secure_mode_downgrades, .impl, s, f, "L15-L20", ["conform.ConformingSVGViewers"], "Secure modes downgrade to same-document and data."⟩,
    ⟨``secure_mode_keeps_disabled, .impl, s, f, "L15-L20", [], "Secure modes keep stricter policies."⟩,
    ⟨``static_mode_unchanged, .impl, s, f, "L15-L20", [], "Static mode keeps the policy."⟩,
    ⟨``blank_reference_fails, .impl, s, f, "L66-L78", [], "Blank references do not resolve."⟩,
    ⟨``fragments_always_allowed, .impl, s, f, "L83-L98", ["linking.IRIReference"], "Same-document references are always allowed."⟩,
    ⟨``disabled_blocks_data, .impl, s, f, "L83-L98", [], "Disabled blocks data URIs."⟩,
    ⟨``policies_monotone, .impl, s, f, "L83-L98", [], "Looser policies allow everything stricter ones do."⟩,
    ⟨``disabled_no_sheets, .impl, s, f, "L139-L160", ["styling.ReferencingExternalStyleSheets"], "Disabled loads no stylesheets."⟩,
    ⟨``data_sheet_needs_minimum, .impl, s, f, "L139-L160", [], "Data sheets need the data-only minimum."⟩,
    ⟨``url_unwrapped, .impl, s, f, "L184-L205", ["types.BasicDataTypes"], "url(…) is unwrapped."⟩,
    ⟨``quoted_url_unwrapped, .impl, s, f, "L184-L205", [], "Quoted url() arguments are unwrapped."⟩,
    ⟨``plain_reference_kept, .impl, s, f, "L184-L205", [], "Plain references are kept."⟩,
    ⟨``fragment_kept, .impl, s, f, "L207-L224", [], "Relative resolution keeps the fragment."⟩,
    ⟨``fragment_only, .impl, s, f, "L207-L224", [], "Fragment-only references keep the base."⟩,
    ⟨``base_attribute_first, .impl, s, f, "L270-L287", ["attribute.xml:base"], "base wins over xml:base."⟩,
    ⟨``relative_not_data, .impl, s, f, "L289-L293", [], "Relative URIs are not data URIs."⟩,
    ⟨``fragment_same_document, .impl, s, f, "L295-L310", [], "Fragments are same-document."⟩,
    ⟨``relative_file_not_same_document, .impl, s, f, "L295-L310", [], "Relative files are not same-document."⟩,
    ⟨``relative_uses_same_document, .impl, s, f, "L312-L321", [], "Relative references use the same-document test."⟩,
    ⟨``relative_base_not_same_origin, .impl, s, f, "L323-L338", [], "Relative bases have no origin."⟩,
    ⟨``file_uses_directory, .impl, s, f, "L323-L338", [], "File origins use the directory test."⟩,
    ⟨``document_uri_drops_fragment, .impl, s, f, "L351-L364", [], "Document URIs drop the fragment."⟩,
    ⟨``sibling_prefix_rejected, .impl, s, f, "L366-L385", [], "Sibling directories are not under the base."⟩,
    ⟨``child_accepted, .impl, s, f, "L366-L385", [], "Children are under the base."⟩,
    ⟨``separator_idempotent, .impl, s, f, "L387-L396", [], "Trailing separators are added once."⟩,
    ⟨``windows_ignores_case, .impl, s, f, "L398-L403", [], "Windows paths compare case-insensitively."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolution
