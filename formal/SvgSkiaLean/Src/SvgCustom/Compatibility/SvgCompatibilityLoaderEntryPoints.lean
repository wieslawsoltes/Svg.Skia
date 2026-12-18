import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs — loader entry points

  The `Open`/`FromSvg` entry points validate their input, pick a base URI (the file path or
  the reader's absolute `BaseURI`) and refuse an `XmlReader` that enables DTD processing when
  DTDs are disabled. `Create` builds the element tree and collects style sources in document
  order (SVG 1.1 §6.2-§6.4): `xml-stylesheet` instructions before the root are queued until the
  root exists, `<style>` contents are collected at their end tags, then supplied CSS (unless
  blank) is appended. Style state is captured for re-application before CSS is applied.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLoaderEntryPoints

abbrev Str := List Char

def blank (s : Str) : Bool := s.all Char.isWhitespace

/-! ## Entry points (L45-L160) -/

/-- `Open(path, …)`: a null path throws; the base URI is the full path. -/
def openPath (path : Option Str) (fullPath : Str → Str) : Except Str Str :=
  match path with
  | none => .error "ArgumentNullException".toList
  | some p => .ok (fullPath p)

theorem open_path_null (f : Str → Str) : openPath none f = .error "ArgumentNullException".toList := rfl

theorem open_path_base (p : Str) (f : Str → Str) : openPath (some p) f = .ok (f p) := rfl

/-- `Open(stream, …)`: presentation attributes are preserved only when capturing state and
    the input may contain style sources. -/
def openStream (hasStream capture mayContain : Bool) : Except Str Bool :=
  if !hasStream then .error "ArgumentNullException".toList else .ok (capture && mayContain)

theorem open_stream_null (c m : Bool) : openStream false c m = .error "ArgumentNullException".toList := rfl

theorem open_stream_preserve (m : Bool) : openStream true false m = .ok false ∧ openStream true true m = .ok m :=
  ⟨rfl, by cases m <;> rfl⟩

/-- `FromSvg(svg, capture)`: null or empty text throws. -/
def fromSvg (svg : Option Str) (capture : Bool) (mayContain : Str → Bool) : Except Str Bool :=
  match svg with
  | none | some [] => .error "ArgumentNullException".toList
  | some s => .ok (capture && mayContain s)

theorem from_svg_empty (c : Bool) (m : Str → Bool) : fromSvg (some []) c m = .error "ArgumentNullException".toList := rfl

/-- `Open(XmlReader, capture)`. -/
def openReader (hasReader dtdDisabled readerParsesDtd : Bool) : Except Str Unit :=
  if !hasReader then .error "ArgumentNullException".toList
  else if dtdDisabled && readerParsesDtd then .error "InvalidOperationException".toList
  else .ok ()

theorem open_reader_dtd_refused : openReader true true true = .error "InvalidOperationException".toList := rfl

theorem open_reader_ok (p : Bool) : openReader true false p = .ok () := by cases p <;> rfl

/-! ## Create (L162-L220) -/

/-- Supplied CSS: whitespace-only CSS counts as none. -/
def withSuppliedCss (styles : List Str) (css : Option Str) : List Str :=
  match css with
  | some c => if blank c then styles else styles ++ [c]
  | none => styles

theorem supplied_blank_css_ignored (st : List Str) : withSuppliedCss st (some " ".toList) = st := rfl

theorem supplied_css_last (st : List Str) (c : Str) (h : blank c = false) : withSuppliedCss st (some c) = st ++ [c] := by
  simp [withSuppliedCss, h]

/-- Whether the style state is captured before CSS is applied. -/
def capturesState (hasStyles capture preserve : Bool) : Bool := hasStyles && (!capture || !preserve)

theorem captures_without_js_state (p : Bool) : capturesState true false p = true := rfl

theorem no_styles_no_capture (c p : Bool) : capturesState false c p = false := rfl

/-! ## Tree construction (L399-L550) -/

/-- Reader events relevant to style collection. -/
inductive Ev where
  | pi (href : Str)
  | root
  | styleEnd (content : Str)
  | linkEnd (href : Str)
  | other

structure Acc where
  hasRoot : Bool
  pending : List Str
  styles : List Str

/-- `load` resolves a linked style sheet; queued instructions are flushed at the root. -/
def step (load : Str → Option Str) (a : Acc) : Ev → Acc
  | .pi h => if a.hasRoot then { a with styles := a.styles ++ (load h).toList } else { a with pending := a.pending ++ [h] }
  | .root => ⟨true, [], a.styles ++ a.pending.filterMap load⟩
  | .styleEnd c => { a with styles := a.styles ++ [c] }
  | .linkEnd h => { a with styles := a.styles ++ (load h).toList }
  | .other => a

def collect (load : Str → Option Str) (evs : List Ev) : List Str := (evs.foldl (step load) ⟨false, [], []⟩).styles

theorem collect_document_order :
    collect some [.pi "p1".toList, .root, .styleEnd "s1".toList, .pi "p2".toList, .linkEnd "l1".toList] =
      ["p1".toList, "s1".toList, "p2".toList, "l1".toList] := rfl

theorem collect_pi_without_root (l : Str → Option Str) (h : Str) : collect l [.pi h] = [] := rfl

theorem collect_unloadable_skipped : collect (fun _ => none) [.root, .linkEnd "x".toList] = [] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocumentCompatibilityLoader"
  let f := "src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs"
  let r := ["styling.StyleElement"]
  [ ⟨``open_path_null, .impl, s, f, "L45-L57", ["linking.IRIReference"], "A null path throws."⟩,
    ⟨``open_path_base, .impl, s, f, "L45-L57", ["linking.IRIReference"], "The file path is the base URI."⟩,
    ⟨``open_stream_null, .impl, s, f, "L79-L103", r, "A null stream throws."⟩,
    ⟨``open_stream_preserve, .impl, s, f, "L79-L103", r, "Preservation needs capture and style tokens."⟩,
    ⟨``from_svg_empty, .impl, s, f, "L110-L130", r, "Empty SVG text throws."⟩,
    ⟨``open_reader_dtd_refused, .impl, s, f, "L137-L160", ["conform.ConformingSVGViewers"], "DTD-enabled readers are refused."⟩,
    ⟨``open_reader_ok, .impl, s, f, "L137-L160", ["conform.ConformingSVGViewers"], "Other readers are accepted."⟩,
    ⟨``supplied_blank_css_ignored, .impl, s, f, "L162-L220", ["styling.StylingWithCSS"], "Blank supplied CSS is ignored."⟩,
    ⟨``supplied_css_last, .impl, s, f, "L162-L220", ["styling.StylingWithCSS"], "Supplied CSS comes last."⟩,
    ⟨``captures_without_js_state, .impl, s, f, "L162-L220", ["styling.StylingWithCSS"], "Style state is captured first."⟩,
    ⟨``no_styles_no_capture, .impl, s, f, "L162-L220", ["styling.StylingWithCSS"], "No styles, no capture."⟩,
    ⟨``collect_document_order, .impl, s, f, "L399-L548", r, "Style sources keep document order."⟩,
    ⟨``collect_pi_without_root, .impl, s, f, "L399-L548", r, "Instructions wait for the root."⟩,
    ⟨``collect_unloadable_skipped, .impl, s, f, "L399-L548", ["styling.ReferencingExternalStyleSheets"], "Unloadable links are skipped."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLoaderEntryPoints
