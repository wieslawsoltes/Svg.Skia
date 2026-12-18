import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.Part02.cs — resource origins and document opening

  SVG images are processed in a restricted (static, secure when requested) mode; `data:`
  URIs are recognised case-insensitively; a resource is same-document when it is a bare
  fragment or names the base document; same-origin compares scheme, host and port, or, for
  files, requires the resource to be inside the base directory (SVG 1.1 §5.7 image, §5.3.2).
  `CanApplyCurrentColorParameter` only overrides an unset or `inherit`/`currentColor` `color`
  (§12.2 color property). `Open` dispatches on the file extension.

  Paths and names are character lists; URIs are modelled by the parts the tests read.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceResourceOrigins

def blank (s : List Char) : Bool := s.all Char.isWhitespace

def lower (s : List Char) : List Char := s.map Char.toLower

/-! ## Load options (L19-L42) -/

inductive Mode where
  | full | animated | static | secureAnimated | secureStatic
  deriving DecidableEq

/-- `ToSvgImageDocumentProcessingMode` (L31-L37). -/
def imageMode : Mode → Mode
  | .secureStatic | .secureAnimated => .secureStatic
  | _ => .static

theorem image_mode_static (m : Mode) : imageMode m = .static ∨ imageMode m = .secureStatic := by
  cases m <;> simp [imageMode]

theorem image_mode_keeps_secure : imageMode .secureAnimated = .secureStatic ∧ imageMode .full = .static := ⟨rfl, rfl⟩

/-- `GetEffectiveDocumentLoadOptions(document)` (L19-L22) and `CloneDocumentLoadOptions`
    (L39-L42): a missing document or missing options give defaults. -/
def effectiveOrDefault {α : Type} (dflt : α) (o : Option α) : α := o.getD dflt

theorem effective_options_null {α : Type} (d : α) : effectiveOrDefault d none = d := rfl

theorem clone_options_some {α : Type} (d o : α) : effectiveOrDefault d (some o) = o := rfl

/-! ## IsDataUri (L44-L48), IsSameDocumentResource (L50-L65), IsSameOriginResource (L67-L88) -/

structure Uri where
  absolute : Bool
  isFile : Bool
  scheme : List Char
  host : List Char
  port : Nat
  original : List Char
  docKey : List Char

def isDataUri (u : Uri) : Bool := u.absolute && lower u.scheme == "data".toList

theorem data_uri_case_insensitive (f : Bool) (h : List Char) (p : Nat) (o d : List Char) :
    isDataUri ⟨true, f, "DaTa".toList, h, p, o, d⟩ = true := by
  have : (lower "DaTa".toList == "data".toList) = true := by decide
  simp only [isDataUri, Bool.true_and]; exact this

/-- `base = some b` when the owner document has an absolute base URI. -/
def isSameDocument (u : Uri) (base : Option Uri) : Bool :=
  if !u.absolute then
    match u.original with
    | [] => true
    | c :: _ => c == '#'
  else match base with
    | none => false
    | some b => lower u.docKey == lower b.docKey

theorem same_document_fragment (f : Bool) (s h : List Char) (p : Nat) (rest d : List Char) (b : Option Uri) :
    isSameDocument ⟨false, f, s, h, p, '#' :: rest, d⟩ b = true := by simp [isSameDocument]

theorem same_document_other_file (f : Bool) (s h : List Char) (p : Nat) (d : List Char) (b : Option Uri) :
    isSameDocument ⟨false, f, s, h, p, "b".toList, d⟩ b = false := by simp [isSameDocument]

theorem same_document_needs_base (u : Uri) (h : u.absolute = true) : isSameDocument u none = false := by
  simp [isSameDocument, h]

/-- `IsSameOriginResource`; `underBase` is the file-directory test. -/
def isSameOrigin (underBase : Uri → Uri → Bool) (u : Uri) (base : Option Uri) : Bool :=
  if !u.absolute then isSameDocument u base
  else match base with
    | none => false
    | some b =>
      if u.isFile || b.isFile then underBase u b
      else lower u.scheme == lower b.scheme && lower u.host == lower b.host && u.port == b.port

