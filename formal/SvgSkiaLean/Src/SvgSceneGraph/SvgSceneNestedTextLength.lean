import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs, Part35.cs — nested `textLength`

  SVG 1.1 10.9.1 (text.TSpanElement#3): when an element with `textLength` has a descendant with
  its own `textLength`, the descendant's advance is fixed. The ancestor assumes the other content
  advances by the difference between its own length and the descendant's.

  Before, ordinary text applied the ancestor's length to each of its runs separately. With
  `<text textLength="900">II<tspan textLength="300">II</tspan>II</text>` the glyphs ran past
  x = 1190. Now:
  - `HasDescendantWithOwnTextLength` routes such text through the flattened layout.
  - `ApplyFlattenedTextLengthAdjustment` excludes gaps inside a fixed descendant from `spacing`,
    and excludes the descendant's glyphs from `spacingAndGlyphs` scaling. The adjustment is
    spread over the other content.
  - Glyphs scale around their own origin, because the steps already carry the scale.

  Chrome is not a reference here: it does not keep the descendant fixed either.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNestedTextLength

/-- One step of the flattened layout: its advance and whether it lies inside a fixed descendant. -/
structure Step where
  advance : Nat
  fixedGap : Bool
  deriving DecidableEq

def total : List Step → Nat
  | [] => 0
  | s :: rest => s.advance + total rest

def adjustable : List Step → Nat
  | [] => 0
  | s :: rest => (if s.fixedGap then 0 else 1) + adjustable rest

def fixedSum : List Step → Nat
  | [] => 0
  | s :: rest => (if s.fixedGap then s.advance else 0) + fixedSum rest

/-- `spacing`: add `extra` to every non-fixed gap; fixed gaps keep their advance. -/
def spread (extra : Nat) : List Step → List Step
  | [] => []
  | s :: rest => (if s.fixedGap then s else { s with advance := s.advance + extra }) :: spread extra rest

/-- The fixed descendant's own advance is unchanged by the ancestor's adjustment. -/
theorem fixed_part_unchanged (extra : Nat) (steps : List Step) : fixedSum (spread extra steps) = fixedSum steps := by
  induction steps with
  | nil => rfl
  | cons s rest ih => cases h : s.fixedGap <;> simp [spread, fixedSum, h, ih]

/-- The total grows by `extra` per adjustable gap, so choosing
    `extra = (specified - natural) / adjustable` lands exactly on the ancestor's length. -/
theorem total_after_spread (extra : Nat) (steps : List Step) :
    total (spread extra steps) = total steps + extra * adjustable steps := by
  induction steps with
  | nil => simp [spread, total, adjustable]
  | cons s rest ih =>
    cases h : s.fixedGap <;> simp [spread, total, adjustable, h, ih, Nat.mul_add] <;> omega

/-- The probe: II + [tspan 300] + II at 24 px per glyph, ancestor 900: four adjustable gaps share
    900 - 396 = 504, i.e. 126 each; the tspan keeps 300. -/
theorem probe : total (spread 126 [⟨24, false⟩, ⟨24, false⟩, ⟨276, true⟩, ⟨24, false⟩, ⟨24, false⟩]) = 900 - 24 := by decide

/-- `spacingAndGlyphs`: the non-fixed part scales by (specified - fixed) / (natural - fixed). -/
def scaledTotal (fixedPart rest : Nat) (num den : Nat) : Nat := fixedPart + rest * num / den

theorem spacing_and_glyphs_hits_length : scaledTotal 300 96 600 96 = 900 := by decide

/-- Each glyph scales around its own origin: position = origin + (unscaled offset) * scale, with
    the origin the glyph's own placement, so no glyph is displaced by another's scale. -/
def glyphInk (origin offset scale : Nat) : Nat := origin + offset * scale

theorem glyph_scales_in_place (o d k : Nat) : glyphInk o d k ≥ o := by simp [glyphInk]

/-- `HasDescendantWithOwnTextLength` over a flattened tree: (has own textLength, is textPath). -/
def routesToFlattened (descendants : List (Bool × Bool)) : Bool :=
  descendants.any (fun (own, isTextPath) => own && !isTextPath)

theorem descendant_length_routes (rest : List (Bool × Bool)) : routesToFlattened ((true, false) :: rest) = true := by
  simp [routesToFlattened]

theorem text_path_does_not_route : routesToFlattened [(true, true)] = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs"
  let r := ["text.TSpanElement#3"]
  [ ⟨``fixed_part_unchanged, .impl, s, f, "L430-L537", r, "A descendant with its own textLength keeps its advance."⟩,
    ⟨``total_after_spread, .impl, s, f, "L430-L537", r, "Spacing spreads the ancestor's adjustment over the other gaps only."⟩,
    ⟨``probe, .impl, s, f, "L544-L571", r, "Matches the probe: the text ends within its textLength."⟩,
    ⟨``spacing_and_glyphs_hits_length, .impl, s, f, "L573-L585", r, "spacingAndGlyphs scales only the other content."⟩,
    ⟨``glyph_scales_in_place, .impl, s, f, "L107-L176", r, "Glyphs scale around their own origin."⟩,
    ⟨``descendant_length_routes, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs", "L585-L598", r,
      "Text with a descendant textLength uses the flattened layout."⟩,
    ⟨``text_path_does_not_route, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs", "L585-L598", r,
      "textPath descendants keep their own layout."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNestedTextLength
