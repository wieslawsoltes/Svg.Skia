import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs — SVG font definitions

  SVG 1.1 §20: glyph definitions (`unicode`, `glyph-name` falling back to the id, `arabic-form`,
  `horiz-origin-x` defaulting to the font's), font-face descriptors (`font-style`, `font-variant`,
  `font-weight` with `bold` = 700 and default 400, quoted family names unquoted), `unicode-range`
  (CSS 2 §15.3: `U+XXXX`, `U+XXXX-YYYY`, `U+XX??` wildcards, or a literal character; an absent or
  unparsable range supports everything), and kerning pairs (§20.7: `hkern` needs a match on both
  sides, each side by glyph name or unicode).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontDefinitions

/-! ## Path commands and glyph definitions -/

/-- `AppendPathCommands`: source commands are appended (cloned) in order; empty sources add nothing. -/
def appendCommands {C : Type} (target source : List C) : List C := target ++ source

theorem empty_source_noop {C : Type} (t : List C) : appendCommands t [] = t := by simp [appendCommands]
theorem append_preserves_order {C : Type} (t s : List C) : (appendCommands t s).drop t.length = s := by simp [appendCommands]

/-- `SvgGlyphDefinition.MatchesGlyphName`: by glyph name or source id; blank names never match. -/
def matchesName (blank : Bool) (byName byId : Bool) : Bool := !blank && (byName || byId)

theorem blank_glyph_name_no_match (a b : Bool) : matchesName true a b = false := rfl
theorem glyph_id_matches : matchesName false false true = true := rfl

/-- `Create`: the glyph name falls back to the id, then to the unicode text. -/
def glyphName (name id unicode : Option String) : String := (name <|> id <|> unicode).getD ""

theorem glyph_name_from_id (i : String) (u : Option String) : glyphName none (some i) u = i := rfl

def originX (parsed : Option Int) (fontDefault : Int) : Int := parsed.getD fontDefault

theorem glyph_origin_defaults_to_font (d : Int) : originX none d = d := rfl

/-- `ParseArabicForm`. -/
inductive Form | none | isolated | initial | medial | terminal
  deriving DecidableEq, Repr

def arabicForm (v : String) : Form :=
  if v = "isolated" then .isolated else if v = "initial" then .initial
  else if v = "medial" then .medial else if v = "terminal" then .terminal else .none

theorem unknown_arabic_form : arabicForm "final" = .none := by decide
theorem medial_form : arabicForm "medial" = .medial := by decide

/-- `CountCodepoints`: surrogate pairs count once (code units as `(isHigh, isLow)`). -/
def countCodepoints : List (Bool × Bool) → Nat
  | (true, _) :: (_, true) :: rest => 1 + countCodepoints rest
  | _ :: rest => 1 + countCodepoints rest
  | [] => 0

theorem surrogate_pair_one : countCodepoints [(true, false), (false, true)] = 1 := rfl
theorem lone_surrogate_counts : countCodepoints [(true, false)] = 1 := rfl
theorem bmp_chars_count : countCodepoints [(false, false), (false, false)] = 2 := rfl
theorem mixed_text_codepoints : countCodepoints [(true, false), (false, true), (false, false)] = 2 := rfl

/-! ## Font descriptors -/

inductive Style | normal | italic | oblique
  deriving DecidableEq, Repr

def parseStyle (v : Option String) : Style :=
  match v with | some "italic" => .italic | some "oblique" => .oblique | _ => .normal

theorem missing_style_normal : parseStyle none = .normal := rfl

def parseVariant (v : Option String) : Bool := v == some "small-caps"

theorem small_caps_variant : parseVariant (some "small-caps") = true := rfl

def parseWeight (v : Option String) (numeric : Option Int) : Int :=
  match v, numeric with
  | none, _ => 400
  | some _, some n => n
  | some w, none => if w = "bold" then 700 else 400

theorem bold_weight : parseWeight (some "bold") none = 700 := by decide
theorem missing_weight_normal : parseWeight none none = 400 := rfl
theorem numeric_weight (w : String) (n : Int) : parseWeight (some w) (some n) = n := rfl

/-- `FromSvgFontFace` / `FromCssFontFace`: the family name is trimmed and unquoted. -/
def unquote (s : List Char) : List Char :=
  let t := (s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace |>.reverse
  (t.dropWhile (fun c => c = '"' ∨ c = '\'')).reverse.dropWhile (fun c => c = '"' ∨ c = '\'') |>.reverse

theorem family_unquoted : unquote " 'Fancy' ".toList = "Fancy".toList := by decide
theorem family_double_quoted : unquote "\"Sans\"".toList = "Sans".toList := by decide

/-! ## unicode-range -/

/-- `SvgUnicodeRangeToken.TryCreate` (hex digits as values; `?` wildcards fill with 0/F). -/
def wildcardRange (prefix_ : Nat) (wildcards : Nat) : Nat × Nat :=
  (prefix_ * 16 ^ wildcards, prefix_ * 16 ^ wildcards + (16 ^ wildcards - 1))

theorem wildcard_example : wildcardRange 0x4 2 = (0x400, 0x4FF) := by decide

def tokenMatches (r : Nat × Nat) (cp : Nat) : Bool := r.1 ≤ cp && cp ≤ r.2

theorem single_codepoint_token (c : Nat) : tokenMatches (c, c) c = true := by simp [tokenMatches]
theorem range_excludes_above (a b c : Nat) (h : b < c) : tokenMatches (a, b) c = false := by simp [tokenMatches]; omega

/-- `SvgUnicodeRangeMatcher`: no tokens supports everything; `Supports(text)` needs every code
    point, `SupportsAny` one. -/
def supportsCp (tokens : List (Nat × Nat)) (cp : Nat) : Bool := tokens.isEmpty || tokens.any (tokenMatches · cp)

def supportsAll (tokens : List (Nat × Nat)) (text : List Nat) : Bool := tokens.isEmpty || text.all (supportsCp tokens)
def supportsAny (tokens : List (Nat × Nat)) (text : List Nat) : Bool := tokens.isEmpty || text.any (supportsCp tokens)

theorem empty_range_supports_all (t : List Nat) : supportsAll [] t = true := rfl
theorem all_implies_any (ts : List (Nat × Nat)) (c : Nat) (rest : List Nat) (h : supportsAll ts (c :: rest) = true) :
    supportsAny ts (c :: rest) = true := by
  simp only [supportsAll, supportsAny, Bool.or_eq_true, List.all_eq_true, List.any_eq_true] at h ⊢
  rcases h with h | h
  · exact Or.inl h
  · exact Or.inr ⟨c, by simp, h c (by simp)⟩
theorem codepoint_outside_range : supportsCp [(0x41, 0x5A)] 0x61 = false := by decide

/-- `SvgUnicodeRangeMatcher.TryCreate`: unparsable tokens are dropped; none left → no matcher. -/
def matcher (parsed : List (Option (Nat × Nat))) : Option (List (Nat × Nat)) :=
  let ts := parsed.filterMap id
  if ts.isEmpty then none else some ts

theorem all_bad_tokens_no_matcher : matcher [none, none] = none := rfl

/-! ## Kerning -/

/-- `SvgKernRule.MatchesSide`: a side matches by glyph name or unicode; an unspecified side never matches. -/
def side (glyphMatcher unicodeMatcher : Option Bool) : Bool :=
  match glyphMatcher, unicodeMatcher with
  | none, none => false
  | g, u => g.getD false || u.getD false

def kernMatches (l1 l2 r1 r2 : Option Bool) : Bool := side l1 l2 && side r1 r2

theorem unspecified_side_never_kerns (r1 r2 : Option Bool) : kernMatches none none r1 r2 = false := rfl
theorem glyph_or_unicode_side : side (some false) (some true) = true := rfl

/-- `SvgKernRule.Create`: a rule needs at least one matcher. -/
def ruleCreated (l1 l2 r1 r2 : Bool) : Bool := l1 || l2 || r1 || r2

theorem empty_kern_rule_dropped : ruleCreated false false false false = false := rfl

/-- `SvgGlyphTokenMatcher.TryCreate`: blank lists create no matcher; names are trimmed. -/
def glyphMatcher (names : List String) : Option (List String) := if names.isEmpty then none else some names

theorem blank_glyph_list : glyphMatcher [] = none := rfl

/-- `SvgUnicodeTokenMatcher.Matches`: literal text, or a single code point inside a range. -/
def unicodeMatches (literal : Bool) (codepoints : Nat) (inRange : Bool) : Bool := literal || (codepoints == 1 && inRange)

theorem multi_codepoint_needs_literal (r : Bool) : unicodeMatches false 2 r = false := by cases r <;> rfl

def unicodeMatcher (ranges literals : Nat) : Bool := ranges + literals > 0

theorem empty_unicode_matcher : unicodeMatcher 0 0 = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs"
  [ ⟨``empty_source_noop, .impl, s, f, "L23-L44", [], "Empty glyph paths add nothing."⟩,
    ⟨``append_preserves_order, .impl, s, f, "L23-L44", [], "Glyph path commands are appended in order."⟩,
    ⟨``bmp_chars_count, .impl, s, f, "L48-L67", ["fonts.GlyphElement"], "Glyph definitions record their code point count."⟩,
    ⟨``blank_glyph_name_no_match, .impl, s, f, "L79-L84", [], "Blank glyph names never match."⟩,
    ⟨``glyph_id_matches, .impl, s, f, "L79-L84", ["text.AltGlyphElement"], "Glyphs also match by id."⟩,
    ⟨``glyph_name_from_id, .impl, s, f, "L86-L103", ["fonts.GlyphElement"], "glyph-name falls back to the id."⟩,
    ⟨``glyph_origin_defaults_to_font, .impl, s, f, "L86-L103", [], "horiz-origin-x defaults to the font's."⟩,
    ⟨``unknown_arabic_form, .impl, s, f, "L105-L115", ["fonts.GlyphElement"], "Unknown arabic-form values mean no form."⟩,
    ⟨``medial_form, .impl, s, f, "L105-L115", [], "arabic-form=medial is recognised."⟩,
    ⟨``surrogate_pair_one, .impl, s, f, "L117-L130", [], "Surrogate pairs count as one code point."⟩,
    ⟨``lone_surrogate_counts, .impl, s, f, "L117-L130", [], "Lone surrogates count as one code point."⟩,
    ⟨``family_unquoted, .impl, s, f, "L152-L165", ["fonts.FontFaceElement"], "Quoted font-family names are unquoted."⟩,
    ⟨``family_double_quoted, .impl, s, f, "L167-L176", [], "Double-quoted @font-face families are unquoted."⟩,
    ⟨``missing_style_normal, .impl, s, f, "L178-L186", [], "Missing font-style is normal."⟩,
    ⟨``small_caps_variant, .impl, s, f, "L188-L193", [], "small-caps is recognised."⟩,
    ⟨``bold_weight, .impl, s, f, "L195-L209", ["fonts.FontFaceElement"], "bold is weight 700."⟩,
    ⟨``missing_weight_normal, .impl, s, f, "L195-L209", [], "Missing font-weight is 400."⟩,
    ⟨``numeric_weight, .impl, s, f, "L195-L209", [], "Numeric weights are used as is."⟩,
    ⟨``empty_range_supports_all, .impl, s, f, "L221-L243", ["fonts.FontFaceElement"], "Without unicode-range every character is supported."⟩,
    ⟨``all_implies_any, .impl, s, f, "L245-L266", [], "Supporting all characters implies supporting one."⟩,
    ⟨``codepoint_outside_range, .impl, s, f, "L268-L271", [], "Code points outside the ranges are unsupported."⟩,
    ⟨``range_excludes_above, .impl, s, f, "L273-L284", [], "Ranges are inclusive at both ends only."⟩,
    ⟨``all_bad_tokens_no_matcher, .impl, s, f, "L286-L306", [], "An unparsable unicode-range creates no matcher."⟩,
    ⟨``single_codepoint_token, .impl, s, f, "L320-L323", [], "A single code point token matches itself."⟩,
    ⟨``wildcard_example, .impl, s, f, "L325-L371", ["fonts.FontFaceElement"], "U+4?? covers U+400 to U+4FF."⟩,
    ⟨``unspecified_side_never_kerns, .impl, s, f, "L391-L394", ["fonts.KernElements"], "A kerning pair needs both sides."⟩,
    ⟨``glyph_or_unicode_side, .impl, s, f, "L391-L394", ["fonts.KernElements"], "A side matches by glyph or unicode."⟩,
    ⟨``empty_kern_rule_dropped, .impl, s, f, "L413-L433", [], "Kerning elements without matchers are dropped."⟩,
    ⟨``blank_glyph_list, .impl, s, f, "L450-L470", [], "Blank glyph lists create no matcher."⟩,
    ⟨``multi_codepoint_needs_literal, .impl, s, f, "L484-L506", [], "Multi-character texts match only literally."⟩,
    ⟨``empty_unicode_matcher, .impl, s, f, "L508-L541", [], "Empty unicode lists create no matcher."⟩,
    ⟨``mixed_text_codepoints, .impl, s, f, "L543-L556", [], "Unicode matchers count surrogate pairs once."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontDefinitions
