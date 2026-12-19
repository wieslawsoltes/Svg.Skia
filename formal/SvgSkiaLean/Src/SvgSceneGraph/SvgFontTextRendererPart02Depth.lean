import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs — quantified laws

  `SvgFontEntry`: metrics defaults, glyph lookup, fallback text and baseline decisions.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart02Depth

/-- Constructor metrics: non-positive `units-per-em` falls back to 1000; descent is made positive. -/
def entryMetrics (unitsPerEm descent : Int) : Int × Int :=
  (if unitsPerEm > 0 then unitsPerEm else 1000, if descent < 0 then -descent else descent)

theorem entry_metrics_positive (u d : Int) :
    0 < (entryMetrics u d).1 ∧ 0 ≤ (entryMetrics u d).2 ∧ (0 < u → (entryMetrics u d).1 = u) ∧
    ((entryMetrics u d).2 = d ∨ (entryMetrics u d).2 = -d) := by
  unfold entryMetrics
  refine ⟨?_, ?_, ?_, ?_⟩ <;> (try split) <;> (try split) <;> omega

structure Glyph where
  unicode : List Char
  name : List Char

/-- `TryResolveGlyphName`: first glyph whose name matches. -/
def resolveGlyphName (isMatch : Glyph → Bool) : List Glyph → Option Glyph
  | [] => none
  | g :: gs => if isMatch g then some g else resolveGlyphName isMatch gs

theorem resolve_glyph_name_first_match (m : Glyph → Bool) (gs : List Glyph) :
    (∀ g, resolveGlyphName m gs = some g → g ∈ gs ∧ m g = true) ∧
    (resolveGlyphName m gs = none ↔ ∀ g ∈ gs, m g = false) := by
  induction gs with
  | nil => simp [resolveGlyphName]
  | cons g gs ih =>
    by_cases h : m g = true
    · simp [resolveGlyphName, h]
    · have h' : m g = false := by simpa using h
      simp only [resolveGlyphName, h', Bool.false_eq_true, ↓reduceIte, List.mem_cons,
        forall_eq_or_imp, true_and]
      exact ⟨fun x hx => ⟨Or.inr (ih.1 x hx).1, (ih.1 x hx).2⟩, ih.2⟩

/-- First non-empty text of a list (empty when all are empty). -/
def firstNonEmpty : List (List Char) → List Char
  | [] => []
  | x :: xs => if x = [] then firstNonEmpty xs else x

theorem first_non_empty_spec (l : List (List Char)) :
    (firstNonEmpty l = [] ↔ ∀ x ∈ l, x = []) ∧ (firstNonEmpty l ≠ [] → firstNonEmpty l ∈ l) := by
  induction l with
  | nil => simp [firstNonEmpty]
  | cons x xs ih =>
    by_cases h : x = []
    · subst h; simp only [firstNonEmpty, ↓reduceIte, List.mem_cons, forall_eq_or_imp, true_and]
      exact ⟨ih.1, fun hn => Or.inr (ih.2 hn)⟩
    · simp [firstNonEmpty, h]

/-- `CreateAltGlyphBaselineText`: first non-empty `unicode`, else first non-empty glyph name. -/
def altGlyphBaselineText (gs : List Glyph) : List Char :=
  if firstNonEmpty (gs.map (·.unicode)) = [] then firstNonEmpty (gs.map (·.name))
  else firstNonEmpty (gs.map (·.unicode))

/-- The baseline text is empty only when no glyph has a unicode or a name, and any glyph with a
    unicode value wins over every glyph name. -/
theorem alt_glyph_baseline_text_prefers_unicode (gs : List Glyph) :
    (altGlyphBaselineText gs = [] ↔ ∀ g ∈ gs, g.unicode = [] ∧ g.name = []) ∧
    ((∃ g ∈ gs, g.unicode ≠ []) → ∃ g ∈ gs, altGlyphBaselineText gs = g.unicode) := by
  have hu := first_non_empty_spec (gs.map (·.unicode))
  have hn := first_non_empty_spec (gs.map (·.name))
  simp only [List.mem_map, forall_exists_index, and_imp, forall_apply_eq_imp_iff₂] at hu hn
  unfold altGlyphBaselineText
  constructor
  · split
    · rename_i h
      rw [hn.1]
      exact ⟨fun hx g hg => ⟨hu.1.mp h g hg, hx g hg⟩, fun hx g hg => (hx g hg).2⟩
    · rename_i h
      exact ⟨fun e => absurd e h, fun hx => absurd (hu.1.mpr fun g hg => (hx g hg).1) h⟩
  · rintro ⟨g, hg, hne⟩
    split
    · rename_i h
      exact absurd (hu.1.mp h g hg) hne
    · rename_i h
      obtain ⟨g', hg', e⟩ := hu.2 h
      exact ⟨g', hg', e.symm⟩

/-- A typeface span returned by the asset loader. -/
structure Span where
  text : List Char
  hasTypeface : Bool
  advance : Int

/-- `HasUsableFallbackText`. -/
def hasUsableFallbackText (loader : Bool) (text : List Char) (spans : List Span) : Bool :=
  if !loader || text.isEmpty then false
  else if spans.isEmpty then false
  else spans.any (fun s => !s.text.isEmpty && s.hasTypeface && decide (0 < s.advance))

theorem has_usable_fallback_text_iff (loader : Bool) (text : List Char) (spans : List Span) :
    hasUsableFallbackText loader text spans = true ↔
      loader = true ∧ text ≠ [] ∧ ∃ s ∈ spans, s.text ≠ [] ∧ s.hasTypeface = true ∧ 0 < s.advance := by
  unfold hasUsableFallbackText
  cases loader <;> cases text <;> cases spans <;> simp [and_assoc]

/-- `SupportsCodepoint`: no unicode-range means every code point. -/
def supportsCodepoint (range : Option (Nat → Bool)) (c : Nat) : Bool :=
  match range with
  | none => true
  | some m => m c

theorem supports_codepoint_iff (range : Option (Nat → Bool)) (c : Nat) :
    supportsCodepoint range c = true ↔ ∀ m, range = some m → m c = true := by
  cases range <;> simp [supportsCodepoint]

/-- `IsWhitespaceGlyphText`. -/
def isWhitespaceGlyphText : Option (List Char) → Bool
  | none => false
  | some s => !s.isEmpty && s.all Char.isWhitespace

theorem is_whitespace_glyph_text_iff (t : Option (List Char)) :
    isWhitespaceGlyphText t = true ↔ ∃ s, t = some s ∧ s ≠ [] ∧ ∀ c ∈ s, c.isWhitespace = true := by
  cases t with
  | none => simp [isWhitespaceGlyphText]
  | some s => cases s <;> simp [isWhitespaceGlyphText]

/-- The span loop of `CreateFallbackPlacement`: `(localX, totalAdvance)`. -/
def spanLoop : List Int → Int × Int → Int × Int
  | [], acc => acc
  | a :: as, (x, t) => spanLoop as (x + a, t + a)

theorem span_loop_eq (as : List Int) (x t : Int) : spanLoop as (x, t) = (x + as.sum, t + as.sum) := by
  induction as generalizing x t with
  | nil => simp [spanLoop]
  | cons a as ih => simp only [spanLoop, ih, List.sum_cons, Prod.mk.injEq]; constructor <;> omega

/-- `CreateFallbackPlacement`: `(advance, left, right)` of the fallback bounds when the path is empty. -/
def fallbackPlacement (cur : Int) (spans : List Int) (measured : Int) : Int × Int × Int :=
  if spans.isEmpty then (measured, cur, cur + measured)
  else let r := spanLoop spans (cur, 0); (r.2, cur, cur + r.2)

/-- The advance is the measured width without spans and the sum of span advances otherwise; the
    empty-path fallback box always spans exactly the advance from the current x. -/
theorem fallback_placement_advance (cur : Int) (spans : List Int) (measured : Int) :
    (fallbackPlacement cur spans measured).1 = (if spans = [] then measured else spans.sum) ∧
    (fallbackPlacement cur spans measured).2.2 - (fallbackPlacement cur spans measured).2.1 =
      (fallbackPlacement cur spans measured).1 := by
  unfold fallbackPlacement
  cases spans <;> simp [span_loop_eq] <;> omega

/-- `CreatesOwnBaselineTable` (the specified value is already trimmed and lower-cased). -/
def createsOwnBaselineTable (specified : Option String) (parentIsText : Bool) : Bool :=
  match specified with
  | none => !parentIsText
  | some v => v != "inherit" && v != "no-change"

theorem creates_own_baseline_table_cases (specified : Option String) (parentIsText : Bool) :
    (specified = some "inherit" ∨ specified = some "no-change" →
      createsOwnBaselineTable specified parentIsText = false) ∧
    (∀ v, specified = some v → v ≠ "inherit" → v ≠ "no-change" →
      createsOwnBaselineTable specified parentIsText = true) ∧
    (specified = none → (createsOwnBaselineTable specified parentIsText = true ↔ parentIsText = false)) := by
  refine ⟨?_, ?_, ?_⟩
  · rintro (rfl | rfl) <;> cases parentIsText <;> decide
  · rintro v rfl h1 h2; simp [createsOwnBaselineTable, h1, h2]
  · rintro rfl; simp [createsOwnBaselineTable]

/-- `ResolveTextSize`: direct user/px value, else device value, else paint size, else fallback. -/
def resolveTextSize (directOk : Bool) (value device paint fallback : Int) : Int :=
  if directOk ∧ value > 0 then value
  else if device > 0 then device
  else if paint > 0 then paint else fallback

theorem resolve_text_size_positive_or_fallback (d : Bool) (v dev p fb : Int) :
    (0 < resolveTextSize d v dev p fb ∨ resolveTextSize d v dev p fb = fb) ∧
    (d = true → 0 < v → resolveTextSize d v dev p fb = v) := by
  unfold resolveTextSize
  constructor
  · repeat' split
    all_goals omega
  · intro hd hv; simp [hd, hv]

/-- `IsVerticalWritingMode`: the computed value wins unless absent or blank, then the attribute. -/
def isVerticalWritingMode (blank vertical : String → Bool) (computed attr : Option String) : Bool :=
  let v := match computed with
    | some c => if blank c then attr else some c
    | none => attr
  match v with
  | some a => !blank a && vertical a
  | none => false

theorem is_vertical_writing_mode_precedence (blank vertical : String → Bool)
    (computed attr : Option String) :
    (∀ c, computed = some c → blank c = false →
      isVerticalWritingMode blank vertical computed attr = vertical c) ∧
    ((computed = none ∨ ∃ c, computed = some c ∧ blank c = true) →
      (isVerticalWritingMode blank vertical computed attr = true ↔
        ∃ a, attr = some a ∧ blank a = false ∧ vertical a = true)) := by
  constructor
  · rintro c rfl hb; simp [isVerticalWritingMode, hb]
  · rintro (rfl | ⟨c, rfl, hb⟩) <;> cases attr <;> simp [isVerticalWritingMode, *]

inductive Baseline | central | alphabetic
  deriving DecidableEq

/-- `GetDefaultDominantBaseline`. -/
def defaultDominantBaseline (blank vertical : String → Bool) (computed attr : Option String) : Baseline :=
  if isVerticalWritingMode blank vertical computed attr then .central else .alphabetic

theorem default_dominant_baseline_central_iff (blank vertical : String → Bool)
    (computed attr : Option String) :
    (defaultDominantBaseline blank vertical computed attr = .central ↔
      isVerticalWritingMode blank vertical computed attr = true) ∧
    (computed = none → attr = none → defaultDominantBaseline blank vertical computed attr = .alphabetic) := by
  constructor
  · unfold defaultDominantBaseline; split <;> simp_all
  · rintro rfl rfl; rfl

inductive FontChild (α : Type) | glyph (g : α) | missingGlyph | other

/-- `CreateGlyphs`: the font's `<glyph>` children (not `<missing-glyph>`), in document order. -/
def createGlyphs {α : Type} : List (FontChild α) → List α → List α
  | [], acc => acc
  | .glyph g :: cs, acc => createGlyphs cs (acc ++ [g])
  | _ :: cs, acc => createGlyphs cs acc

theorem create_glyphs_filter {α : Type} (cs : List (FontChild α)) (acc : List α) :
    createGlyphs cs acc = acc ++ cs.filterMap (fun | .glyph g => some g | _ => none) := by
  induction cs generalizing acc with
  | nil => simp [createGlyphs]
  | cons c cs ih => cases c <;> simp [createGlyphs, ih]

/-- `CreateGlyphLookup`: append each glyph with a unicode value to the list of its first char. -/
def glyphLookup : List Glyph → (Char → List Glyph) → (Char → List Glyph)
  | [], acc => acc
  | g :: gs, acc =>
    match g.unicode with
    | [] => glyphLookup gs acc
    | c :: _ => glyphLookup gs (fun d => if d = c then acc d ++ [g] else acc d)

theorem glyph_lookup_by_first_char (gs : List Glyph) (acc : Char → List Glyph) (c : Char) :
    glyphLookup gs acc c = acc c ++ gs.filter (fun g => g.unicode.head? == some c) := by
  induction gs generalizing acc with
  | nil => simp [glyphLookup]
  | cons g gs ih =>
    obtain ⟨u, n⟩ := g
    cases u with
    | nil => simp [glyphLookup, ih]
    | cons d ds =>
      simp only [glyphLookup, ih]
      by_cases h : c = d
      · subst h; simp
      · simp [h, Ne.symm h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer.Part02"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs"
  [ ⟨``entry_metrics_positive, .impl, s, f, "L23-L39", [], "Font entries always have positive units-per-em (default 1000) and non-negative descent."⟩,
    ⟨``resolve_glyph_name_first_match, .impl, s, f, "L62-L76", [], "Glyph-name resolution returns a matching glyph, failing only when none matches."⟩,
    ⟨``alt_glyph_baseline_text_prefers_unicode, .impl, s, f, "L205-L224", [], "The altGlyph baseline text prefers unicode values over glyph names and is empty only when both are."⟩,
    ⟨``has_usable_fallback_text_iff, .impl, s, f, "L226-L253", [], "Fallback text is usable exactly when some non-empty span has a typeface and positive advance."⟩,
    ⟨``supports_codepoint_iff, .impl, s, f, "L255-L258", [], "Without unicode-range every code point is supported; otherwise the matcher decides."⟩,
    ⟨``is_whitespace_glyph_text_iff, .impl, s, f, "L368-L384", [], "Whitespace glyph text is non-empty and entirely whitespace."⟩,
    ⟨``fallback_placement_advance, .impl, s, f, "L386-L418", [], "Fallback placement advances by the span sum (or measured width) and its box spans that advance."⟩,
    ⟨``creates_own_baseline_table_cases, .impl, s, f, "L464-L474", [], "inherit/no-change never create a baseline table; unspecified values do only at the text root."⟩,
    ⟨``resolve_text_size_positive_or_fallback, .impl, s, f, "L476-L495", [], "The resolved text size is positive unless it is the caller's fallback."⟩,
    ⟨``default_dominant_baseline_central_iff, .impl, s, f, "L587-L588", [], "The default dominant baseline is central exactly in vertical writing modes."⟩,
    ⟨``is_vertical_writing_mode_precedence, .impl, s, f, "L590-L602", [], "A non-blank computed writing-mode wins; otherwise the attribute decides."⟩,
    ⟨``create_glyphs_filter, .impl, s, f, "L783-L795", [], "Glyph definitions are the font's glyph children in order, excluding missing-glyph."⟩,
    ⟨``glyph_lookup_by_first_char, .impl, s, f, "L797-L819", [], "The glyph lookup lists, per first character, exactly the glyphs starting with it in order."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart02Depth
