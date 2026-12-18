import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs — linked style sheets and text nodes

  External style sheets come from `<?xml-stylesheet href="…" type="text/css"?>` (SVG 1.1 §6.2,
  Associating Style Sheets with XML documents) or a `link` element (unprefixed, or in the XHTML
  namespace) with `rel` containing `stylesheet`; a non-CSS `type`, a non-matching `media`, a blank
  `href` or an alternate style sheet (`rel="alternate stylesheet"`, `alternate="yes"`) skips them,
  as in browsers. `<style>` is recognised as an SVG, unknown or XHTML element. The
  processing-instruction pseudo-attributes are parsed with quoted values, names compared
  case-insensitively, the last duplicate winning. Element text content is aggregated from the
  child text nodes; whitespace nodes are kept for text elements or when DOM state is preserved.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLinkedStylesheets

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

def blank (s : Str) : Bool := s.all Char.isWhitespace

def trim (s : Str) : Str := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

/-! ## ParsePseudoAttributes (L677-L729) and SkipWhitespace (L731-L737) -/

def skipWs (s : Str) : Str := s.dropWhile Char.isWhitespace

theorem skip_ws_example : skipWs "  \tab".toList = "ab".toList := by decide

def setCI (acc : List (Str × Str)) (n v : Str) : List (Str × Str) :=
  if acc.any (fun e => lower e.1 == lower n) then acc.map (fun e => if lower e.1 == lower n then (e.1, v) else e)
  else acc ++ [(n, v)]

def lookupCI (acc : List (Str × Str)) (n : Str) : Option Str := (acc.find? (fun e => lower e.1 == lower n)).map (·.2)

