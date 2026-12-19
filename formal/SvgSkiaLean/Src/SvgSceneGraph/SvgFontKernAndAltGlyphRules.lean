import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs, SvgFontTextRenderer.cs — `kern` and `altGlyph` validity

  - fonts.KernElements#1: `k` is required on `hkern`/`vkern`. A kern element without `k` is in
    error and contributes no rule. It used to become a zero rule which, matching first, hid any
    later rule for the same pair. `SvgKernRule.Create` now returns no rule.
  - linking.processingIRI#3: `altGlyph` must reference an `altGlyphDef` or a `glyph`. A reference
    to anything else (`glyphRef`, `altGlyphItem`, ...) is invalid, and the altGlyph renders its
    own character data. `TryResolveReferencedAltGlyphTarget` rejects such targets for `altGlyph`
    owners; `glyphRef` references are still resolved for `altGlyphDef` content.

  Chrome has no SVG fonts to compare with, so these follow the SVG 1.1 text (SpecBatch9Tests).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontKernAndAltGlyphRules

structure Kern where
  hasK : Bool
  k : Nat
  deriving DecidableEq

/-- `SvgKernRule.Create` (pair matching elided): rules only for kern elements with `k`. -/
def rules (ks : List Kern) : List Nat := ks.filterMap (fun e => if e.hasK then some e.k else none)

/-- `GetKerning`: the first matching rule wins. -/
def kerning (ks : List Kern) : Nat := (rules ks).headD 0

theorem kern_without_k_ignored (rest : List Kern) (k : Nat) : kerning (⟨false, k⟩ :: rest) = kerning rest := by
  simp [kerning, rules]

theorem later_rule_applies : kerning [⟨false, 0⟩, ⟨true, 20⟩] = 20 := by decide

inductive Target | glyph | altGlyphDef | glyphRef | altGlyphItem | other
  deriving DecidableEq

/-- Whether an altGlyph reference is valid; invalid ones fall back to the element's text. -/
def validAltGlyphTarget : Target → Bool
  | .glyph | .altGlyphDef => true
  | _ => false

theorem glyph_and_def_valid : validAltGlyphTarget .glyph = true ∧ validAltGlyphTarget .altGlyphDef = true := ⟨rfl, rfl⟩

theorem glyph_ref_target_invalid : validAltGlyphTarget .glyphRef = false ∧ validAltGlyphTarget .altGlyphItem = false := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  [ ⟨``kern_without_k_ignored, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs", "L413-L433",
      ["fonts.KernElements#1"], "A kern element without k contributes no rule."⟩,
    ⟨``later_rule_applies, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part03.cs", "L413-L433",
      ["fonts.KernElements#1"], "A later valid rule for the same pair still applies."⟩,
    ⟨``glyph_and_def_valid, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L227-L271",
      ["linking.processingIRI#3"], "altGlyph may reference a glyph or an altGlyphDef."⟩,
    ⟨``glyph_ref_target_invalid, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L227-L271",
      ["linking.processingIRI#3"], "Other altGlyph targets are invalid; the element's text renders."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontKernAndAltGlyphRules
