import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgDocument.cs — document loading, dimensions and writing

  The upstream-compatible `SvgDocument` entry points validate their arguments, build the
  element tree (text content concatenated, `<style>` elements collected) and apply the joined
  style sheets rule by rule with each selector's specificity (SVG 1.1 §6.4). A document base URI
  must be absolute (§5.3.2). `RasterizeDimensions` keeps the aspect ratio when only one raster
  dimension is given; `Write` emits the SVG 1.1 doctype and an `xml-stylesheet` instruction for
  an external CSS href.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentLoadingCore

abbrev Str := List Char

/-! ## Settings and lazily created state (L53-L147) -/

/-- `GetSystemDpi`: Win32 DPI on Windows, 96 elsewhere. -/
def systemDpi (isWindows : Bool) (win32 : Nat) : Nat := if isWindows then win32 else 96

theorem system_dpi_non_windows (w : Nat) : systemDpi false w = 96 := rfl

/-- `PointsPerInch.get`: cached after the first read. -/
def pointsPerInch (cache : Option Nat) (dpi : Nat) : Nat × Option Nat :=
  match cache with
  | some v => (v, some v)
  | none => (dpi, some dpi)

theorem points_per_inch_cached (v d : Nat) : pointsPerInch (some v) d = (v, some v) := rfl

theorem points_per_inch_first (d : Nat) : (pointsPerInch none d).2 = some d := rfl

/-- `FontDefns`: font faces grouped by family (first-seen family order). -/
def groupFamilies (faces : List (Str × Nat)) : List (Str × List Nat) :=
  faces.foldl (fun acc f =>
    if acc.any (·.1 == f.1) then acc.map (fun g => if g.1 == f.1 then (g.1, g.2 ++ [f.2]) else g)
    else acc ++ [(f.1, [f.2])]) []

theorem font_families_grouped :
    groupFamilies [("A".toList, 1), ("B".toList, 2), ("A".toList, 3)] = [("A".toList, [1, 3]), ("B".toList, [2])] := by decide

/-- `BaseUri.set`: relative URIs are rejected. -/
def setBaseUri (value : Option Bool) : Except Str (Option Bool) :=
  match value with
  | some false => .error "ArgumentException".toList
  | v => .ok v

theorem base_uri_relative_rejected : setBaseUri (some false) = .error "ArgumentException".toList := rfl

theorem base_uri_null_allowed : setBaseUri none = .ok none := rfl

/-- `IdManager.get`: created once. -/
def idManager (current : Option Nat) (fresh : Nat) : Nat := current.getD fresh

theorem id_manager_kept (c f : Nat) : idManager (some c) f = c := rfl

/-! ## Entry points (L267-L374, L550-L559) -/

def openPath (path : Str) (exists' : Bool) : Except Str Unit :=
  if path.isEmpty then .error "ArgumentNullException".toList
  else if !exists' then .error "FileNotFoundException".toList
  else .ok ()

theorem open_path_errors (e : Bool) : openPath [] e = .error "ArgumentNullException".toList ∧
    openPath "a".toList false = .error "FileNotFoundException".toList := ⟨rfl, rfl⟩

def requireArg (present : Bool) : Except Str Unit := if present then .ok () else .error "ArgumentNullException".toList

theorem open_stream_null : requireArg false = .error "ArgumentNullException".toList := rfl

def fromSvg (svg : Str) : Except Str Unit := requireArg !svg.isEmpty

theorem from_svg_empty : fromSvg [] = .error "ArgumentNullException".toList := rfl

theorem open_reader_null : requireArg false = .error "ArgumentNullException".toList ∧ requireArg true = .ok () := ⟨rfl, rfl⟩

/-- Legacy `Open<T>(XmlReader)`: with `DisableDtdProcessing` set, a reader that parses DTDs is refused
    and the wrapping reader ignores them; otherwise DTDs are parsed (the compatibility loader's contract). -/
inductive Dtd | parse | ignore | prohibit
  deriving DecidableEq
def legacyReaderOpen (disableDtd : Bool) (inner : Dtd) : Except Str Dtd :=
  if disableDtd && inner == .parse then .error "InvalidOperationException".toList
  else .ok (if disableDtd then .ignore else .parse)

theorem legacy_reader_honours_dtd_flag :
    legacyReaderOpen true .parse = .error "InvalidOperationException".toList ∧
    legacyReaderOpen true .prohibit = .ok .ignore ∧
    legacyReaderOpen false .parse = .ok .parse := ⟨rfl, rfl, rfl⟩

theorem legacy_reader_never_parses_when_disabled (d : Dtd) : legacyReaderOpen true d ≠ .ok .parse := by
  cases d <;> simp [legacyReaderOpen]

theorem open_xml_document_null : (requireArg false).toOption = none := rfl

/-! ## Create (L376-L543) -/

/-- Joined style sheet text: document styles, then supplied CSS, separated by newlines. -/
def joinedCss (styles : List Str) (css : Option Str) : Str :=
  let all := styles ++ css.toList
  match all with
  | [] => []
  | s :: rest => rest.foldl (fun acc t => acc ++ ['\n'] ++ t) s

theorem joined_css_example : joinedCss ["a{}".toList] (some "b{}".toList) = "a{}\nb{}".toList := by decide

/-- Each rule styles its matches with every declaration, at the selector's specificity. -/
def applyRules (rules : List (List Nat × List Str × Nat)) : List (Nat × Str × Nat) :=
  rules.flatMap fun (els, decls, spec) => els.flatMap fun e => decls.map (e, ·, spec)

theorem apply_rules_order :
    applyRules [([1, 2], ["fill".toList], 10)] = [(1, "fill".toList, 10), (2, "fill".toList, 10)] := by decide

/-- End-tag handling: content from text nodes, `<style>` elements collected. -/
def endElement (nodes : List (Bool × Str)) : Option Str :=
  if nodes.any (·.1) then some (nodes.flatMap (·.2)) else none

theorem end_element_examples :
    endElement [(true, "a".toList), (false, "b".toList)] = some "ab".toList ∧ endElement [(false, "b".toList)] = none := by
  decide

def collectStyles (isStyle : List Bool) : Nat := (isStyle.filter id).length

theorem collect_styles_count : collectStyles [true, false, true] = 2 := rfl

/-! ## RasterizeDimensions (L568-L587) and Write (L606-L624) -/

def truncate (r : Rat) : Rat := (r.floor : Rat)

def rasterize (w h : Rat) (rw rh : Nat) : Rat × Rat :=
  if w = 0 then (w, h)
  else
    let ratio := h / w
    let w' : Rat := if rw > 0 then rw else w
    let h' : Rat := if rh > 0 then rh else h
    if rh = 0 && rw > 0 then (w', truncate (rw * ratio))
    else if rh > 0 && rw = 0 then (truncate (rh / ratio), h')
    else (w', h')

theorem rasterize_examples :
    rasterize 200 100 50 0 = (50, 25) ∧ rasterize 200 100 0 30 = (60, 30) ∧ rasterize 0 100 50 0 = (0, 100) ∧
    rasterize 200 100 10 20 = (10, 20) := by decide +kernel

/-- `Write(stream)`: doctype, optional style sheet instruction, then the document. -/
inductive Part where
  | doctype | stylesheet (href : Str) | body
  deriving DecidableEq

def writeParts (externalCss : Str) : List Part :=
  [.doctype] ++ (if externalCss.isEmpty then [] else [.stylesheet externalCss]) ++ [.body]

theorem write_parts_examples : writeParts [] = [.doctype, .body] ∧
    writeParts "S_CSS".toList = [.doctype, .stylesheet "S_CSS".toList, .body] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocument"
  let f := "src/Svg.Custom/Compatibility/SvgDocument.cs"
  let r := ["struct.SVGElement"]
  [ ⟨``points_per_inch_cached, .impl, s, f, "L53-L53", ["coords.Units"], "The DPI is cached."⟩,
    ⟨``system_dpi_non_windows, .impl, s, f, "L76-L96", ["coords.Units"], "Non-Windows systems use 96 DPI."⟩,
    ⟨``font_families_grouped, .impl, s, f, "L98-L107", ["fonts.FontFaceElement"], "Font faces group by family."⟩,
    ⟨``base_uri_relative_rejected, .impl, s, f, "L126-L131", ["linking.IRIReference"], "Base URIs must be absolute."⟩,
    ⟨``base_uri_null_allowed, .impl, s, f, "L126-L131", ["linking.IRIReference"], "The base URI may be cleared."⟩,
    ⟨``id_manager_kept, .impl, s, f, "L139-L147", ["attribute.id"], "The id manager is created once."⟩,
    ⟨``open_path_errors, .impl, s, f, "L267-L285", r, "Paths must exist."⟩,
    ⟨``open_stream_null, .impl, s, f, "L315-L330", r, "A null stream throws."⟩,
    ⟨``from_svg_empty, .impl, s, f, "L336-L353", r, "Empty SVG text throws."⟩,
    ⟨``open_reader_null, .impl, s, f, "L359-L382", r, "A null reader throws."⟩,
    ⟨``legacy_reader_honours_dtd_flag, .impl, s, f, "L359-L382", r, "Legacy reader opens honour DisableDtdProcessing."⟩,
    ⟨``legacy_reader_never_parses_when_disabled, .impl, s, f, "L359-L382", r, "Disabled DTD processing is never re-enabled."⟩,
    ⟨``joined_css_example, .impl, s, f, "L384-L439", ["styling.StyleElement"], "Style sheets are joined in order."⟩,
    ⟨``apply_rules_order, .impl, s, f, "L384-L439", ["styling.StylingWithCSS"], "Rules apply with their specificity."⟩,
    ⟨``end_element_examples, .impl, s, f, "L447-L551", ["text.WhiteSpace"], "Text nodes form the content."⟩,
    ⟨``collect_styles_count, .impl, s, f, "L447-L551", ["styling.StyleElement"], "style elements are collected."⟩,
    ⟨``open_xml_document_null, .impl, s, f, "L558-L567", r, "A null XmlDocument throws."⟩,
    ⟨``rasterize_examples, .impl, s, f, "L576-L595", ["coords.ViewportSpace"], "One raster dimension keeps the ratio."⟩,
    ⟨``write_parts_examples, .impl, s, f, "L614-L632", ["styling.ReferencingExternalStyleSheets"], "External CSS is written as a PI."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentLoadingCore
