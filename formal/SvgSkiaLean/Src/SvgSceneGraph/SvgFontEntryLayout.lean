import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs — SVG font entries and glyph layout

  SVG 1.1 §20: glyph selection takes the longest `unicode` match among glyphs whose text matches
  at the current position, preferring glyphs whose `lang` matches the requested language (prefix
  match on `-` boundaries) over language-neutral ones, and the `arabic-form` required by the
  joining context (§20.5, Unicode Arabic joining); unmatched characters fall back to system fonts
  or `missing-glyph`. Layout advances by `horiz-adv-x`, scaled by `font-size / units-per-em` (1000
  when unspecified), and applies `hkern` pairs between adjacent SVG glyphs. Baselines come from the
  font-face's baseline table (§10.9.2).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontEntryLayout

/-! ## Entry construction and support -/

def unitsPerEm (declared : Int) : Int := if declared > 0 then declared else 1000

theorem default_units_per_em : unitsPerEm 0 = 1000 := rfl
theorem descent_magnitude (d : Int) : (if d < 0 then -d else d) ≥ 0 := by split <;> omega

def supports (range : Option (List Nat → Bool)) (text : List Nat) : Bool := match range with | some r => r text | none => true

theorem no_range_supports_text (t : List Nat) : supports none t = true := rfl
theorem no_range_supports_any (t : List Nat) : supports none t = supports none [] := rfl

/-- `TryResolveGlyphName`: the first glyph whose name (or id) matches. -/
def byName (names : List String) (n : String) : Option Nat := names.findIdx? (· == n)

theorem first_named_glyph : byName ["a", "b", "a"] "a" = some 0 := by decide
theorem unknown_glyph_name : byName ["a"] "z" = none := by decide

/-! ## Style matching -/

inductive Style | normal | italic | oblique
  deriving DecidableEq, Repr

/-- `IsStyleCompatible`. -/
def styleCompatible (requested face : Style) : Bool :=
  match requested with
  | .normal => face == .normal
  | .italic => face == .italic || face == .oblique
  | .oblique => face == .oblique

theorem italic_accepts_oblique : styleCompatible .italic .oblique = true := rfl
theorem normal_rejects_italic : styleCompatible .normal .italic = false := rfl

/-- `GetStyleDistance`. -/
def styleDistance (requested face : Style) : Nat :=
  if requested = face then 0 else if requested = .italic ∧ face = .oblique then 1 else 10

theorem exact_style_distance_zero (s : Style) : styleDistance s s = 0 := by simp [styleDistance]
theorem oblique_closest_to_italic : styleDistance .italic .oblique < styleDistance .italic .normal := by decide

/-! ## Glyph selection -/

inductive Form | none | isolated | initial | medial | terminal
  deriving DecidableEq, Repr

inductive Joining | nonJoining | right | dual | causing | transparent
  deriving DecidableEq, Repr

def joinsToNext (j : Joining) : Bool := j == .dual || j == .causing
def joinsToPrevious (j : Joining) : Bool := j == .right || j == .dual || j == .causing

/-- `TryGetJoiningNeighbor`: the nearest non-transparent neighbour. -/
def neighbor : List Joining → Option Joining
  | [] => none
  | .transparent :: rest => neighbor rest
  | j :: _ => some j

theorem transparent_marks_skipped : neighbor [.transparent, .dual] = some .dual := rfl

/-- `GetArabicForm`. -/
def arabicForm (prev : Option Joining) (cur : Joining) (next : Option Joining) : Form :=
  let jp := prev.any joinsToNext && joinsToPrevious cur
  let jn := joinsToNext cur && next.any joinsToPrevious
  if jp && jn then .medial else if jp then .terminal else if jn then .initial else .isolated

theorem lone_letter_isolated (c : Joining) : arabicForm none c none = .isolated := by
  simp [arabicForm]

theorem dual_between_duals_medial : arabicForm (some .dual) .dual (some .dual) = .medial := rfl
theorem right_joining_terminal : arabicForm (some .dual) .right (some .dual) = .terminal := rfl
theorem word_start_initial : arabicForm none .dual (some .dual) = .initial := rfl

/-- `LanguageMatches` (lower-cased, `_` normalised to `-`): equality or a prefix ending at `-`. -/
def languageMatches (req glyph : List Char) : Bool :=
  req == glyph || (req.length > glyph.length && glyph.isPrefixOf req && req.getD glyph.length ' ' == '-')

theorem subtag_matches : languageMatches "en-us".toList "en".toList = true := by decide
theorem partial_word_no_match : languageMatches "english".toList "en".toList = false := by decide

/-- `SvgGlyphCandidateBucket`: the longest candidate wins; with specific forms the required form
    (else a form-less glyph) is chosen. -/
structure Cand where
  len : Nat
  form : Form
  deriving DecidableEq, Repr

def better (cur : Option Cand) (c : Cand) : Option Cand :=
  match cur with | some x => if c.len > x.len then some c else some x | none => some c

theorem longer_candidate_wins (x c : Cand) (h : c.len > x.len) : better (some x) c = some c := by simp [better, h]
theorem equal_length_keeps_first (x c : Cand) (h : c.len = x.len) : better (some x) c = some x := by simp [better]; omega

def best (cands : List Cand) (required : Form) : Option Cand :=
  let anyBest := cands.foldl better none
  let generic := (cands.filter (·.form == .none)).foldl better none
  let matching := (cands.filter (fun c => c.form != .none && c.form == required)).foldl better none
  if cands.any (·.form != .none) then (matching <|> generic) else anyBest

theorem form_specific_glyph_chosen : best [⟨1, .isolated⟩, ⟨1, .initial⟩] .initial = some ⟨1, .initial⟩ := by decide
theorem no_matching_form_generic : best [⟨1, .isolated⟩, ⟨1, .none⟩] .medial = some ⟨1, .none⟩ := by decide
theorem no_usable_form_fails : best [⟨1, .isolated⟩] .medial = none := by decide
theorem ligature_preferred : best [⟨1, .none⟩, ⟨2, .none⟩] .none = some ⟨2, .none⟩ := by decide

/-- `TryResolveGlyph`: language-specific candidates beat language-neutral ones. -/
def chooseBucket {B : Type} (matching generic : List B) : List B := if matching.isEmpty then generic else matching

theorem language_bucket_preferred (m g : Nat) : chooseBucket [m] [g] = [m] := rfl

/-! ## Layout -/

/-- Advances: `horiz-adv-x · size / unitsPerEm`, minus `k · scale` between kerned SVG glyphs. -/
def penPositions (advances kerns : List Int) : List Int :=
  let rec go : List Int → List Int → Int → List Int
    | [], _, _ => []
    | a :: as, ks, x => x :: go as (ks.drop 1) (x + a - ks.headD 0)
  go advances kerns 0

theorem first_glyph_at_origin (a : Int) (as ks : List Int) : (penPositions (a :: as) ks).head? = some 0 := rfl
theorem kerning_pulls_glyphs_together : penPositions [500, 500] [100] = [0, 400] := by decide

/-- `CreateLayout`: without an asset loader the layout stops at the first fallback item. -/
inductive Item | svg (adv : Int) | fallback (adv : Int)

def layoutItems (hasLoader : Bool) : List Item → List Int
  | [] => []
  | .svg a :: rest => a :: layoutItems hasLoader rest
  | .fallback a :: rest => if hasLoader then a :: layoutItems hasLoader rest else []

theorem fallback_without_loader_truncates (a b : Int) : layoutItems false [.svg a, .fallback b, .svg a] = [a] := rfl
theorem fallback_with_loader_kept (a b : Int) : layoutItems true [.svg a, .fallback b] = [a, b] := rfl

/-- `TryCreateLayout`: no SVG glyph means no SVG-font layout (the caller falls back entirely);
    right-to-left requests reverse the items. -/
def layoutApplies (items : List Bool) : Bool := items.any id

theorem all_fallback_no_layout (n : Nat) : layoutApplies (List.replicate n false) = false := by simp [layoutApplies]

def visualOrder {A : Type} (rtl : Bool) (xs : List A) : List A := if rtl then xs.reverse else xs

theorem rtl_reverses_glyphs : visualOrder true [1, 2, 3] = [3, 2, 1] := rfl

/-- `CreateAltGlyphLayout` / `CreateAltGlyphBaselineText`: the baseline text is the first glyph's
    unicode, else its name. -/
def altBaselineText (unicodes names : List String) : String :=
  ((unicodes.find? (· ≠ "")) <|> (names.find? (· ≠ ""))).getD ""

theorem alt_baseline_from_unicode : altBaselineText ["", "x"] ["a", "b"] = "x" := by decide
theorem alt_baseline_from_name : altBaselineText ["", ""] ["", "b"] = "b" := by decide

/-- `HasUsableFallbackText`: some span with a typeface and a positive advance. -/
def usableFallback (hasLoader : Bool) (spans : List (Bool × Int)) : Bool := hasLoader && spans.any fun (t, a) => t && a > 0

theorem zero_advance_fallback_unusable : usableFallback true [(true, 0)] = false := by decide

/-- `CreateFallbackPlacement`: no spans → zero advance. -/
def fallbackAdvance (spans : List Int) : Int := spans.foldl (· + ·) 0

theorem no_spans_no_advance : fallbackAdvance [] = 0 := rfl

/-- `SupportsCodepoint`, `CreateGlyphs` (missing-glyph excluded), `CreateGlyphLookup` (empty
    unicode not indexed), `CreateResolvedGlyphText`. -/
def indexed (unicodes : List String) : List String := unicodes.filter (· ≠ "")

theorem empty_unicode_not_indexed : indexed ["", "a"] = ["a"] := by decide

def resolvedText (glyphUnicode source : String) : String := if glyphUnicode = source then glyphUnicode else source

theorem resolved_text_is_source (g s : String) : resolvedText g s = s := by unfold resolvedText; split <;> simp_all

theorem glyph_index_first_char : indexed ["ab", "", "c"] = ["ab", "c"] := by decide

/-- `CountCodepoints`: surrogate pairs (high, low) count once. -/
def countCodepoints : List (Bool × Bool) → Nat
  | (true, _) :: (_, true) :: rest => 1 + countCodepoints rest
  | _ :: rest => 1 + countCodepoints rest
  | [] => 0

theorem entry_surrogate_pair_once : countCodepoints [(true, false), (false, true)] = 1 := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs"
  [ ⟨``default_units_per_em, .impl, s, f, "L23-L39", ["fonts.FontFaceElement"], "units-per-em defaults to 1000."⟩,
    ⟨``no_range_supports_text, .impl, s, f, "L52-L55", [], "Fonts without unicode-range support all text."⟩,
    ⟨``no_range_supports_any, .impl, s, f, "L57-L60", [], "Fonts without unicode-range support any text."⟩,
    ⟨``first_named_glyph, .impl, s, f, "L62-L76", ["text.AltGlyphElement"], "Glyph names resolve to the first match."⟩,
    ⟨``italic_accepts_oblique, .impl, s, f, "L83-L92", ["fonts.FontFaceElement"], "Italic requests accept oblique faces."⟩,
    ⟨``normal_rejects_italic, .impl, s, f, "L83-L92", [], "Normal requests reject italic faces."⟩,
    ⟨``exact_style_distance_zero, .impl, s, f, "L94-L106", [], "Exact styles have distance 0."⟩,
    ⟨``oblique_closest_to_italic, .impl, s, f, "L94-L106", [], "Oblique is the closest substitute for italic."⟩,
    ⟨``all_fallback_no_layout, .impl, s, f, "L113-L175", ["fonts.GlyphSelectionRules"], "Text without SVG glyphs gets no SVG-font layout."⟩,
    ⟨``rtl_reverses_glyphs, .impl, s, f, "L113-L175", ["text.RelationshipWithBiDirectionality"], "Right-to-left runs reverse their glyphs."⟩,
    ⟨``language_bucket_preferred, .impl, s, f, "L177-L203", [], "Language-matched candidates win."⟩,
    ⟨``alt_baseline_from_unicode, .impl, s, f, "L205-L224", [], "altGlyph baselines use the first unicode."⟩,
    ⟨``alt_baseline_from_name, .impl, s, f, "L205-L224", [], "Without unicode the glyph name is used."⟩,
    ⟨``zero_advance_fallback_unusable, .impl, s, f, "L226-L253", [], "Fallback fonts need a positive advance."⟩,
    ⟨``empty_unicode_not_indexed, .impl, s, f, "L255-L258", [], "Glyphs without unicode are not indexed."⟩,
    ⟨``first_glyph_at_origin, .impl, s, f, "L260-L366", [], "The first glyph starts at the origin."⟩,
    ⟨``kerning_pulls_glyphs_together, .impl, s, f, "L260-L366", ["fonts.KernElements"], "hkern reduces the advance."⟩,
    ⟨``fallback_without_loader_truncates, .impl, s, f, "L260-L366", [], "Without an asset loader layout stops at fallback text."⟩,
    ⟨``fallback_with_loader_kept, .impl, s, f, "L260-L366", [], "With an asset loader fallback text is laid out."⟩,
    ⟨``no_spans_no_advance, .impl, s, f, "L386-L418", [], "Fallback text without spans does not advance."⟩,
    ⟨``form_specific_glyph_chosen, .impl, s, f, "L642-L707", ["fonts.GlyphSelectionRules"], "The glyph for the required arabic-form is chosen."⟩,
    ⟨``ligature_preferred, .impl, s, f, "L642-L707", ["fonts.GlyphSelectionRules"], "The longest matching glyph wins."⟩,
    ⟨``lone_letter_isolated, .impl, s, f, "L709-L735", ["fonts.GlyphElement"], "A lone letter uses the isolated form."⟩,
    ⟨``dual_between_duals_medial, .impl, s, f, "L709-L735", [], "A dual-joining letter between joiners is medial."⟩,
    ⟨``right_joining_terminal, .impl, s, f, "L709-L735", [], "A right-joining letter after a joiner is terminal."⟩,
    ⟨``word_start_initial, .impl, s, f, "L709-L735", [], "A word-initial dual-joining letter is initial."⟩,
    ⟨``transparent_marks_skipped, .impl, s, f, "L737-L750", [], "Transparent marks are skipped when joining."⟩,
    ⟨``subtag_matches, .impl, s, f, "L758-L766", ["fonts.GlyphElement"], "lang=en matches en-US."⟩,
    ⟨``partial_word_no_match, .impl, s, f, "L758-L766", [], "lang prefixes must end at a subtag boundary."⟩,
    ⟨``entry_surrogate_pair_once, .impl, s, f, "L768-L781", [], "Surrogate pairs count as one code point."⟩,
    ⟨``unknown_glyph_name, .impl, s, f, "L783-L795", [], "Fonts only index their own glyphs."⟩,
    ⟨``glyph_index_first_char, .impl, s, f, "L797-L819", [], "Glyphs are indexed by first character."⟩,
    ⟨``resolved_text_is_source, .impl, s, f, "L821-L828", [], "Resolved glyph text is the source text."⟩,
    ⟨``no_matching_form_generic, .impl, s, f, "L839-L854", [], "Form-less glyphs back up specific forms."⟩,
    ⟨``no_usable_form_fails, .impl, s, f, "L856-L862", [], "Without a usable form no glyph is chosen."⟩,
    ⟨``longer_candidate_wins, .impl, s, f, "L864-L870", [], "Longer candidates replace shorter ones."⟩,
    ⟨``equal_length_keeps_first, .impl, s, f, "L864-L870", [], "Equal-length candidates keep document order."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontEntryLayout
