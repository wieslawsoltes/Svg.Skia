import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.cs — SVG font selection, altGlyph resolution, requests

  * `TryGetLayout`: SVG fonts can be disabled; empty text, non-positive sizes, detached elements
    and blank families never use SVG fonts. `altGlyph` (SVG 1.1 §10.14) is resolved first; then each
    requested family in order, and within a family the compatible faces ordered by style distance,
    then weight distance, then registration order (§20.8 / CSS 2 font matching).
  * altGlyph resolution follows `glyph`, `glyphRef`, `altGlyphDef` and `altGlyphItem` references
    with cycle protection; a glyph sequence fails if any `glyphRef` fails, and all glyphs must come
    from one font.
  * Requests: quoted families are unquoted, the nearest `xml:lang`/`lang` decides the language,
    and font weights map to the nearest hundred.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontSelection

/-! ## Layout selection -/

inductive Gate | disabled | noText | noSize | detached | noFamily | noFonts | ok
  deriving DecidableEq, Repr

/-- `TryGetLayout` / `HasFontEntries` gates. -/
def gate (enabled : Bool) (textEmpty isEmptyAltGlyph : Bool) (size : Int) (hasDocument familyBlank hasEntries : Bool) : Gate :=
  if !enabled then .disabled
  else if size ≤ 0 then .noSize
  else if textEmpty && !isEmptyAltGlyph then .noText
  else if !hasDocument then .detached
  else if familyBlank then .noFamily
  else if !hasEntries then .noFonts
  else .ok

theorem svg_fonts_disabled (t a : Bool) (s : Int) (d b e : Bool) : gate false t a s d b e = .disabled := rfl
theorem empty_text_no_svg_font (s : Int) (h : 0 < s) : gate true true false s true false true = .noText := by
  simp [gate]; omega
theorem empty_alt_glyph_allowed (s : Int) (h : 0 < s) : gate true true true s true false true = .ok := by
  simp [gate]; omega

def hasEntries (enabled hasDocument familyBlank registered : Bool) : Bool := enabled && hasDocument && !familyBlank && registered

theorem detached_no_entries (e b r : Bool) : hasEntries e false b r = false := by cases e <;> rfl

/-- `IsCompatibleLayoutCandidate`. -/
def compatible (variantOk styleOk supportsAny : Bool) : Bool := variantOk && styleOk && supportsAny

theorem unsupported_range_incompatible (v s : Bool) : compatible v s false = false := by cases v <;> cases s <;> rfl

/-- Candidate ordering: (style distance, weight distance, order). -/
def candidateKey (styleDist weightDist order : Nat) : Nat × Nat × Nat := (styleDist, weightDist, order)

def candidateLess (a b : Nat × Nat × Nat) : Bool :=
  a.1 < b.1 || (a.1 = b.1 && (a.2.1 < b.2.1 || (a.2.1 = b.2.1 && a.2.2 < b.2.2)))

theorem style_before_weight : candidateLess (candidateKey 0 300 5) (candidateKey 1 0 0) = true := by decide
theorem weight_before_order : candidateLess (candidateKey 0 100 9) (candidateKey 0 200 0) = true := by decide

/-- Families are tried in order: the first family that yields a layout wins. -/
def firstLayout {L : Type} (families : List (Option L)) : Option L := families.findSome? id

theorem first_family_wins {L : Type} (l : L) (rest : List (Option L)) : firstLayout (some l :: rest) = some l := rfl
theorem missing_family_skipped {L : Type} (rest : List (Option L)) : firstLayout (none :: rest) = firstLayout rest := rfl

/-! ## altGlyph -/

/-- `TryCreateAltGlyphLayout`: glyphs from several fonts cannot be laid out together. -/
def altLayout (fonts : List Nat) : Bool :=
  match fonts with | [] => false | f :: fs => fs.all (· == f)

theorem single_font_alt_glyphs : altLayout [3, 3, 3] = true := by decide
theorem mixed_font_alt_glyphs : altLayout [3, 4] = false := by decide
theorem no_alt_glyphs : altLayout [] = false := rfl

/-- `TryResolveAltGlyphEntries`: the reference first, then the `glyphRef` name. -/
def altEntries {E : Type} (byReference byName : Option (List E)) : Option (List E) := byReference <|> byName

theorem reference_before_glyph_ref {E : Type} (r : List E) (n : Option (List E)) : altEntries (some r) n = some r := rfl

/-- `TryResolveReferencedAltGlyphTarget`: a revisited element fails (cycle protection). -/
def follow (visited : List Nat) (target : Option Nat) : Bool := match target with | some t => t ∉ visited | none => false

theorem cyclic_alt_glyph_reference (t : Nat) (v : List Nat) (h : t ∈ v) : follow v (some t) = false := by simp [follow, h]
theorem missing_alt_glyph_target (v : List Nat) : follow v none = false := rfl

/-- `TryResolveAltGlyphDef`: direct `glyphRef`s first, then the first `altGlyphItem` that resolves. -/
def altGlyphDef {E : Type} (direct : Option (List E)) (items : List (Option (List E))) : Option (List E) :=
  direct <|> items.findSome? id

theorem direct_refs_first {E : Type} (d : List E) (is : List (Option (List E))) : altGlyphDef (some d) is = some d := rfl
theorem first_resolvable_item {E : Type} (x : List E) (rest : List (Option (List E))) :
    altGlyphDef none (none :: some x :: rest) = some x := rfl

/-- `TryResolveGlyphRefSequence`: all-or-nothing, non-empty. -/
def sequence {E : Type} (refs : List (Option E)) : Option (List E) :=
  match refs.mapM id with | some [] => none | r => r

theorem failed_ref_fails_sequence {E : Type} (a : E) : sequence [some a, none] = none := rfl
theorem empty_sequence_fails {E : Type} : sequence ([] : List (Option E)) = none := rfl

/-- `TryResolveGlyphRef`: a single referenced glyph, else the `glyphRef` name. -/
def glyphRef {E : Type} (referenced : Option (List E)) (byName : Option E) : Option E :=
  match referenced with | some [e] => some e | _ => byName

theorem single_reference_used {E : Type} (e : E) (n : Option E) : glyphRef (some [e]) n = some e := rfl
theorem multi_reference_falls_back {E : Type} (a b : E) (n : Option E) : glyphRef (some [a, b]) n = n := rfl

/-! ## Requests -/

/-- `SplitFamilies`: comma list, trimmed, unquoted, blanks dropped. -/
def families (parts : List String) : List String := parts.filter (· ≠ "")

theorem blank_family_dropped : families ["a", "", "b"] = ["a", "b"] := by decide

/-- `GetLanguage` / `TryGetLanguage`: the nearest element declaring a language. -/
def language (chain : List (Option String)) : Option String := chain.findSome? id

theorem nearest_language (l : String) (rest : List (Option String)) : language (some l :: rest) = some l := rfl
theorem undeclared_language : language [none, none] = none := rfl

/-- `NormalizeLanguageTag`: `_` becomes `-`. -/
def normalizeTag (s : List Char) : List Char := s.map fun c => if c = '_' then '-' else c

theorem underscore_tag : normalizeTag "en_US".toList = "en-US".toList := by decide

/-- `GetDirection`: only the element's own `direction="rtl"` attribute (not inherited) is read. -/
def direction (ownAttribute : Option String) : Bool := ownAttribute == some "rtl"

theorem own_rtl_attribute : direction (some "rtl") = true := rfl
theorem direction_not_inherited : direction none = false := rfl

/-- `NormalizeFontStyle` / `NormalizeFontVariant`. -/
inductive Style | normal | italic | oblique | other
  deriving DecidableEq, Repr

def normalizeStyle : Style → Style | .italic => .italic | .oblique => .oblique | _ => .normal

theorem unknown_style_normal : normalizeStyle .other = .normal := rfl

def normalizeVariant (smallCaps : Bool) : Bool := smallCaps

theorem normal_variant : normalizeVariant false = false := rfl

/-- `NormalizeFontWeight`: the heaviest flagged weight; normal/unknown → 400. -/
def weight (flags : List Nat) : Nat := (flags.filter (fun w => w ∈ [100, 200, 300, 400, 500, 600, 700, 800, 900])).foldl max 0 |> fun w => if w = 0 then 400 else w

theorem bold_flag_700 : weight [700] = 700 := by decide
theorem no_weight_flags_normal : weight [] = 400 := by decide
theorem heaviest_flag_wins : weight [300, 900] = 900 := by decide

/-! ## Layout output -/

/-- `GetBounds`: relative bounds translated by the start point; empty stays empty. -/
def bounds (rel : Option (Int × Int)) (x y : Int) : Option (Int × Int) := rel.map fun (a, b) => (a + x, b + y)

theorem empty_layout_bounds (x y : Int) : bounds none x y = none := rfl

/-- `AppendPath` / `Draw`: one path per glyph placement that has a path. -/
def drawnGlyphs (paths : List (Option Nat)) : List Nat := paths.filterMap id

theorem pathless_glyph_not_drawn (rest : List (Option Nat)) : drawnGlyphs (none :: rest) = drawnGlyphs rest := rfl
theorem path_count_bounded (ps : List (Option Nat)) : (drawnGlyphs ps).length ≤ ps.length := List.length_filterMap_le _ _

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.cs"
  [ ⟨``svg_fonts_disabled, .impl, s, f, "L39-L129", [], "SVG fonts can be disabled."⟩,
    ⟨``empty_text_no_svg_font, .impl, s, f, "L39-L129", [], "Empty text uses no SVG font."⟩,
    ⟨``empty_alt_glyph_allowed, .impl, s, f, "L39-L129", ["text.AltGlyphElement"], "Empty altGlyph elements still resolve glyphs."⟩,
    ⟨``first_family_wins, .impl, s, f, "L39-L129", ["fonts.GlyphSelectionRules"], "The first family with a layout wins."⟩,
    ⟨``missing_family_skipped, .impl, s, f, "L39-L129", [], "Families without SVG fonts are skipped."⟩,
    ⟨``style_before_weight, .impl, s, f, "L39-L129", [], "Style distance outranks weight distance."⟩,
    ⟨``weight_before_order, .impl, s, f, "L39-L129", [], "Weight distance outranks registration order."⟩,
    ⟨``detached_no_entries, .impl, s, f, "L131-L145", [], "Detached text has no SVG font entries."⟩,
    ⟨``unsupported_range_incompatible, .impl, s, f, "L147-L152", ["fonts.FontFaceElement"], "Faces whose unicode-range excludes the text are skipped."⟩,
    ⟨``single_font_alt_glyphs, .impl, s, f, "L168-L202", ["text.AltGlyphElement"], "altGlyph sequences from one font render."⟩,
    ⟨``mixed_font_alt_glyphs, .impl, s, f, "L168-L202", [], "altGlyph sequences mixing fonts fall back."⟩,
    ⟨``no_alt_glyphs, .impl, s, f, "L168-L202", [], "Empty altGlyph resolutions fall back."⟩,
    ⟨``reference_before_glyph_ref, .impl, s, f, "L204-L225", ["text.AltGlyphElement"], "xlink:href is tried before glyphRef."⟩,
    ⟨``cyclic_alt_glyph_reference, .impl, s, f, "L227-L263", [], "Cyclic altGlyph references fail."⟩,
    ⟨``missing_alt_glyph_target, .impl, s, f, "L227-L263", [], "Missing altGlyph targets fail."⟩,
    ⟨``direct_refs_first, .impl, s, f, "L271-L295", ["text.AlternateGlyphDefinitions"], "Direct glyphRefs in altGlyphDef come first."⟩,
    ⟨``first_resolvable_item, .impl, s, f, "L271-L295", ["text.AlternateGlyphDefinitions"], "Otherwise the first resolvable altGlyphItem is used."⟩,
    ⟨``failed_ref_fails_sequence, .impl, s, f, "L297-L318", [], "A failed glyphRef fails its sequence."⟩,
    ⟨``empty_sequence_fails, .impl, s, f, "L297-L318", [], "Empty glyphRef sequences fail."⟩,
    ⟨``single_reference_used, .impl, s, f, "L320-L342", [], "glyphRef references resolve to a single glyph."⟩,
    ⟨``multi_reference_falls_back, .impl, s, f, "L320-L342", [], "Multi-glyph references fall back to glyphRef names."⟩,
    ⟨``blank_family_dropped, .impl, s, f, "L393-L400", ["attribute.font-family"], "Blank family names are dropped."⟩,
    ⟨``nearest_language, .impl, s, f, "L402-L413", ["struct.LangSpaceAttrs"], "The nearest xml:lang applies."⟩,
    ⟨``undeclared_language, .impl, s, f, "L415-L444", [], "Without lang attributes there is no language."⟩,
    ⟨``underscore_tag, .impl, s, f, "L415-L444", [], "Language tags use hyphens."⟩,
    ⟨``own_rtl_attribute, .impl, s, f, "L451-L460", ["property.direction"], "direction=rtl reverses SVG-font runs."⟩,
    ⟨``direction_not_inherited, .impl, s, f, "L451-L460", [], "SVG-font direction is read from the element only."⟩,
    ⟨``unknown_style_normal, .impl, s, f, "L462-L470", [], "Unknown styles normalise to normal."⟩,
    ⟨``normal_variant, .impl, s, f, "L472-L477", [], "Only small-caps is a variant."⟩,
    ⟨``bold_flag_700, .impl, s, f, "L479-L520", ["attribute.font-weight"], "bold is weight 700."⟩,
    ⟨``no_weight_flags_normal, .impl, s, f, "L479-L520", [], "Unknown weights are 400."⟩,
    ⟨``heaviest_flag_wins, .impl, s, f, "L479-L520", [], "The heaviest weight flag wins."⟩,
    ⟨``empty_layout_bounds, .impl, s, f, "L547-L559", [], "Empty layouts have empty bounds."⟩,
    ⟨``pathless_glyph_not_drawn, .impl, s, f, "L561-L575", [], "Glyphs without outlines add no path."⟩,
    ⟨``path_count_bounded, .impl, s, f, "L577-L585", [], "At most one path is drawn per glyph."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontSelection
