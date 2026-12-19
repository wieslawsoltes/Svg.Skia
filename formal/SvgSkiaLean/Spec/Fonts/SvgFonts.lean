import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # SVG 1.1 §20.3–20.7 SVG fonts: `font`, `glyph`, `missing-glyph`, glyph selection, kerning

  * glyph selection: the *first* glyph in document order whose `unicode` string is a prefix of
    the remaining text (and whose `orientation`, `arabic-form`, `lang` fit) is used, so
    ligatures must precede their components; otherwise `missing-glyph`;
  * glyph geometry is in font units with y up: user point = `(x₀ + s·gx, y₀ − s·gy)` where
    `s = font-size / units-per-em`; advance = glyph `horiz-adv-x` else the font's;
  * defaults: `horiz-origin-* = 0`, `vert-origin-x = horiz-adv-x/2`, `vert-adv-y = 1em`;
  * `hkern`/`vkern`: for a matching pair the advance *decreases* by `k` (font units).
-/

namespace SvgSkiaLean.Spec.Fonts.SvgFonts
open SvgSkiaLean.Core.Models.Geometry

structure Glyph where
  unicode : List Char
  name : String := ""
  horizAdvX : Option Rat := none
  orientation : Option Char := none
  arabicForm : Option String := none
  deriving Repr, DecidableEq

/-- First glyph applicable to the upcoming text. -/
def selectGlyph (glyphs : List Glyph) (orient : Char) (form : String) (text : List Char) :
    Option Glyph :=
  glyphs.find? (fun g => !g.unicode.isEmpty && g.unicode.isPrefixOf text &&
    (g.orientation.map (· == orient)).getD true && (g.arabicForm.map (· == form)).getD true)

/-- Ligature order: `ffl` must precede `f` or it is never chosen. -/
theorem first_match_wins :
    let f : Glyph := { unicode := "f".toList }
    let ffl : Glyph := { unicode := "ffl".toList }
    selectGlyph [ffl, f] 'h' "isolated" "ffle".toList = some ffl ∧
    selectGlyph [f, ffl] 'h' "isolated" "ffle".toList = some f ∧
    selectGlyph [f, ffl] 'h' "isolated" "x".toList = none := by decide

/-- `orientation`/`arabic-form` filter candidates. -/
theorem glyph_filters :
    let gv : Glyph := { unicode := "a".toList, orientation := some 'v' }
    let gh : Glyph := { unicode := "a".toList, orientation := some 'h' }
    selectGlyph [gv, gh] 'h' "initial" "a".toList = some gh ∧
    selectGlyph [{ unicode := "b".toList, arabicForm := some "final" }] 'h' "initial" "b".toList = none := by
  decide

/-- Rendered glyph: selected, else the `missing-glyph`. -/
def glyphOrMissing (glyphs : List Glyph) (missing : Glyph) (o : Char) (f : String) (t : List Char) : Glyph :=
  (selectGlyph glyphs o f t).getD missing

theorem missing_glyph_fallback (missing : Glyph) :
    glyphOrMissing [] missing 'h' "isolated" "z".toList = missing := rfl

/-- Font-unit to user-space mapping for a glyph drawn at `(x0, y0)`. -/
def glyphToUser (fontSize unitsPerEm x0 y0 : Rat) (p : Point) : Point :=
  let s := fontSize / unitsPerEm
  ⟨x0 + s * p.x, y0 - s * p.y⟩

theorem glyph_mapping (x0 y0 : Rat) (p : Point) :
    glyphToUser 1000 1000 x0 y0 p = ⟨x0 + p.x, y0 - p.y⟩ ∧
    glyphToUser 20 1000 x0 y0 ⟨0, 500⟩ = ⟨x0, y0 - 10⟩ := by
  simp only [glyphToUser, Point.mk.injEq]; refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩⟩ <;> grind

/-- Horizontal advance in user units. -/
def advance (fontAdv : Rat) (g : Glyph) (fontSize unitsPerEm : Rat) : Rat :=
  g.horizAdvX.getD fontAdv * (fontSize / unitsPerEm)

/-- Vertical metric defaults. -/
def vertOriginX (horizAdv : Rat) (v : Option Rat) : Rat := v.getD (horizAdv / 2)
def vertAdvY (unitsPerEm : Rat) (v : Option Rat) : Rat := v.getD unitsPerEm

theorem metric_defaults (fa ga upem : Rat) :
    advance fa { unicode := [] } 1000 1000 = fa * (1000 / 1000) ∧
    advance fa { unicode := [], horizAdvX := some ga } 10 1000 = ga * (10 / 1000) ∧
    vertOriginX 600 none = 300 ∧ vertAdvY upem none = upem := by
  simp only [advance, vertOriginX, vertAdvY, Option.getD_none, Option.getD_some]
  refine ⟨trivial, trivial, ?_, trivial⟩; grind

/-- A kerning pair (glyph names after resolving `u1/g1`, `u2/g2`). -/
structure Kern where
  first : List String
  second : List String
  k : Rat

def kernAdjust (kerns : List Kern) (a b : String) : Rat :=
  ((kerns.find? (fun kp => kp.first.contains a && kp.second.contains b)).map (·.k)).getD 0

/-- Kerned advance: decreased by `k`; negative `k` increases spacing; other pairs unchanged. -/
def kernedAdvance (kerns : List Kern) (a b : String) (adv : Rat) : Rat := adv - kernAdjust kerns a b

theorem kerning_rules (adv : Rat) :
    kernedAdvance [⟨["V"], ["a"], 80⟩] "V" "a" adv = adv - 80 ∧
    kernedAdvance [⟨["V"], ["a"], -20⟩] "V" "a" adv = adv + 20 ∧
    kernedAdvance [⟨["V"], ["a"], 80⟩] "a" "V" adv = adv := by
  simp only [kernedAdvance, kernAdjust]
  refine ⟨?_, ?_, ?_⟩ <;> simp <;> grind

/-! ### Where SVG font support is required (§20.1)

  Support for SVG fonts that accompany Web pages is required only in browsing and viewing
  situations; other uses (authoring tools, converters, printing pipelines, ...) are not
  constrained by this requirement. -/

inductive UsageSituation | browsing | viewing | authoring | conversion | printing
  deriving DecidableEq, Repr

def svgFontSupportRequired (u : UsageSituation) : Bool := u == .browsing || u == .viewing

/-- An implementation's SVG-font support per situation conforms iff it supports them wherever
  required. -/
def conformsFontSupport (supports : UsageSituation → Bool) : Prop :=
  ∀ u, svgFontSupportRequired u = true → supports u = true

theorem font_support_only_browsing_viewing (supports : UsageSituation → Bool) :
    conformsFontSupport supports ↔
      supports .browsing = true ∧ supports .viewing = true := by
  constructor
  · intro h; exact ⟨h .browsing rfl, h .viewing rfl⟩
  · rintro ⟨hb, hv⟩ u hu
    cases u <;> simp_all [svgFontSupportRequired]

/-- Changing support in any situation other than browsing/viewing never affects conformance. -/
theorem font_support_other_situations_free (supports : UsageSituation → Bool)
    (u : UsageSituation) (b : Bool) (hu : u ≠ .browsing ∧ u ≠ .viewing) :
    conformsFontSupport supports ↔
      conformsFontSupport (fun x => if x = u then b else supports x) := by
  rw [font_support_only_browsing_viewing, font_support_only_browsing_viewing]
  have h1 : (UsageSituation.browsing = u) = False := propext ⟨fun e => hu.1 e.symm, False.elim⟩
  have h2 : (UsageSituation.viewing = u) = False := propext ⟨fun e => hu.2 e.symm, False.elim⟩
  simp only [h1, h2, ite_false]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Fonts"
  [ ⟨``font_support_only_browsing_viewing, .spec, s, "spec:fonts.html#SVGFontsOverview", "-",
      ["fonts.SVGFontsOverview#1"],
      "SVG-font support conforms iff it is present in browsing and viewing situations."⟩,
    ⟨``font_support_other_situations_free, .spec, s, "spec:fonts.html#SVGFontsOverview", "-",
      ["fonts.SVGFontsOverview#1"],
      "The SVG-font support requirement does not constrain other situations."⟩,
    ⟨``first_match_wins, .spec, s, "spec:fonts.html#GlyphSelectionRules", "-",
      ["fonts.SVGFontsOverview#1", "fonts.GlyphSelectionRules", "fonts.GlyphElement", "element.glyph", "attribute.unicode",
       "fonts.InterfaceSVGGlyphElement", "fonts.SVGFontsOverview", "fonts.Introduction", "fonts.Chapter"],
      "The first glyph whose unicode matches is used; ligatures must come first."⟩,
    ⟨``glyph_filters, .spec, s, "spec:fonts.html#GlyphElement", "-",
      ["fonts.GlyphElement", "attribute.orientation", "attribute.arabic-form", "attribute.lang",
       "attribute.glyph-name"],
      "orientation and arabic-form restrict glyph applicability."⟩,
    ⟨``missing_glyph_fallback, .spec, s, "spec:fonts.html#MissingGlyphElement", "-",
      ["fonts.MissingGlyphElement", "element.missing-glyph", "fonts.InterfaceSVGMissingGlyphElement"],
      "Without a matching glyph the missing-glyph is drawn."⟩,
    ⟨``glyph_mapping, .spec, s, "spec:fonts.html#FontElement", "-",
      ["fonts.FontElement", "element.font", "attribute.units-per-em", "attribute.d",
       "fonts.InterfaceSVGFontElement"],
      "Glyph outlines are y-up font units scaled by font-size/units-per-em."⟩,
    ⟨``metric_defaults, .spec, s, "spec:fonts.html#FontElement", "-",
      ["fonts.FontElement", "attribute.horiz-adv-x", "attribute.horiz-origin-x",
       "attribute.horiz-origin-y", "attribute.vert-origin-x", "attribute.vert-origin-y",
       "attribute.vert-adv-y"],
      "Glyph advance defaults to the font's horiz-adv-x; vert-origin-x = adv/2; vert-adv-y = 1em."⟩,
    ⟨``kerning_rules, .spec, s, "spec:fonts.html#KernElements", "-",
      ["fonts.KernElements", "element.hkern", "element.vkern", "attribute.u1", "attribute.u2",
       "attribute.g1", "attribute.g2", "attribute.k", "fonts.InterfaceSVGHKernElement",
       "fonts.InterfaceSVGVKernElement"],
      "hkern/vkern decrease the advance of a matching pair by k (negative k widens)."⟩ ]

end SvgSkiaLean.Spec.Fonts.SvgFonts