theorem same_origin_port_differs (ub : Uri → Uri → Bool) (u b : Uri) (ha : u.absolute = true)
    (hf : u.isFile = false) (hbf : b.isFile = false) (hp : u.port ≠ b.port) : isSameOrigin ub u (some b) = false := by
  simp [isSameOrigin, ha, hf, hbf, hp]

theorem same_origin_files_use_directory (ub : Uri → Uri → Bool) (u b : Uri) (ha : u.absolute = true)
    (hf : u.isFile = true) : isSameOrigin ub u (some b) = ub u b := by
  simp [isSameOrigin, ha, hf]

/-! ## Base-directory containment (L101-L138) -/

/-- `EnsureTrailingDirectorySeparator` (L122-L131) with separators `sep` / `alt`. -/
def ensureTrailing (sep alt : Char) (p : List Char) : List Char :=
  if p.getLast? = some sep || p.getLast? = some alt then p else p ++ [sep]

theorem ensure_trailing_idempotent (sep alt : Char) (p : List Char) :
    ensureTrailing sep alt (ensureTrailing sep alt p) = ensureTrailing sep alt p := by
  unfold ensureTrailing; split <;> simp_all

/-- `GetPathComparison` (L133-L138): case-insensitive only on `\`-separated systems. -/
def ignoreCase (sep : Char) : Bool := sep == '\\'

theorem path_comparison_platforms : ignoreCase '\\' = true ∧ ignoreCase '/' = false := by decide

/-- `IsFileResourceUnderBaseDirectory` (L101-L120): `baseDir` is the base directory (the base
    path itself when it is a directory, else its parent); `none` when there is none. -/
def underBaseDirectory (sep alt : Char) (bothFiles : Bool) (resource : List Char) (baseDir : Option (List Char)) : Bool :=
  if !bothFiles then false
  else match baseDir with
    | none => false
    | some [] => false
    | some d =>
      let n := ensureTrailing sep alt d
      if ignoreCase sep then (lower resource).take n.length == lower n else resource.take n.length == n

/-- A sibling directory sharing the name prefix is not inside the base directory. -/
theorem under_base_examples :
    underBaseDirectory '/' '/' true "/a/b/x.png".toList (some "/a/b".toList) = true ∧
    underBaseDirectory '/' '/' true "/a/b2/x.png".toList (some "/a/b".toList) = false ∧
    underBaseDirectory '/' '/' true "/a/B/x.png".toList (some "/a/b".toList) = false ∧
    underBaseDirectory '\\' '/' true "C:\\A\\x.png".toList (some "c:\\a".toList) = true ∧
    underBaseDirectory '/' '/' false "/a/b/x.png".toList (some "/a/b".toList) = false := by decide

/-! ## CanApplyCurrentColorParameter (L140-L150) -/

def canApplyCurrentColor : Option (List Char) → Bool
  | none => true
  | some c => blank c || lower c == "inherit".toList || lower c == "currentcolor".toList

theorem current_color_examples :
    canApplyCurrentColor none = true ∧ canApplyCurrentColor (some "CurrentColor".toList) = true ∧
    canApplyCurrentColor (some " ".toList) = true ∧ canApplyCurrentColor (some "red".toList) = false := by decide

/-! ## Opening documents (L254-L333) -/

inductive Opener where
  | svg | svgz | vectorDrawable
  deriving DecidableEq

/-- `Open(path, …)` (L254-L264): by lower-cased extension. -/
def openerFor (ext : List Char) (isVectorDrawable : Bool) : Opener :=
  let e := lower ext
  if e == ".svg".toList then .svg
  else if e == ".svgz".toList then .svgz
  else if e == ".xml".toList then (if isVectorDrawable then .vectorDrawable else .svg)
  else .svg

theorem opener_examples :
    openerFor ".SVGZ".toList false = .svgz ∧ openerFor ".xml".toList true = .vectorDrawable ∧
    openerFor ".xml".toList false = .svg ∧ openerFor ".txt".toList true = .svg := by decide

/-- `OpenVectorDrawable(path, …)` (L266-L276): a loaded document gets the file as base URI. -/
def withBase {α β : Type} (doc : Option α) (setBase : α → β → α) (base : β) : Option α := doc.map (setBase · base)

theorem vector_drawable_base_set {α β : Type} (d : α) (sb : α → β → α) (b : β) :
    withBase (some d) sb b = some (sb d b) ∧ withBase (none : Option α) sb b = none := ⟨rfl, rfl⟩

/-- `FromSvg(svg, …)` (L324-L333): null or empty text throws. -/
def fromSvg {α : Type} (svg : List Char) (openText : List Char → Option α) : Except String (Option α) :=
  if svg = [] then .error "ArgumentNullException" else .ok (openText svg)

theorem from_svg_empty_throws {α : Type} (o : List Char → Option α) : fromSvg [] o = .error "ArgumentNullException" := rfl

theorem from_svg_opens {α : Type} (c : Char) (cs : List Char) (o : List Char → Option α) :
    fromSvg (c :: cs) o = .ok (o (c :: cs)) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  let f := "src/Svg.Model/Services/SvgService.Part02.cs"
  [ ⟨``effective_options_null, .impl, s, f, "L19-L22", ["linking.processingIRI"], "No document means default options."⟩,
    ⟨``image_mode_static, .impl, s, f, "L31-L37", ["struct.ImageElement"], "Images are processed statically."⟩,
    ⟨``image_mode_keeps_secure, .impl, s, f, "L31-L37", ["struct.ImageElement"], "Secure modes stay secure."⟩,
    ⟨``clone_options_some, .impl, s, f, "L39-L42", ["linking.processingIRI"], "Present options are cloned."⟩,
    ⟨``data_uri_case_insensitive, .impl, s, f, "L44-L48", ["struct.ImageElement"], "The data scheme is case-insensitive."⟩,
    ⟨``same_document_fragment, .impl, s, f, "L50-L65", ["linking.IRIReference"], "Bare fragments are same-document."⟩,
    ⟨``same_document_other_file, .impl, s, f, "L50-L65", ["linking.IRIReference"], "Relative files are other documents."⟩,
    ⟨``same_document_needs_base, .impl, s, f, "L50-L65", ["linking.IRIReference"], "Absolute IRIs need a base URI."⟩,
    ⟨``same_origin_port_differs, .impl, s, f, "L67-L88", ["linking.processingIRI"], "Different ports are cross-origin."⟩,
    ⟨``same_origin_files_use_directory, .impl, s, f, "L67-L88", ["linking.processingIRI"], "Files use the directory test."⟩,
    ⟨``under_base_examples, .impl, s, f, "L101-L120", ["linking.processingIRI"], "Files must sit under the base directory."⟩,
    ⟨``ensure_trailing_idempotent, .impl, s, f, "L122-L131", ["linking.processingIRI"], "Adding the separator is idempotent."⟩,
    ⟨``path_comparison_platforms, .impl, s, f, "L133-L138", ["linking.processingIRI"], "Windows paths ignore case."⟩,
    ⟨``current_color_examples, .impl, s, f, "L140-L150", ["color.ColorProperty"], "Only unset color is overridden."⟩,
    ⟨``opener_examples, .impl, s, f, "L254-L264", ["conform.ConformingSVGViewers"], "Documents open by extension."⟩,
    ⟨``vector_drawable_base_set, .impl, s, f, "L266-L276", ["linking.processingIRI"], "Opened drawables get a base URI."⟩,
    ⟨``from_svg_empty_throws, .impl, s, f, "L324-L333", ["conform.ConformingSVGViewers"], "Empty SVG text throws."⟩,
    ⟨``from_svg_opens, .impl, s, f, "L324-L333", ["conform.ConformingSVGViewers"], "SVG text is opened."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceResourceOrigins
