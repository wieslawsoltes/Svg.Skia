import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part04/Part05.cs — stylesheet loading

  * Media context: the root `width`/`height` in absolute units, else the intrinsic `viewBox`
    size, else the 480×360 harness screen; percentages resolve against the same base.
  * Absolute units: `1in = 2.54cm = 25.4mm = 72pt = 6pc` at the document PPI.
  * External stylesheets (SVG 1.1 §6.3, `@import`): blank or unresolvable references load nothing;
    the external-resource policy is checked first; `data:` stylesheets are decoded in place; other
    non-file URIs are never fetched; the import chain rejects cycles and is restored on failure.
  * Policies: `Disabled` loads nothing, `SameDocumentAndDataOnly` only `data:`, `SameOrigin` also
    same-origin resources (same scheme/host/port, or files under the base directory).
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssStylesheetSecurity

/-! ## Capacity and identifiers -/

def maxCapacity : Int := 2147483646

/-- `SaturatingAddCapacity`. -/
def saturatingAdd (cur add : Int) : Int :=
  if add ≤ 0 then cur else if cur ≥ maxCapacity - add then maxCapacity else cur + add

theorem saturating_add_bounded (cur add : Int) (h : cur ≤ maxCapacity) : saturatingAdd cur add ≤ maxCapacity := by
  unfold saturatingAdd; split <;> (try split) <;> omega
theorem saturating_add_nonpositive (cur add : Int) (h : add ≤ 0) : saturatingAdd cur add = cur := by
  simp [saturatingAdd, h]
theorem saturating_add_grows (cur add : Int) (h : cur ≤ maxCapacity) : cur ≤ saturatingAdd cur add := by
  unfold saturatingAdd; split <;> (try split) <;> omega

/-- `IsCssIdentifierCharacter`. -/
def isCssIdentChar (c : Char) : Bool := c.isAlphanum || c = '-' || c = '_'

theorem ident_char_classes :
    isCssIdentChar 'a' = true ∧ isCssIdentChar '7' = true ∧ isCssIdentChar '(' = false ∧
      isCssIdentChar ' ' = false := by decide +kernel

/-! ## Media context -/

inductive Unit' | px | user | inch | cm | mm | pt | pc | percent | em | ex
  deriving DecidableEq

/-- `TryResolveAbsolutePixels`. -/
def absolutePixels (ppi : Rat) (u : Unit') (v : Rat) : Option Rat :=
  match u with
  | .px | .user => some v
  | .inch => some (v * ppi)
  | .cm => some (v / (254 / 100) * ppi)
  | .mm => some (v / (254 / 10) * ppi)
  | .pt => some (v / 72 * ppi)
  | .pc => some (v / 6 * ppi)
  | _ => none

theorem absolute_units_agree :
    absolutePixels 96 .inch 1 = some 96 ∧ absolutePixels 96 .cm (254 / 100) = some 96 ∧
      absolutePixels 96 .mm (254 / 10) = some 96 ∧ absolutePixels 96 .pt 72 = some 96 ∧
      absolutePixels 96 .pc 6 = some 96 := by decide +kernel
theorem pixels_unscaled (ppi v : Rat) : absolutePixels ppi .px v = some v ∧ absolutePixels ppi .user v = some v :=
  ⟨rfl, rfl⟩
theorem relative_units_unresolved (ppi v : Rat) :
    absolutePixels ppi .em v = none ∧ absolutePixels ppi .percent v = none := ⟨rfl, rfl⟩

/-- `ResolveViewportDimension`. -/
def viewportDimension (ppi : Rat) (u : Unit') (v : Rat) (explicit : Bool) (intrinsic fallback : Rat) : Rat :=
  if !explicit && intrinsic > 0 then intrinsic
  else match absolutePixels ppi u v with
    | some p => p
    | none =>
      if u = .percent then (if intrinsic > 0 then intrinsic else fallback) * v / 100
      else if intrinsic > 0 then intrinsic else fallback

theorem implicit_uses_intrinsic (ppi v i f : Rat) (u : Unit') (h : i > 0) :
    viewportDimension ppi u v false i f = i := by simp [viewportDimension, h]
theorem explicit_absolute_wins (ppi v i f : Rat) :
    viewportDimension ppi .px v true i f = v := by simp [viewportDimension, absolutePixels]
theorem percent_of_fallback : viewportDimension 96 .percent 50 true 0 480 = 240 := by decide +kernel
theorem percent_of_intrinsic : viewportDimension 96 .percent 50 true 200 480 = 100 := by decide +kernel
theorem relative_unit_falls_back : viewportDimension 96 .em 3 true 0 360 = 360 := by decide +kernel

/-- `ResolveMediaContext`: negative viewBox sizes count as absent. -/
def mediaContext (ppi : Rat) (wu hu : Unit') (w h : Rat) (hasW hasH : Bool) (vbW vbH : Rat) : Rat × Rat :=
  let iw := if vbW > 0 then vbW else 0
  let ih := if vbH > 0 then vbH else 0
  (viewportDimension ppi wu w hasW iw 480, viewportDimension ppi hu h hasH ih 360)

theorem no_size_uses_harness_screen : mediaContext 96 .percent .percent 100 100 false false 0 0 = (480, 360) := by
  decide +kernel
theorem negative_viewbox_ignored : mediaContext 96 .percent .percent 100 100 false false (-10) (-10) = (480, 360) := by
  decide +kernel
theorem viewbox_size_used : mediaContext 96 .percent .percent 100 100 false false 200 100 = (200, 100) := by decide +kernel

/-! ## Policies and origins -/

inductive Policy | disabled | sameDocumentAndDataOnly | sameOrigin | allowAll
  deriving DecidableEq

structure Uri' where
  absolute : Bool
  isFile : Bool
  scheme : String
  host : String
  port : Nat
  path : List Char

def isData (u : Uri') : Bool := u.absolute && u.scheme == "data"

/-- `EnsureTrailingDirectorySeparator`. -/
def ensureTrailingSep (p : List Char) : List Char :=
  if p.getLast? = some '/' ∨ p.getLast? = some '\\' then p else p ++ ['/']

theorem trailing_sep_idempotent (p : List Char) : ensureTrailingSep (ensureTrailingSep p) = ensureTrailingSep p := by
  unfold ensureTrailingSep; split <;> simp_all

/-- `IsFileResourceUnderBaseDirectory` (paths already full; base is the directory). -/
def underBaseDir (baseDir resource : List Char) : Bool :=
  !baseDir.isEmpty && (ensureTrailingSep baseDir).isPrefixOf resource

theorem sibling_prefix_not_under_base : underBaseDir "/a/b".toList "/a/bc/x.css".toList = false := by decide +kernel
theorem child_under_base : underBaseDir "/a/b".toList "/a/b/x.css".toList = true := by decide +kernel
theorem empty_base_rejected (r : List Char) : underBaseDir [] r = false := rfl

/-- `IsSameOriginStylesheet`. -/
def sameOrigin (r : Uri') (base : Option Uri') : Bool :=
  match base with
  | none => false
  | some b =>
    if !b.absolute || !r.absolute then false
    else if r.isFile || b.isFile then b.isFile && r.isFile && underBaseDir b.path r.path
    else r.scheme == b.scheme && r.host == b.host && r.port == b.port

theorem no_base_not_same_origin (r : Uri') : sameOrigin r none = false := rfl
theorem relative_resource_not_same_origin (r b : Uri') (h : r.absolute = false) : sameOrigin r (some b) = false := by
  simp [sameOrigin, h]
theorem different_port_not_same_origin (r b : Uri') (hr : r.absolute) (hb : b.absolute)
    (hf : r.isFile = false) (hbf : b.isFile = false) (hp : r.port ≠ b.port) : sameOrigin r (some b) = false := by
  simp [sameOrigin, hr, hb, hf, hbf, hp]
theorem web_origin_reflexive (r : Uri') (hr : r.absolute) (hf : r.isFile = false) : sameOrigin r (some r) = true := by
  simp [sameOrigin, hr, hf]

/-- `AllowsStylesheetResource` without a policy base URI. -/
def allows (p : Policy) (u : Uri') (base : Option Uri') (minDataPolicy : Policy) : Bool :=
  match p with
  | .disabled => false
  | .sameDocumentAndDataOnly => isData u && minDataPolicy == .sameDocumentAndDataOnly
  | .sameOrigin => isData u || sameOrigin u base
  | .allowAll => true

theorem disabled_loads_nothing (u : Uri') (b : Option Uri') (m : Policy) : allows .disabled u b m = false := rfl
theorem data_only_rejects_files (u : Uri') (b : Option Uri') (m : Policy) (h : isData u = false) :
    allows .sameDocumentAndDataOnly u b m = false := by simp [allows, h]
theorem same_origin_allows_data (u : Uri') (b : Option Uri') (m : Policy) (h : isData u = true) :
    allows .sameOrigin u b m = true := by simp [allows, h]
theorem policies_nested (u : Uri') (b : Option Uri') :
    allows .sameDocumentAndDataOnly u b .sameDocumentAndDataOnly = true → allows .sameOrigin u b .sameOrigin = true := by
  intro h
  cases hd : isData u <;> simp_all [allows]

/-! ## Loading and the import chain -/

inductive Enter | entered (chain : Option (List String)) | cycle | tooDeep
  deriving DecidableEq

/-- `TryEnterImportChain` (depth limit `maxDepth`). -/
def enterChain (maxDepth : Nat) (chain : Option (List String)) (key : String) : Enter :=
  match chain with
  | none => .entered none
  | some c => if key ∈ c then .cycle else if c.length + 1 > maxDepth then .tooDeep else .entered (some (key :: c))

theorem cycle_rejected (d : Nat) (c : List String) (k : String) (h : k ∈ c) : enterChain d (some c) k = .cycle := by
  simp [enterChain, h]
theorem untracked_chain_always_enters (d : Nat) (k : String) : enterChain d none k = .entered none := rfl
theorem import_depth_limited (c : List String) (k : String) (h : k ∉ c) (hd : c.length + 1 > 16) :
    enterChain 16 (some c) k = .tooDeep := by simp [enterChain, h, hd]

structure Request where
  blank : Bool
  resolved : Option Uri'
  allowed : Bool
  key : String
  fileReadable : Bool
  dataDecodes : Bool

/-- `TryLoadStylesheetResource` / `TryLoadDataStylesheet`: loaded?, and the chain afterwards. -/
def load (maxDepth : Nat) (r : Request) (chain : Option (List String)) : Bool × Option (List String) :=
  if r.blank then (false, chain) else
  match r.resolved with
  | none => (false, chain)
  | some u =>
    if !r.allowed then (false, chain)
    else if isData u || u.isFile then
      match enterChain maxDepth chain r.key with
      | .entered c' => if (if isData u then r.dataDecodes else r.fileReadable) then (true, c') else (false, chain)
      | _ => (false, chain)
    else (false, chain)

theorem blank_href_loads_nothing (d : Nat) (r : Request) (c : Option (List String)) (h : r.blank = true) :
    load d r c = (false, c) := by simp [load, h]
theorem disallowed_loads_nothing (d : Nat) (r : Request) (c : Option (List String)) (u : Uri')
    (hb : r.blank = false) (hu : r.resolved = some u) (h : r.allowed = false) : load d r c = (false, c) := by
  simp [load, hb, hu, h]
theorem network_never_fetched (d : Nat) (r : Request) (c : Option (List String)) (u : Uri')
    (hb : r.blank = false) (hu : r.resolved = some u) (hd : isData u = false) (hf : u.isFile = false) :
    load d r c = (false, c) := by simp [load, hb, hu, hd, hf]
theorem failed_load_restores_chain (d : Nat) (r : Request) (c : Option (List String)) :
    (load d r c).1 = false → (load d r c).2 = c := by
  unfold load; split
  · simp
  · split
    · simp
    · split
      · simp
      · split
        · split <;> (try split) <;> (try split) <;> simp_all
        · simp
theorem cyclic_import_not_loaded (d : Nat) (r : Request) (c : List String) (h : r.key ∈ c) :
    (load d r (some c)).1 = false := by
  unfold load; split
  · rfl
  · split
    · rfl
    · split
      · rfl
      · split
        · simp [enterChain, h]
        · rfl

/-! ## `data:` stylesheets -/

inductive Mime | css | plain | other
  deriving DecidableEq
inductive Header | mime (m : Mime) | base64 | charset (c : String) | other
  deriving DecidableEq

/-- Header part of `TryReadDataStylesheet`: (base64, charset) or none for an unsupported type. -/
def readHeaders (hasComma : Bool) (hs : List Header) : Option (Bool × String) :=
  if !hasComma then none else
  let (mime, cs0, rest) := match hs with
    | .mime m :: rest => (m, "", rest)
    | _ => (Mime.plain, "US-ASCII", hs)
  if mime = .other then none else
  some (rest.foldl (fun acc h => match h with
    | .base64 => (true, acc.2)
    | .charset c => (acc.1, c)
    | _ => acc) (false, cs0))

theorem missing_comma_invalid (hs : List Header) : readHeaders false hs = none := rfl
theorem non_css_mime_rejected (hs : List Header) : readHeaders true (.mime .other :: hs) = none := by
  simp [readHeaders]
theorem default_mime_plain_ascii : readHeaders true [] = some (false, "US-ASCII") := rfl
theorem base64_detected : readHeaders true [.mime .css, .charset "utf-8", .base64] = some (true, "utf-8") := rfl
theorem last_charset_wins : readHeaders true [.mime .css, .charset "a", .charset "b"] = some (false, "b") := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part04.cs"
  let g := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part05.cs"
  [ ⟨``saturating_add_bounded, .memory, s, f, "L306-L316", [], "Builder capacity never exceeds the maximum."⟩,
    ⟨``saturating_add_nonpositive, .impl, s, f, "L306-L316", [], "Non-positive increments keep the capacity."⟩,
    ⟨``saturating_add_grows, .impl, s, f, "L306-L316", [], "Capacity never shrinks."⟩,
    ⟨``ident_char_classes, .impl, s, f, "L318-L321", [], "Letters, digits, - and _ are identifier characters."⟩,
    ⟨``no_size_uses_harness_screen, .impl, s, f, "L323-L347", ["attribute.media"], "Without sizes the media context is 480×360."⟩,
    ⟨``negative_viewbox_ignored, .impl, s, f, "L323-L347", [], "Negative viewBox sizes are ignored."⟩,
    ⟨``viewbox_size_used, .impl, s, f, "L323-L347", [], "Implicit sizes use the viewBox."⟩,
    ⟨``implicit_uses_intrinsic, .impl, s, f, "L349-L373", [], "Implicit dimensions use the intrinsic size."⟩,
    ⟨``explicit_absolute_wins, .impl, s, f, "L349-L373", [], "Explicit absolute dimensions win."⟩,
    ⟨``percent_of_fallback, .impl, s, f, "L349-L373", [], "Percentages resolve against the fallback screen."⟩,
    ⟨``percent_of_intrinsic, .impl, s, f, "L349-L373", [], "Percentages resolve against the intrinsic size."⟩,
    ⟨``relative_unit_falls_back, .impl, s, f, "L349-L373", [], "Unresolvable units fall back."⟩,
    ⟨``absolute_units_agree, .spec, s, f, "L375-L409", ["coords.Units"], "1in = 2.54cm = 25.4mm = 72pt = 6pc."⟩,
    ⟨``pixels_unscaled, .impl, s, f, "L375-L409", [], "px and user units are not scaled."⟩,
    ⟨``relative_units_unresolved, .impl, s, f, "L375-L409", [], "Relative units are not absolute."⟩,
    ⟨``blank_href_loads_nothing, .impl, s, f, "L421-L490", ["styling.ReferencingExternalStyleSheets"], "Blank references load nothing."⟩,
    ⟨``disallowed_loads_nothing, .impl, s, f, "L421-L490", [], "Policy-rejected stylesheets load nothing."⟩,
    ⟨``network_never_fetched, .impl, s, f, "L421-L490", [], "Non-file, non-data stylesheets are not fetched."⟩,
    ⟨``failed_load_restores_chain, .impl, s, f, "L421-L490", [], "A failed load leaves the import chain unchanged."⟩,
    ⟨``cyclic_import_not_loaded, .impl, s, f, "L492-L512", [], "A cyclic import is not loaded."⟩,
    ⟨``cycle_rejected, .impl, s, f, "L514-L529", [], "A stylesheet already in the chain is rejected."⟩,
    ⟨``untracked_chain_always_enters, .impl, s, f, "L514-L529", [], "Without a chain every import enters."⟩,
    ⟨``import_depth_limited, .memory, s, f, "L514-L529", [], "Import depth is bounded."⟩,
    ⟨``missing_comma_invalid, .impl, s, g, "L16-L92", ["linking.IRIandURI"], "A data: URI without a comma is invalid."⟩,
    ⟨``non_css_mime_rejected, .impl, s, g, "L16-L92", [], "Non-CSS data stylesheets are rejected."⟩,
    ⟨``default_mime_plain_ascii, .impl, s, g, "L16-L92", [], "data: defaults to text/plain;charset=US-ASCII."⟩,
    ⟨``base64_detected, .impl, s, g, "L16-L92", [], "The base64 flag is detected."⟩,
    ⟨``last_charset_wins, .impl, s, g, "L16-L92", [], "The last charset parameter wins."⟩,
    ⟨``disabled_loads_nothing, .impl, s, g, "L94-L120", [], "Disabled policy loads no stylesheet."⟩,
    ⟨``data_only_rejects_files, .impl, s, g, "L94-L120", [], "Data-only policy rejects non-data stylesheets."⟩,
    ⟨``same_origin_allows_data, .impl, s, g, "L94-L120", [], "Same-origin policy allows data stylesheets."⟩,
    ⟨``policies_nested, .impl, s, g, "L94-L120", [], "Data-only permissions imply same-origin permissions."⟩,
    ⟨``no_base_not_same_origin, .impl, s, g, "L128-L143", [], "Without a base nothing is same-origin."⟩,
    ⟨``relative_resource_not_same_origin, .impl, s, g, "L128-L143", [], "Relative resources are not same-origin."⟩,
    ⟨``different_port_not_same_origin, .impl, s, g, "L128-L143", [], "Different ports are different origins."⟩,
    ⟨``web_origin_reflexive, .impl, s, g, "L128-L143", [], "A web URI is same-origin with itself."⟩,
    ⟨``sibling_prefix_not_under_base, .impl, s, g, "L145-L164", [], "/a/bc is not under /a/b."⟩,
    ⟨``child_under_base, .impl, s, g, "L145-L164", [], "Children of the base directory are under it."⟩,
    ⟨``empty_base_rejected, .impl, s, g, "L145-L164", [], "An empty base directory admits nothing."⟩,
    ⟨``trailing_sep_idempotent, .impl, s, g, "L166-L175", [], "Adding a trailing separator is idempotent."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssStylesheetSecurity
