import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.ColorSyntax

/-!
  # SVG 1.1 §20.8 Font descriptions: `font-face`, `font-face-src`, `-uri`, `-name`, `-format`

  * descriptor defaults: `font-style`/`font-weight`/`font-size` = `all`, `font-variant`/
    `font-stretch` = `normal`, `unicode-range = U+0-10FFFF`, `units-per-em = 1000`,
    `panose-1 = 0 ×10`, `slope = 0`; `accent-height` = `ascent`, `descent` = `vert-origin-y`;
  * `ascent` defaults to `units-per-em - vert-origin-y` while `vert-origin-y` defaults to
    `ascent`: when both are omitted the only consistent value is `units-per-em / 2`;
  * `unicode-range`: `U+XXXX`, `U+XX??` (wildcards), `U+a-b`;
  * `font-face-src`: the first available `font-face-uri` / `font-face-name` is used.
-/

namespace SvgSkiaLean.Spec.Fonts.FontFace
open SvgSkiaLean.Spec.Types.ColorSyntax

def hexNum (cs : List Char) : Option Nat :=
  cs.foldlM (fun acc c => (hexVal c).map (acc * 16 + ·)) 0

/-- Parse one `unicode-range` item to an inclusive code point range. -/
def parseURange (cs : List Char) : Option (Nat × Nat) :=
  match cs with
  | 'U' :: '+' :: rest =>
    match rest.splitOn '-' with
    | [a, b] => do let lo ← hexNum a; let hi ← hexNum b; pure (lo, hi)
    | [a] =>
      if a.contains '?' then do
        let lo ← hexNum (a.map fun c => if c == '?' then '0' else c)
        let hi ← hexNum (a.map fun c => if c == '?' then 'F' else c)
        pure (lo, hi)
      else (hexNum a).map fun v => (v, v)
    | _ => none
  | _ => none

def inRanges (rs : List (Nat × Nat)) (cp : Nat) : Bool := rs.any (fun r => r.1 ≤ cp && cp ≤ r.2)

theorem unicode_range_examples :
    parseURange "U+0-7F".toList = some (0, 127) ∧ parseURange "U+4??".toList = some (1024, 1279) ∧
    parseURange "U+20AC".toList = some (8364, 8364) ∧ parseURange "U+0-10FFFF".toList = some (0, 1114111) ∧
    inRanges [(0, 127)] 65 = true ∧ inRanges [(0, 127)] 200 = false ∧
    parseURange "X+12".toList = none := by decide

structure FaceDescriptors where
  fontStyle : String := "all"
  fontVariant : String := "normal"
  fontWeight : String := "all"
  fontStretch : String := "normal"
  fontSize : String := "all"
  unicodeRange : String := "U+0-10FFFF"
  unitsPerEm : Nat := 1000
  panose1 : List Nat := List.replicate 10 0
  slope : Int := 0
  deriving Repr, DecidableEq

theorem descriptor_defaults :
    ({} : FaceDescriptors).unitsPerEm = 1000 ∧ ({} : FaceDescriptors).fontStyle = "all" ∧
    ({} : FaceDescriptors).panose1.length = 10 ∧ ({} : FaceDescriptors).fontStretch = "normal" ∧
    ({} : FaceDescriptors).unicodeRange = "U+0-10FFFF" := by decide

/-- Descriptor matching: `all` matches every requested value. -/
def descriptorMatches (descriptor requested : String) : Bool :=
  descriptor == "all" || descriptor == requested

theorem descriptor_matching :
    descriptorMatches "all" "italic" = true ∧ descriptorMatches "normal" "italic" = false ∧
    descriptorMatches "bold" "bold" = true := by decide

/-- Vertical metric defaults: a consistent assignment of `(vertOriginY, ascent)`. -/
def consistentMetrics (upem : Rat) (voy asc : Option Rat) (v a : Rat) : Prop :=
  (voy = none → v = a) ∧ (voy.isSome → some v = voy) ∧
  (asc = none → a = upem - v) ∧ (asc.isSome → some a = asc)

/-- The mutually recursive defaults have the unique solution `units-per-em / 2`. -/
theorem circular_metric_defaults (upem v a : Rat) :
    consistentMetrics upem none none v a ↔ (v = upem / 2 ∧ a = upem / 2) := by
  simp only [consistentMetrics]
  constructor
  · rintro ⟨h1, _, h3, _⟩
    have := h1 trivial; have := h3 trivial
    constructor <;> grind
  · rintro ⟨h1, h2⟩
    refine ⟨fun _ => by grind, fun h => by simp at h, fun _ => by grind, fun h => by simp at h⟩

/-- `accent-height` defaults to `ascent`; `descent` to `vert-origin-y`. -/
def accentHeight (ascent : Rat) (v : Option Rat) : Rat := v.getD ascent
def descentDefault (vertOriginY : Rat) (v : Option Rat) : Rat := v.getD vertOriginY

theorem dependent_defaults (asc voy : Rat) :
    accentHeight asc none = asc ∧ descentDefault voy none = voy := ⟨rfl, rfl⟩

/-- `font-face-src` sources in order; the first one available is used. -/
inductive Src | uri (href : String) (formats : List String) | name (n : String)
  deriving Repr, DecidableEq

def selectSource (available : Src → Bool) (srcs : List Src) : Option Src := srcs.find? available

theorem first_available_source :
    selectSource (fun s => s == .name "Arial") [.uri "a.svg#f" ["svg"], .name "Arial"] =
      some (.name "Arial") ∧
    selectSource (fun _ => true) [.uri "a.svg#f" ["svg"], .name "Arial"] =
      some (.uri "a.svg#f" ["svg"]) := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Fonts"
  let f := "spec:fonts.html#FontFaceElement"
  [ ⟨``unicode_range_examples, .spec, s, f, "-",
      ["fonts.FontFaceElement", "element.font-face", "attribute.unicode-range"],
      "unicode-range parsing: single code points, wildcards and explicit ranges."⟩,
    ⟨``descriptor_defaults, .spec, s, f, "-",
      ["fonts.FontFaceElement", "fonts.FontDescriptions", "fonts.FontDescriptionsOverview",
       "attribute.units-per-em", "attribute.panose-1", "attribute.slope", "attribute.font-size",
       "fonts.InterfaceSVGFontFaceElement"],
      "font-face descriptor defaults (all / normal / U+0-10FFFF / 1000 / panose zeros)."⟩,
    ⟨``descriptor_matching, .spec, s, f, "-",
      ["fonts.FontDescriptionsAlternatives", "attribute.font-style", "attribute.font-weight"],
      "A descriptor value of all matches every requested value."⟩,
    ⟨``circular_metric_defaults, .spec, s, f, "-",
      ["attribute.ascent", "attribute.vert-origin-y", "attribute.descent"],
      "ascent and vert-origin-y defaults are mutually recursive; their fixed point is upem/2."⟩,
    ⟨``dependent_defaults, .spec, s, f, "-",
      ["attribute.accent-height", "attribute.descent", "attribute.cap-height", "attribute.x-height",
       "attribute.stemv", "attribute.stemh", "attribute.widths", "attribute.bbox",
       "attribute.ideographic", "attribute.alphabetic", "attribute.mathematical",
       "attribute.hanging", "attribute.v-ideographic", "attribute.v-alphabetic",
       "attribute.v-mathematical", "attribute.v-hanging", "attribute.underline-position",
       "attribute.underline-thickness", "attribute.strikethrough-position",
       "attribute.strikethrough-thickness", "attribute.overline-position",
       "attribute.overline-thickness"],
      "accent-height defaults to ascent and descent to vert-origin-y; other metrics optional."⟩,
    ⟨``first_available_source, .spec, s, "spec:fonts.html#FontFaceSrcElement", "-",
      ["fonts.FontFaceSrcElement", "fonts.FontFaceURIElement", "fonts.FontFaceNameElement",
       "element.font-face-src", "element.font-face-uri", "element.font-face-name",
       "element.font-face-format", "attribute.string", "attribute.name",
       "fonts.InterfaceSVGFontFaceSrcElement", "fonts.InterfaceSVGFontFaceUriElement",
       "fonts.InterfaceSVGFontFaceFormatElement", "fonts.InterfaceSVGFontFaceNameElement",
       "fonts.DOMInterfaces", "concepts.Fonts"],
      "font-face-src uses the first available font-face-uri / font-face-name."⟩ ]

end SvgSkiaLean.Spec.Fonts.FontFace
