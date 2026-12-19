import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs — quantified laws

  Font descriptors built from `<font-face>` elements and from CSS `@font-face` rules.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart03Depth

/-- The fields of `SvgFontDescriptor`; the style/variant/weight parsers are parameters. -/
structure Desc (σ ν ω μ υ : Type) where
  family : List Char
  style : σ
  variant : ν
  weight : ω
  range : Option μ
  uri : υ

/-- The parsers shared by both factories. -/
structure Parsers (σ ν ω μ : Type) where
  trim : List Char → List Char
  style : Option String → σ
  variant : Option String → ν
  weight : Option String → ω
  range : Option String → Option μ

/-- `FromCssFontFace`: the unicode-range matcher is kept only when it parses. -/
def fromCss {σ ν ω μ υ : Type} (p : Parsers σ ν ω μ) (family : List Char) (uri : υ)
    (st va we ur : Option String) : Desc σ ν ω μ υ :=
  { family := p.trim family, style := p.style st, variant := p.variant va, weight := p.weight we,
    range := match p.range ur with | some m => some m | none => none, uri := uri }

/-- `FromSvgFontFace`: attributes are read from the element (absent ↦ `none`). -/
def fromSvg {σ ν ω μ υ : Type} (p : Parsers σ ν ω μ) (attr : String → Option String)
    (family : List Char) (uri : υ) : Desc σ ν ω μ υ :=
  { family := p.trim family, style := p.style (attr "font-style"),
    variant := p.variant (attr "font-variant"), weight := p.weight (attr "font-weight"),
    range := match p.range (attr "unicode-range") with | some m => some m | none => none, uri := uri }

/-- A CSS face has a unicode-range matcher exactly when its value parses, and the family is
    the trimmed family name. -/
theorem from_css_range_iff {σ ν ω μ υ : Type} (p : Parsers σ ν ω μ) (family : List Char) (uri : υ)
    (st va we ur : Option String) :
    (fromCss p family uri st va we ur).range = p.range ur ∧
    (fromCss p family uri st va we ur).family = p.trim family ∧
    (fromCss p family uri st va we ur).uri = uri := by
  simp only [fromCss, and_true]
  cases p.range ur <;> rfl

/-- A `<font-face>` element and an `@font-face` rule with the same declarations produce the
    same descriptor. -/
theorem from_svg_agrees_with_css {σ ν ω μ υ : Type} (p : Parsers σ ν ω μ)
    (attr : String → Option String) (family : List Char) (uri : υ) :
    fromSvg p attr family uri =
      fromCss p family uri (attr "font-style") (attr "font-variant") (attr "font-weight")
        (attr "unicode-range") := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer.Part03"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs"
  [ ⟨``from_svg_agrees_with_css, .impl, s, f, "L152-L165", [], "An SVG font-face element yields the same descriptor as the equivalent @font-face rule."⟩,
    ⟨``from_css_range_iff, .impl, s, f, "L167-L176", [], "A CSS face keeps a unicode-range matcher exactly when the value parses."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart03Depth