def parsePseudo : Nat → Str → List (Str × Str) → List (Str × Str)
  | 0, _, acc => acc
  | f + 1, s, acc =>
    let s := skipWs s
    let (name, rest) := s.span (fun c => !c.isWhitespace && c != '=')
    if name.isEmpty then acc
    else match skipWs rest with
      | '=' :: r =>
        match skipWs r with
        | q :: r' =>
          if q = '\'' ∨ q = '"' then
            let (v, r'') := r'.span (· != q)
            match r'' with
            | [] => acc
            | _ :: r3 => parsePseudo f r3 (setCI acc name v)
          else parsePseudo f (q :: r') acc
        | [] => acc
      | other => parsePseudo f other acc

def pseudoAttributes (s : Str) : List (Str × Str) := parsePseudo (s.length + 1) s []

theorem pseudo_attributes_examples :
    pseudoAttributes "href=\"A.CSS\" type='text/css'".toList = [("href".toList, "A.CSS".toList), ("type".toList, "text/css".toList)] ∧
    pseudoAttributes "HREF='a' href='b'".toList = [("HREF".toList, "b".toList)] ∧
    pseudoAttributes "alternate href='x".toList = [] := by decide

/-! ## Type, rel and attribute lookup (L637-L675) -/

def isCssType (t : Str) : Bool := blank t || lower (trim t) == "text/css".toList

theorem css_type_examples : isCssType " TEXT/CSS ".toList = true ∧ isCssType [] = true ∧ isCssType "text/xsl".toList = false := by
  decide

def wsAux : Str → Str → List Str
  | [], cur => if cur.isEmpty then [] else [cur]
  | c :: cs, cur => if c.isWhitespace then (if cur.isEmpty then wsAux cs [] else cur :: wsAux cs []) else wsAux cs (cur ++ [c])

def wsTokens (s : Str) : List Str := wsAux s []

def containsStylesheetRel (rel : Str) : Bool :=
  (wsTokens rel).any (fun t => lower t == "stylesheet".toList) && !(wsTokens rel).any (fun t => lower t == "alternate".toList)

theorem stylesheet_rel_examples :
    containsStylesheetRel "Stylesheet".toList = true ∧ containsStylesheetRel "icon".toList = false := by decide

/-- HTML §4.6.7.1: an alternate style sheet is not applied, whichever order the tokens come in. -/
theorem alternate_stylesheet_skipped :
    containsStylesheetRel ("alternate".toList ++ ' ' :: "stylesheet".toList) = false ∧
    containsStylesheetRel ("stylesheet".toList ++ ' ' :: "ALTERNATE".toList) = false := by
  decide

/-- `TryGetAttributeIgnoreCase`: the exact attribute, else a case-insensitive custom one. -/
def attributeCI (exact : Option Str) (custom : List (Str × Str)) (n : Str) : Option Str :=
  match exact with
  | some v => some v
  | none => lookupCI custom n

theorem attribute_ci_custom : attributeCI none [("REL".toList, "x".toList)] "rel".toList = some "x".toList := by decide

/-! ## Linked style sheet hrefs (L552-L635) -/

/-- `TryGetXmlStylesheetHref`: `media` applicability is the parameter `mediaOk`. -/
def xmlStylesheetHref (attrs : List (Str × Str)) (mediaOk : Str → Bool) : Option Str :=
  if (lookupCI attrs "type".toList).any (!isCssType ·) then none
  else if (lookupCI attrs "alternate".toList).any (fun a => trim a == "yes".toList) then none
  else match lookupCI attrs "href".toList with
    | none => none
    | some h =>
      if blank h then none
      else if (lookupCI attrs "media".toList).any (!mediaOk ·) then none
      else some h

theorem xml_stylesheet_examples (m : Str → Bool) :
    xmlStylesheetHref [("href".toList, "A.CSS".toList)] m = some "A.CSS".toList ∧
    xmlStylesheetHref [("href".toList, "A.XSL".toList), ("type".toList, "text/xsl".toList)] m = none ∧
    xmlStylesheetHref [("href".toList, " ".toList)] m = none := by
  exact ⟨rfl, rfl, rfl⟩

/-- `alternate="yes"` processing instructions are alternates and are skipped. -/
theorem alternate_pi_skipped (m : Str → Bool) :
    xmlStylesheetHref [("href".toList, "A.CSS".toList), ("alternate".toList, " yes".toList)] m = none ∧
    xmlStylesheetHref [("href".toList, "A.CSS".toList), ("alternate".toList, "no".toList)] m = some "A.CSS".toList := by
  exact ⟨rfl, rfl⟩

/-- `IsStyleSheetElement`: SVG `<style>`, unknown unprefixed elements, or XHTML-namespace elements. -/
inductive ElementKind | svgStyle | unknown (name : Str) | foreign (name ns : Str) | other
def isStyleSheetElement (e : ElementKind) (name : Str) : Bool :=
  match e with
  | .svgStyle => name == "style".toList
  | .unknown n => n == name
  | .foreign n ns => n == name && ns == "http://www.w3.org/1999/xhtml".toList
  | .other => false

theorem xhtml_link_recognised :
    isStyleSheetElement (.foreign "link".toList "http://www.w3.org/1999/xhtml".toList) "link".toList = true ∧
    isStyleSheetElement (.foreign "style".toList "urn:x".toList) "style".toList = false ∧
    isStyleSheetElement .svgStyle "link".toList = false := by
  decide

/-- `TryGetLinkedStylesheetHref`: `rel` must list `stylesheet`. -/
def linkHref (rel type' media href : Option Str) (mediaOk : Str → Bool) : Option Str :=
  match rel with
  | none => none
  | some r =>
    if !containsStylesheetRel r then none
    else if type'.any (!isCssType ·) then none
    else if media.any (!mediaOk ·) then none
    else match href with
      | some h => if blank h then none else some h
      | none => none

theorem link_href_examples (m : Str → Bool) :
    linkHref none none none (some "A.CSS".toList) m = none ∧
    linkHref (some "stylesheet".toList) none none (some "A.CSS".toList) m = some "A.CSS".toList := by
  exact ⟨rfl, rfl⟩

/-- `AddXmlStylesheetStyleSource` / `AddPendingXmlStylesheetStyleSources`. -/
def addSource {α : Type} (load : Str → Option α) (styles : List α) (pi : Option Str) : List α :=
  match pi.bind load with
  | some s => styles ++ [s]
  | none => styles

def addPending {α : Type} (load : Str → Option α) (styles : List α) (pending : Option (List (Option Str))) : List α :=
  (pending.getD []).foldl (addSource load) styles

theorem add_source_failed {α : Type} (st : List α) (p : Option Str) : addSource (fun _ => none) st p = st := by
  cases p <;> rfl

theorem add_pending_none {α : Type} (l : Str → Option α) (st : List α) : addPending l st none = st := rfl

/-! ## Text content and base URI (L739-L824) -/

def preserveWhitespace (jsState isText : Bool) : Bool := jsState || isText

theorem preserve_whitespace_text (j : Bool) : preserveWhitespace j true = true := by simp [preserveWhitespace]

/-- `TryAggregateNodeContent`: nodes are `(isContentNode, content)`. -/
def aggregate : List (Bool × Str) → Option Str
  | [] => none
  | [(isContent, c)] => if isContent then some c else none
  | nodes => if nodes.any (·.1) then some (nodes.flatMap (·.2)) else none

theorem aggregate_examples :
    aggregate [] = none ∧ aggregate [(false, "x".toList)] = none ∧
    aggregate [(true, "Hello ".toList), (false, "World".toList)] = some "Hello World".toList ∧
    aggregate [(false, "a".toList), (false, "b".toList)] = none := by decide

def absoluteBaseUri {α : Type} (parse : Str → Option α) (s : Option Str) : Option α :=
  match s with
  | some t => if blank t then none else parse t
  | none => none

theorem absolute_base_uri_blank {α : Type} (p : Str → Option α) : absoluteBaseUri p (some []) = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocumentCompatibilityLoader"
  let f := "src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs"
  let r := ["styling.ReferencingExternalStyleSheets"]
  [ ⟨``add_pending_none, .impl, s, f, "L550-L566", r, "No pending instructions add nothing."⟩,
    ⟨``add_source_failed, .impl, s, f, "L568-L580", r, "Unloadable style sheets are skipped."⟩,
    ⟨``xhtml_link_recognised, .impl, s, f, "L586-L596", r, "style/link are recognised unprefixed or in XHTML."⟩,
    ⟨``link_href_examples, .impl, s, f, "L598-L622", r, "link needs rel=stylesheet and an href."⟩,
    ⟨``xml_stylesheet_examples, .impl, s, f, "L624-L657", r, "xml-stylesheet needs a CSS href."⟩,
    ⟨``alternate_pi_skipped, .impl, s, f, "L624-L657", r, "alternate=yes style sheets are skipped."⟩,
    ⟨``attribute_ci_custom, .impl, s, f, "L659-L678", r, "Attributes are found case-insensitively."⟩,
    ⟨``stylesheet_rel_examples, .impl, s, f, "L680-L697", r, "rel lists stylesheet."⟩,
    ⟨``alternate_stylesheet_skipped, .impl, s, f, "L680-L697", r, "rel=alternate stylesheet is skipped."⟩,
    ⟨``css_type_examples, .impl, s, f, "L699-L703", r, "Blank or text/css types are CSS."⟩,
    ⟨``pseudo_attributes_examples, .impl, s, f, "L705-L757", r, "Pseudo-attributes need quoted values."⟩,
    ⟨``skip_ws_example, .impl, s, f, "L759-L765", r, "Leading whitespace is skipped."⟩,
    ⟨``preserve_whitespace_text, .impl, s, f, "L767-L770", ["text.WhiteSpace"], "Text keeps whitespace nodes."⟩,
    ⟨``aggregate_examples, .impl, s, f, "L772-L837", ["text.WhiteSpace"], "Element content joins text nodes."⟩,
    ⟨``absolute_base_uri_blank, .impl, s, f, "L839-L852", ["linking.IRIReference"], "Blank base URIs are ignored."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLinkedStylesheets
