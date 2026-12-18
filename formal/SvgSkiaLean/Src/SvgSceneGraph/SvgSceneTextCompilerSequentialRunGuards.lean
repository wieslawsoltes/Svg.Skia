import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part04.cs / Part05.cs — sequential compile run guards

  The eligibility guards of the compiled sequential fast paths
  (`CanUseSimpleScaledTextLengthSequentialCompileRun`,
  `CanUseSimpleAlignedTextLengthSpacingSequentialCompileRun`,
  `CanUseSimpleAlignedSpacingSequentialCompileRun`, `CanUseAlignedSequentialCompileRun`,
  `HasSupportedAlignedSequentialCompileSpacing`, `HasSupportedAlignedSequentialCompileTextLength`),
  the all-or-nothing `TryResolveSequentialCompileRuns`/`TryResolveSequentialCompileRun`, the
  fill-only check and the sub-0.001 offset shortcut of `OffsetCodepointPlacements` /
  `OffsetPositionedTextBlobPoints`. The style predicates the guards call are abstracted as the
  boolean fields of `Feat` (their own laws live with their definitions).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialRunGuards

inductive LengthAdjust | spacing | spacingAndGlyphs
  deriving DecidableEq, Repr

inductive Unit | number | px | percentage | em | ex
  deriving DecidableEq, Repr

/-- The predicates the guards evaluate on a run's style source and text. -/
structure Feat where
  sameAsLengthSource : Bool
  altGlyph : Bool
  textEmpty : Bool
  simpleAscii : Bool
  vertical : Bool
  multiplePositions : Bool
  rotate : Bool
  inheritedRotate : Bool
  nonBaselineShift : Bool
  ownTextLength : Bool
  decorations : Bool
  effectiveSpacing : Bool
  smallCaps : Bool
  browserTypeface : Bool
  mixedDirections : Bool
  customOpenType : Bool
  fontSizeResolved : Bool
  skiaMetrics : Bool
  hasLetter : Bool
  letterUnit : Unit
  hasWord : Bool
  wordUnit : Unit
  textLengthUnit : Unit
  deriving Repr

/-- `HasSupportedAlignedSequentialCompileSpacing`. -/
def supportedSpacing (f : Feat) : Bool :=
  if !f.hasLetter && !f.hasWord then false
  else if (f.hasLetter && f.letterUnit == .percentage) || (f.hasWord && f.wordUnit == .percentage) then false
  else f.effectiveSpacing

/-- `HasSupportedAlignedSequentialCompileTextLength`. -/
def supportedTextLength (f : Feat) : Bool :=
  f.ownTextLength && f.textLengthUnit != .percentage && f.textLengthUnit != .em && f.textLengthUnit != .ex

/-- `CanUseSimpleScaledTextLengthSequentialCompileRun` (`adj` = `GetOwnLengthAdjust(lengthSource)`). -/
def canScaled (adj : LengthAdjust) (lengthOk : Bool) (f : Feat) : Bool :=
  if !f.sameAsLengthSource || f.altGlyph || f.textEmpty || !f.simpleAscii || f.vertical ||
     f.multiplePositions || f.rotate || f.inheritedRotate || f.nonBaselineShift ||
     adj != .spacingAndGlyphs || f.decorations || f.effectiveSpacing || f.smallCaps ||
     f.browserTypeface || f.mixedDirections || f.customOpenType || !f.fontSizeResolved || !lengthOk
  then false else f.skiaMetrics

/-- `CanUseSimpleAlignedTextLengthSpacingSequentialCompileRun`. -/
def canAlignedLengthSpacing (adj : LengthAdjust) (lengthOk : Bool) (f : Feat) : Bool :=
  if f.altGlyph || f.textEmpty || !f.simpleAscii || f.vertical || f.rotate || f.inheritedRotate ||
     f.nonBaselineShift || (!f.sameAsLengthSource && f.ownTextLength) || adj != .spacing ||
     f.decorations || f.effectiveSpacing || f.smallCaps || f.mixedDirections || f.customOpenType ||
     !f.fontSizeResolved || !lengthOk
  then false else f.skiaMetrics

/-- `CanUseSimpleAlignedSpacingSequentialCompileRun`. -/
def canAlignedSpacing (f : Feat) : Bool :=
  if f.altGlyph || f.textEmpty || !f.simpleAscii || f.vertical || f.rotate || f.inheritedRotate ||
     f.nonBaselineShift || f.ownTextLength || f.decorations || f.smallCaps || f.mixedDirections ||
     f.customOpenType || !f.fontSizeResolved || !supportedSpacing f then false
  else if (f.hasLetter && f.letterUnit == .percentage) || (f.hasWord && f.wordUnit == .percentage) then false
  else f.skiaMetrics

/-- `CanUseAlignedSequentialCompileRun`. -/
def canAligned (f : Feat) : Bool :=
  if f.altGlyph || f.textEmpty || !f.simpleAscii || f.vertical || f.rotate || f.inheritedRotate ||
     f.nonBaselineShift || f.decorations || f.smallCaps || f.mixedDirections || f.customOpenType ||
     !f.fontSizeResolved then false
  else if !supportedSpacing f && !supportedTextLength f then false
  else f.skiaMetrics

/-- The scaled and the spacing text-length fast paths are mutually exclusive: they require
    different `lengthAdjust` values. -/
theorem scaled_and_spacing_paths_exclusive (adj : LengthAdjust) (l1 l2 : Bool) (f g : Feat) :
    ¬ (canScaled adj l1 f = true ∧ canAlignedLengthSpacing adj l2 g = true) := by
  rintro ⟨h1, h2⟩
  cases adj <;> simp_all [canScaled, canAlignedLengthSpacing]

/-- The scaled path only applies to the `textLength` element's own run, with
    `lengthAdjust="spacingAndGlyphs"`, no spacing adjustments and no per-glyph positioning. -/
theorem scaled_requires (adj : LengthAdjust) (l : Bool) (f : Feat) (h : canScaled adj l f = true) :
    f.sameAsLengthSource = true ∧ adj = .spacingAndGlyphs ∧ f.effectiveSpacing = false ∧
      f.multiplePositions = false ∧ f.rotate = false ∧ l = true := by
  unfold canScaled at h
  split at h
  · simp at h
  · rename_i hc; simp_all

/-- A descendant run with its own `textLength` blocks the spacing path of an ancestor length. -/
theorem aligned_length_spacing_rejects_nested_length (adj : LengthAdjust) (l : Bool) (f : Feat)
    (hs : f.sameAsLengthSource = false) (ho : f.ownTextLength = true) :
    canAlignedLengthSpacing adj l f = false := by
  simp [canAlignedLengthSpacing, hs, ho]

/-- Supported spacing needs a letter or word spacing, neither of them a percentage. -/
theorem supported_spacing_requires (f : Feat) (h : supportedSpacing f = true) :
    (f.hasLetter = true ∨ f.hasWord = true) ∧ (f.hasLetter = true → f.letterUnit ≠ .percentage) ∧
      (f.hasWord = true → f.wordUnit ≠ .percentage) ∧ f.effectiveSpacing = true := by
  unfold supportedSpacing at h
  cases hl : f.hasLetter <;> cases hw : f.hasWord <;> simp_all <;> grind

/-- Font-relative and percentage `textLength` values are not supported by the compiled path. -/
theorem supported_text_length_units (f : Feat) (h : supportedTextLength f = true) :
    f.ownTextLength = true ∧ f.textLengthUnit ≠ .percentage ∧ f.textLengthUnit ≠ .em ∧ f.textLengthUnit ≠ .ex := by
  simp_all [supportedTextLength]

/-- The simple spacing path is a special case of the aligned path. -/
theorem aligned_spacing_implies_aligned (f : Feat) (h : canAlignedSpacing f = true) : canAligned f = true := by
  unfold canAlignedSpacing at h
  unfold canAligned
  split at h
  · simp at h
  · rename_i hc
    split at h
    · simp at h
    · simp_all

/-- The aligned path always has spacing or a supported `textLength` to apply. -/
theorem aligned_has_adjustment (f : Feat) (h : canAligned f = true) :
    supportedSpacing f = true ∨ supportedTextLength f = true := by
  unfold canAligned at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · rename_i hc; cases h1 : supportedSpacing f <;> cases h2 : supportedTextLength f <;> simp_all

/-- `TryResolveSequentialCompileRuns`: every run must resolve, and the list must be non-empty. -/
def resolveAll {R Q : Type} (f : R → Option Q) : List R → Option (List Q)
  | [] => some []
  | r :: rs => match f r with
    | none => none
    | some q => (resolveAll f rs).map (q :: ·)

def tryResolveRuns {R Q : Type} (f : R → Option Q) (rs : List R) : Option (List Q) :=
  match resolveAll f rs with
  | some qs => if qs.length > 0 then some qs else none
  | none => none

theorem resolve_all_length {R Q : Type} (f : R → Option Q) :
    ∀ (rs : List R) (qs : List Q), resolveAll f rs = some qs → qs.length = rs.length
  | [], qs, h => by simp [resolveAll] at h; simp [← h]
  | r :: rs, qs, h => by
    simp only [resolveAll] at h
    split at h
    · simp at h
    · obtain ⟨t, ht, rfl⟩ := Option.map_eq_some_iff.mp h
      simp [resolve_all_length f rs t ht]

/-- Resolution is all-or-nothing: on success one resolved run per input run, at least one. -/
theorem try_resolve_runs_sound {R Q : Type} (f : R → Option Q) (rs : List R) (qs : List Q)
    (h : tryResolveRuns f rs = some qs) : qs.length = rs.length ∧ rs ≠ [] := by
  unfold tryResolveRuns at h
  split at h
  · rename_i qs' hq
    split at h
    · simp only [Option.some.injEq] at h; subst h
      have := resolve_all_length f rs _ hq
      exact ⟨this, by intro e; subst e; simp_all⟩
    · simp at h
  · simp at h

/-- `TryResolveSequentialCompileRun`: the run must use the resolved typeface and draw text. -/
def tryResolveRun (usesResolvedTypeface : Bool) (drawText : List Char) : Option (List Char) :=
  if !usesResolvedTypeface || drawText.isEmpty then none else some drawText

theorem try_resolve_run_some (u : Bool) (t r : List Char) (h : tryResolveRun u t = some r) :
    u = true ∧ r = t ∧ t ≠ [] := by
  unfold tryResolveRun at h
  split at h
  · simp at h
  · rename_i hc
    simp only [Option.some.injEq] at h; subst h
    cases u <;> cases t <;> simp_all

/-- `CanDrawResolvedSequentialCompileRunFillOnly`. -/
def canFillOnly (validStroke decorations : Bool) : Bool := !validStroke && !decorations

theorem fill_only_iff (s d : Bool) : canFillOnly s d = true ↔ s = false ∧ d = false := by
  cases s <;> cases d <;> decide

def absR (r : Rat) : Rat := if r < 0 then -r else r

/-- `OffsetPositionedTextBlobPoints` (and the point/scale-origin part of
    `OffsetCodepointPlacements`): offsets within `0.001` on both axes are skipped. -/
def offsetPoints (ps : List (Rat × Rat)) (dx dy : Rat) : List (Rat × Rat) :=
  if ps.isEmpty || (absR dx ≤ 1/1000 && absR dy ≤ 1/1000) then ps
  else ps.map fun p => (p.1 + dx, p.2 + dy)

theorem offset_points_length (ps : List (Rat × Rat)) (dx dy : Rat) : (offsetPoints ps dx dy).length = ps.length := by
  unfold offsetPoints; split <;> simp

/-- Every point moves by exactly the offset, unless the offset is below the tolerance. -/
theorem offset_points_shift (ps : List (Rat × Rat)) (dx dy : Rat) (h : 1/1000 < absR dx) (i : Nat)
    (hi : i < ps.length) :
    (offsetPoints ps dx dy)[i]'(by simp [offset_points_length, hi]) = (ps[i].1 + dx, ps[i].2 + dy) := by
  have hne : ps.isEmpty = false := by cases ps <;> simp_all
  have hx : ¬ absR dx ≤ 1/1000 := by grind
  simp [offsetPoints, hne, hx]

theorem offset_points_tolerance (ps : List (Rat × Rat)) :
    offsetPoints ps (1/1000) (-1/1000) = ps := by
  have h1 : absR (1/1000) ≤ 1/1000 := by decide +kernel
  have h2 : absR (-1/1000) ≤ 1/1000 := by decide +kernel
  simp [offsetPoints, h1, h2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f4 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part04.cs"
  let f5 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part05.cs"
  [ ⟨``try_resolve_runs_sound, .impl, s, f4, "L21-L40", [],
      "TryResolveSequentialCompileRuns is all-or-nothing and needs at least one run."⟩,
    ⟨``try_resolve_run_some, .impl, s, f4, "L42-L63", [],
      "TryResolveSequentialCompileRun requires the resolved typeface and non-empty draw text."⟩,
    ⟨``fill_only_iff, .impl, s, f4, "L144-L148", [],
      "The fill-only shortcut needs no valid stroke and no decoration layers."⟩,
    ⟨``scaled_requires, .impl, s, f4, "L438-L468", ["attribute.lengthAdjust", "attribute.textLength"],
      "The scaled textLength path needs the length element's own run with lengthAdjust=spacingAndGlyphs."⟩,
    ⟨``aligned_length_spacing_rejects_nested_length, .impl, s, f4, "L481-L509", ["attribute.textLength"],
      "A nested own textLength blocks the ancestor's spacing textLength path."⟩,
    ⟨``scaled_and_spacing_paths_exclusive, .impl, s, f4, "L438-L509", ["attribute.lengthAdjust"],
      "The scaled and spacing textLength fast paths never both apply."⟩,
    ⟨``aligned_spacing_implies_aligned, .impl, s, f5, "L139-L170", ["property.letter-spacing", "property.word-spacing"],
      "The simple aligned spacing path is a special case of the aligned path."⟩,
    ⟨``aligned_has_adjustment, .impl, s, f5, "L172-L202", [],
      "The aligned path always has supported spacing or textLength to apply."⟩,
    ⟨``supported_spacing_requires, .impl, s, f5, "L204-L220", ["property.letter-spacing", "property.word-spacing"],
      "Supported spacing needs non-percentage letter or word spacing with an effective adjustment."⟩,
    ⟨``supported_text_length_units, .impl, s, f5, "L222-L232", ["attribute.textLength"],
      "Percentage, em and ex textLength values are not supported by the compiled path."⟩,
    ⟨``offset_points_shift, .impl, s, f5, "L234-L255", [],
      "OffsetCodepointPlacements shifts every placement by the offset above the tolerance."⟩,
    ⟨``offset_points_tolerance, .impl, s, f5, "L257-L272", [],
      "OffsetPositionedTextBlobPoints skips offsets within 0.001 on both axes."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialRunGuards
