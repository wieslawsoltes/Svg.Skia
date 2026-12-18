import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs — `@font-face` document fonts

  * Document fonts (CSS Fonts 3 §4) come from `@font-face` rules in the document's style sources;
    each rule needs a non-blank `font-family` and a `src`, and every `url(…)` source becomes a
    candidate face with the rule's weight, stretch and style.
  * Sources must pass the external-resource policy and a supported format (`woff`, `truetype`,
    `opentype`, or a `.woff`/`.ttf`/`.otf`/`data:` source); WOFF 1.0 tables are inflated.
  * Pushing document fonts installs a scope that restores the previous providers when disposed.
  * `data:` font payloads are base64 or percent-decoded; invalid `%` escapes are kept literally.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontFaces

def trimC (l : List Char) : List Char :=
  ((l.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

/-! ## Declarations and lists -/

/-- `ParseCssDeclarations` scanner: (name, value) pairs split at top-level `;`, the first
    top-level `:` separating name and value. -/
def decls : List Char → Option Char → Nat → List Char → Option (List Char) → List (List Char × List Char)
  | [], _, _, name, val =>
      match val with
      | some v => let n := trimC name; let v := trimC v; if n.isEmpty || v.isEmpty then [] else [(n, v)]
      | none => []
  | c :: cs, some q, d, name, val =>
    let q' := if c = q then none else some q
    match val with
    | some v => decls cs q' d name (some (v ++ [c]))
    | none => decls cs q' d (name ++ [c]) none
  | c :: cs, none, d, name, val =>
    let push (x : Char) : List Char × Option (List Char) :=
      match val with | some v => (name, some (v ++ [x])) | none => (name ++ [x], none)
    if c = '"' ∨ c = '\'' then let p := push c; decls cs (some c) d p.1 p.2
    else if c = '(' then let p := push c; decls cs none (d + 1) p.1 p.2
    else if c = ')' ∧ d > 0 then let p := push c; decls cs none (d - 1) p.1 p.2
    else if c = ':' ∧ d = 0 ∧ val.isNone then decls cs none d name (some [])
    else if c = ';' ∧ d = 0 then
      (match val with
       | some v => let n := trimC name; let v := trimC v; if n.isEmpty || v.isEmpty then [] else [(n, v)]
       | none => []) ++ decls cs none d [] none
    else let p := push c; decls cs none d p.1 p.2

def lookupLast (k : List Char) (ds : List (List Char × List Char)) : Option (List Char) :=
  (ds.reverse.find? (·.1 = k)).map (·.2)

theorem declarations_split :
    (decls "font-family: A; src: url(a.ttf)".toList none 0 [] none).length = 2 := by decide
theorem colon_in_url_kept :
    lookupLast "src".toList (decls "src: url(data:font/ttf;base64,AA)".toList none 0 [] none) =
      some "url(data:font/ttf;base64,AA)".toList := by decide
theorem empty_value_dropped : decls "font-family: ;".toList none 0 [] none = [] := by decide
theorem last_declaration_wins :
    lookupLast "font-style".toList (decls "font-style: normal; font-style: italic".toList none 0 [] none) =
      some "italic".toList := by decide

/-- `SplitCssCommaList`: commas outside quotes and parentheses. -/
def commaList : List Char → Option Char → Nat → List Char → List (List Char)
  | [], _, _, cur => let p := trimC cur; if p.isEmpty then [] else [p]
  | c :: cs, some q, d, cur => commaList cs (if c = q then none else some q) d (cur ++ [c])
  | c :: cs, none, d, cur =>
    if c = '"' ∨ c = '\'' then commaList cs (some c) d (cur ++ [c])
    else if c = '(' then commaList cs none (d + 1) (cur ++ [c])
    else if c = ')' ∧ d > 0 then commaList cs none (d - 1) (cur ++ [c])
    else if c = ',' ∧ d = 0 then (let p := trimC cur; if p.isEmpty then [] else [p]) ++ commaList cs none d []
    else commaList cs none d (cur ++ [c])

theorem sources_split :
    (commaList "url(a.woff) format('woff'), url(b.ttf)".toList none 0 []).length = 2 := by decide
theorem comma_in_data_url_kept : (commaList "url(data:x,y)".toList none 0 []).length = 1 := by decide

/-! ## Rules -/

structure Face where
  family : List Char
  sources : Nat
  deriving DecidableEq

/-- `ParseCssFontFaces` acceptance of one rule body. -/
def faceOf (family src : Option (List Char)) (sourceCount : Nat) : Option Face :=
  match family, src with
  | some f, some _ =>
    let t := trimC f
    if t.isEmpty then none else some ⟨(t.dropWhile (· ∈ ['"', '\''])).reverse.dropWhile (· ∈ ['"', '\'']) |>.reverse, sourceCount⟩
  | _, _ => none

theorem family_unquoted : faceOf (some "'My Font'".toList) (some []) 1 = some ⟨"My Font".toList, 1⟩ := by decide
theorem missing_src_skipped (f : List Char) : faceOf (some f) none 1 = none := rfl
theorem blank_family_skipped : faceOf (some "  ".toList) (some []) 1 = none := by decide

/-- `ParseCssFontFaceSources`: only `url(…)` sources; `format()` is lower-cased. -/
inductive Src | url (format : Option String) | local' | other
  deriving DecidableEq

def keepSource : Src → Bool | .url _ => true | _ => false

theorem local_sources_skipped : keepSource .local' = false := rfl

/-! ## Formats and styles -/

/-- `IsSupportedFontFormat`. -/
def supportedFormat (format : Option String) (isData : Bool) (ext : String) : Bool :=
  match format with
  | some f => f ∈ ["woff", "truetype", "opentype", "ttf", "otf"]
  | none => isData || ext ∈ [".woff", ".ttf", ".otf"]

theorem woff2_unsupported : supportedFormat (some "woff2") false ".woff2" = false := by decide
theorem data_uri_supported : supportedFormat none true "" = true := rfl
theorem extension_decides (e : String) (h : e = ".otf") : supportedFormat none false e = true := by
  subst h; decide

/-- `ParseFontWeight`: numbers clamp to 1..1000; `bold`/`bolder` are 700; else 400. -/
def weight (num : Option Int) (keywordBold : Bool) (blank : Bool) : Int :=
  if blank then 400 else match num with
  | some n => max 1 (min 1000 n)
  | none => if keywordBold then 700 else 400

theorem weight_clamped_high : weight (some 1200) false false = 1000 := rfl
theorem weight_clamped_low : weight (some 0) false false = 1 := rfl
theorem bold_keyword : weight none true false = 700 := rfl
theorem missing_weight_normal (n : Option Int) (b : Bool) : weight n b true = 400 := rfl

/-- `ParseFontWidth` (CSS `font-stretch` keywords → 1..9). -/
def width (kw : String) : Nat :=
  match kw with
  | "ultra-condensed" => 1 | "extra-condensed" => 2 | "condensed" => 3 | "semi-condensed" => 4
  | "semi-expanded" => 6 | "expanded" => 7 | "extra-expanded" => 8 | "ultra-expanded" => 9
  | _ => 5

theorem stretch_keywords_ordered : width "ultra-condensed" < width "condensed" ∧ width "condensed" < width "normal" ∧
    width "normal" < width "ultra-expanded" := by decide

/-- `ParseFontSlant`. -/
def slant (kw : String) : Nat := match kw with | "italic" => 1 | "oblique" => 2 | _ => 0
theorem unknown_style_upright : slant "slanted" = 0 := rfl

/-! ## Scopes and providers -/

/-- `PushDocumentFonts`: (installed providers, scope restores to). `none` = empty scope. -/
def push (empty : Bool) (previous : Option Nat) (provider : Nat) : Option (Option Nat × Option Nat) :=
  if empty && previous.isNone then none
  else some (if empty then none else some provider, previous)

theorem no_fonts_empty_scope (p : Nat) : push true none p = none := rfl
theorem scope_restores_previous (e : Bool) (prev : Nat) (p : Nat) :
    (push e (some prev) p).map (·.2) = some (some prev) := by cases e <;> rfl
theorem empty_nested_scope_hides_outer (prev p : Nat) : push true (some prev) p = some (none, some prev) := rfl

/-- `DocumentFontScope.Dispose`: idempotent. -/
def disposeScope (disposed : Bool) (installed previous : Option Nat) : Option Nat × Bool :=
  if disposed then (installed, true) else (previous, true)

theorem dispose_twice_noop (i p : Option Nat) : disposeScope true i p = (i, true) := rfl
theorem dispose_restores (i p : Option Nat) : (disposeScope false i p).1 = p := rfl

/-- `DisposeDocumentProviders`: only disposable providers are disposed. -/
def disposed (ps : Option (List Bool)) : Nat := (ps.getD []).countP id
theorem null_list_nothing_disposed : disposed none = 0 := rfl

/-- `CreateDocumentFontProvider`: compatibility style sources are used exclusively when present. -/
def fontSources (compat : List Nat) (styleElements : List Nat) : List Nat :=
  if compat.isEmpty then styleElements else compat

theorem compat_sources_win (c s : List Nat) (h : c ≠ []) : fontSources c s = c := by simp [fontSources, h]

/-- `AddCssFontFaces` / `AddCssFontFace`: policy, then typeface creation. -/
def addFace (allowed created : Bool) : Bool := allowed && created
theorem blocked_font_not_added (c : Bool) : addFace false c = false := rfl

/-- `ResolveCssResourceUri`. -/
inductive U | absolute | fragment | relative
  deriving DecidableEq

def resolveUri (u : U) (absoluteBase : Bool) : Bool := u = .relative && absoluteBase
theorem absolute_unchanged (b : Bool) : resolveUri .absolute b = false := rfl
theorem fragment_unchanged (b : Bool) : resolveUri .fragment b = false := rfl
theorem relative_resolved : resolveUri .relative true = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs"
  [ ⟨``no_fonts_empty_scope, .perf, s, f, "L105-L130", ["fonts.FontFaceElement"], "Documents without fonts get an empty scope."⟩,
    ⟨``scope_restores_previous, .impl, s, f, "L105-L130", [], "Scopes remember the previous providers."⟩,
    ⟨``empty_nested_scope_hides_outer, .impl, s, f, "L105-L130", [], "A nested document without fonts hides outer document fonts."⟩,
    ⟨``dispose_twice_noop, .impl, s, f, "L162-L177", [], "Disposing a scope twice does nothing."⟩,
    ⟨``dispose_restores, .impl, s, f, "L162-L177", [], "Disposing restores the previous providers."⟩,
    ⟨``null_list_nothing_disposed, .memory, s, f, "L180-L194", [], "Null provider lists dispose nothing."⟩,
    ⟨``compat_sources_win, .impl, s, f, "L196-L224", [], "Compatibility style sources are used exclusively."⟩,
    ⟨``blocked_font_not_added, .impl, s, f, "L226-L237", [], "Policy-blocked fonts are not added."⟩,
    ⟨``relative_resolved, .impl, s, f, "L239-L250", ["linking.IRIandURI"], "Relative font URLs resolve against the sheet."⟩,
    ⟨``absolute_unchanged, .impl, s, f, "L273-L289", [], "Absolute URLs are unchanged."⟩,
    ⟨``fragment_unchanged, .impl, s, f, "L273-L289", [], "Fragment URLs are unchanged."⟩,
    ⟨``family_unquoted, .impl, s, f, "L291-L337", ["property.font-family"], "Family names are unquoted."⟩,
    ⟨``missing_src_skipped, .impl, s, f, "L291-L337", [], "Rules without src are skipped."⟩,
    ⟨``blank_family_skipped, .impl, s, f, "L291-L337", [], "Rules with a blank family are skipped."⟩,
    ⟨``local_sources_skipped, .impl, s, f, "L339-L364", [], "local() sources are skipped."⟩,
    ⟨``sources_split, .impl, s, f, "L366-L429", [], "src lists split at commas."⟩,
    ⟨``comma_in_data_url_kept, .impl, s, f, "L366-L429", [], "Commas inside url() do not split."⟩,
    ⟨``declarations_split, .impl, s, f, "L431-L509", [], "Declarations split at semicolons."⟩,
    ⟨``colon_in_url_kept, .impl, s, f, "L431-L509", [], "Colons and semicolons inside url() are kept."⟩,
    ⟨``empty_value_dropped, .impl, s, f, "L431-L509", [], "Empty values are dropped."⟩,
    ⟨``last_declaration_wins, .impl, s, f, "L431-L509", [], "The last declaration wins."⟩,
    ⟨``woff2_unsupported, .impl, s, f, "L511-L550", [], "WOFF2 is not supported."⟩,
    ⟨``data_uri_supported, .impl, s, f, "L935-L958", [], "data: fonts need no format."⟩,
    ⟨``extension_decides, .impl, s, f, "L935-L958", [], "Without a format the extension decides."⟩,
    ⟨``weight_clamped_high, .impl, s, f, "L960-L978", ["property.font-weight"], "Weights clamp to 1000."⟩,
    ⟨``weight_clamped_low, .impl, s, f, "L960-L978", [], "Weights clamp to 1."⟩,
    ⟨``bold_keyword, .impl, s, f, "L960-L978", [], "bold is 700."⟩,
    ⟨``missing_weight_normal, .impl, s, f, "L960-L978", [], "Missing weights are normal."⟩,
    ⟨``stretch_keywords_ordered, .impl, s, f, "L980-L994", ["property.font-stretch"], "Stretch keywords are ordered."⟩,
    ⟨``unknown_style_upright, .impl, s, f, "L996-L1004", ["property.font-style"], "Unknown styles are upright."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontFaces
