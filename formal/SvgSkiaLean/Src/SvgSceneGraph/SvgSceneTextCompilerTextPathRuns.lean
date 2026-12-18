import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part29.cs / Part30.cs — text-path run placement

  SVG 1.1 §10.13.3: on a horizontal text path, `x` on a child gives a new absolute offset along
  the path and `y` is ignored; `dx` advances along the path. Modelled:
  `TryCreateTextPathRunPlacements` (cursor along the path), `ApplyTextPathAbsolutePosition`,
  `ApplyTextPathUserSpaceOffset` (0.001 tolerance, additive fallback),
  `CreateTextPathRunLengthOverrides` / `ResolveTextPathRunLengthOverride` (a `textLength` on the
  `textPath` shared by its runs), `TryGetLinkedFilters` (filter `href` chain),
  `MeasureStretchedTextPathRunBounds`, `TryCreateGlyphRunPath`, `ResolveStretchClusterSpacing`,
  `RemoveBidiFormattingControls` and `TryCreateStretchedTextPathClusters`. Path sampling,
  projection, shaping and measurement are opaque.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathRuns

/-- `ApplyTextPathAbsolutePosition`: `x` restarts at `base + x` (vertical offset reset); `y`
    alone is ignored. -/
def absolutePosition (base baseV : Rat) (x y : Option Rat) (cur curV : Rat) : Rat × Rat :=
  if x.isNone && y.isNone then (cur, curV)
  else match x with
    | some v => (base + v, baseV)
    | none => (cur, curV)

theorem absolute_position_y_ignored (b bv y c cv : Rat) : absolutePosition b bv none (some y) c cv = (c, cv) := by
  simp [absolutePosition]

theorem absolute_position_x (b bv x c cv : Rat) (y : Option Rat) : absolutePosition b bv (some x) y c cv = (b + x, bv) := by
  cases y <;> simp [absolutePosition]

/-- A text-path run: optional `x`, `dx`, and the advance its placement produced. -/
structure PRun where
  x : Option Rat
  dx : Rat
  advance : Rat

/-- The cursor loop of `TryCreateTextPathRunPlacements` (along the path). -/
def endOffset (base : Rat) : Rat → List PRun → Rat
  | cur, [] => cur
  | cur, r :: rs =>
    let c := (match r.x with | some v => base + v | none => cur) + r.dx
    endOffset base (c + r.advance) rs

/-- Without absolute `x` the end offset is the start plus all `dx` and advances. -/
theorem end_offset_relative (base : Rat) (rs : List PRun) (h : ∀ r ∈ rs, r.x = none) :
    ∀ cur, endOffset base cur rs = cur + (rs.map fun r => r.dx + r.advance).sum := by
  induction rs with
  | nil => intro cur; simp [endOffset]; grind
  | cons r rs ih =>
    intro cur
    have hx := h r (by simp)
    simp only [endOffset, hx, List.map_cons, List.sum_cons]
    rw [ih (fun q hq => h q (by simp [hq]))]; grind

/-- An absolute `x` makes the cursor before the run irrelevant. -/
theorem end_offset_absolute (base : Rat) (r : PRun) (rs : List PRun) (v : Rat) (hx : r.x = some v)
    (cur cur' : Rat) : endOffset base cur (r :: rs) = endOffset base cur' (r :: rs) := by
  simp [endOffset, hx]

/-- `TryCreateTextPathRunPlacements` guard. -/
def placementsOk (runs samples placed : Nat) : Bool := runs != 0 && samples ≥ 2 && placed > 0

theorem placements_need_samples (r p : Nat) : placementsOk r 1 p = false ∧ placementsOk 0 5 p = false := by
  simp [placementsOk]

/-- `ApplyTextPathUserSpaceOffset` (`projected` = the projection of the moved point, `none` when
    the current point or the projection is unavailable). -/
def absR (r : Rat) : Rat := if r < 0 then -r else r

def userSpaceOffset (dx dy cur curV : Rat) (projected : Option (Rat × Rat)) : Rat × Rat :=
  if absR dx ≤ 1/1000 ∧ absR dy ≤ 1/1000 then (cur, curV)
  else match projected with
    | some p => p
    | none => (cur + dx, curV + dy)

theorem user_space_offset_fallback (dx dy c cv : Rat) (h : 1/1000 < absR dx) :
    userSpaceOffset dx dy c cv none = (c + dx, cv + dy) := by
  have : ¬ (absR dx ≤ 1/1000 ∧ absR dy ≤ 1/1000) := by grind
  simp [userSpaceOffset, this]

/-- `CreateTextPathRunLengthOverrides`: per adjustable run (positive natural advance) a share of
    the specified length, the last adjustable run taking the clamped remainder. -/
def overrides (L total : Rat) (last : Nat) : Nat → Rat → List Rat → List (Option Rat)
  | _, _, [] => []
  | i, assigned, a :: as =>
    if a ≤ 0 then none :: overrides L total last (i + 1) assigned as
    else
      let t := if i = last then max 0 (L - assigned) else L * (a / total)
      some t :: overrides L total last (i + 1) (assigned + t) as

theorem overrides_nonneg (L total : Rat) (last : Nat) (hL : 0 ≤ L) (ht : 0 < total) :
    ∀ (as : List Rat) (i : Nat) (assigned t : Rat), some t ∈ overrides L total last i assigned as → 0 ≤ t := by
  intro as
  induction as with
  | nil => intro i a t h; simp [overrides] at h
  | cons a as ih =>
    intro i asg t h
    simp only [overrides] at h
    split at h
    · simp only [List.mem_cons, reduceCtorEq, false_or] at h; exact ih _ _ _ h
    · rename_i ha
      simp only [List.mem_cons, Option.some.injEq] at h
      rcases h with rfl | h
      · split
        · grind
        · have hi : 0 < total⁻¹ := Rat.inv_pos.mpr ht
          have : 0 ≤ a * total⁻¹ := Rat.mul_nonneg (by grind) (Rat.le_of_lt hi)
          rw [Rat.div_def]; exact Rat.mul_nonneg hL this
      · exact ih _ _ _ h

/-- Non-adjustable runs (no positive natural advance) get no override. -/
theorem overrides_skip (L total : Rat) (last i : Nat) (asg : Rat) (as : List Rat) :
    overrides L total last i asg (0 :: as) = none :: overrides L total last (i + 1) asg as := by
  simp [overrides]

theorem overrides_vector : overrides 90 30 1 0 0 [10, 20] = [some 30, some 60] := by decide +kernel

/-- `ResolveTextPathRunLengthOverride`. -/
def runOverride (ownLength : Bool) (runCount i : Nat) (specified : Option Rat) (table : Option (List (Option Rat))) :
    Option Rat :=
  if ownLength then none
  else if runCount = 1 ∧ specified.isSome then specified
  else match table with | some t => t.getD i none | none => none

theorem run_override_own (n i : Nat) (s : Option Rat) (t : Option (List (Option Rat))) :
    runOverride true n i s t = none ∧ runOverride false 1 i (some 5) t = some 5 := by
  simp [runOverride]

/-- `TryGetLinkedFilters`: follow the `href` chain until it ends or recurses. -/
def linkedFilters (next : Nat → Option Nat) (recursive : Nat → Bool) : Nat → Nat → List Nat
  | 0, _ => []
  | fuel + 1, f => f :: (if recursive f then [] else match next f with
      | some g => linkedFilters next recursive fuel g
      | none => [])

theorem linked_filters_head (next : Nat → Option Nat) (rec : Nat → Bool) (fuel f : Nat) :
    (linkedFilters next rec (fuel + 1) f).head? = some f := by simp [linkedFilters]

theorem linked_filters_stop (next : Nat → Option Nat) (rec : Nat → Bool) (fuel f : Nat) (h : rec f = true) :
    linkedFilters next rec (fuel + 1) f = [f] := by simp [linkedFilters, h]

/-- `TryCreateGlyphRunPath` guard. -/
def glyphRunOk (glyphs points : Nat) (resolved nonEmpty meaningful : Bool) : Bool :=
  !(glyphs == 0 || points != glyphs || !resolved) && nonEmpty && meaningful

theorem glyph_run_ok_counts (g p : Nat) (r n m : Bool) (h : glyphRunOk g p r n m = true) : 0 < g ∧ p = g := by
  simp [glyphRunOk] at h; omega

/-- `ResolveStretchClusterSpacing`. -/
def clusterSpacing (supportsLetter whitespace : Bool) (letter word : Rat) : Rat :=
  (if supportsLetter then letter else 0) + (if whitespace then word else 0)

theorem cluster_spacing_zero (l w : Rat) : clusterSpacing false false l w = 0 := by simp [clusterSpacing] <;> grind

/-- `IsBidiFormattingControl` and `RemoveBidiFormattingControls`. -/
def isBidiControl (c : Char) : Bool :=
  c = '\u061C' || c = '\u200E' || c = '\u200F' || ('\u202A' ≤ c && c ≤ '\u202E') || ('\u2066' ≤ c && c ≤ '\u2069')

def removeControls (s : List Char) : List Char := if s.any isBidiControl then s.filter (!isBidiControl ·) else s

theorem remove_controls_clean (s : List Char) : ∀ c ∈ removeControls s, isBidiControl c = false := by
  unfold removeControls; split
  · intro c hc; simp at hc; exact hc.2
  · rename_i h; intro c hc; simp only [List.any_eq_true, not_exists, not_and, Bool.not_eq_true] at h; exact h c hc

theorem remove_controls_idem (s : List Char) : removeControls (removeControls s) = removeControls s := by
  have hc := remove_controls_clean s
  have hn : (removeControls s).any isBidiControl = false := by
    simp only [List.any_eq_false, Bool.not_eq_true]; exact hc
  generalize removeControls s = t at hn ⊢
  simp [removeControls, hn]

/-- `TryCreateStretchedTextPathClusters`: shaped clusters, else the fallback clusters. -/
def stretchClusters {C : Type} (shaped fallback : Option C) : Option C := shaped.or fallback

theorem stretch_clusters_prefers_shaped {C : Type} (c : C) (f : Option C) : stretchClusters (some c) f = some c := rfl

/-- `MeasureStretchedTextPathRunBounds` over `(l, t, r, b)` boxes: union of glyph and decorations. -/
def unionBox (a b : Rat × Rat × Rat × Rat) : Rat × Rat × Rat × Rat :=
  (min a.1 b.1, min a.2.1 b.2.1, max a.2.2.1 b.2.2.1, max a.2.2.2 b.2.2.2)

def runBounds (glyph : Rat × Rat × Rat × Rat) (decos : List (Rat × Rat × Rat × Rat)) := decos.foldl unionBox glyph

theorem run_bounds_contains_glyph (g : Rat × Rat × Rat × Rat) (ds : List (Rat × Rat × Rat × Rat)) :
    (runBounds g ds).1 ≤ g.1 ∧ g.2.2.1 ≤ (runBounds g ds).2.2.1 := by
  unfold runBounds
  induction ds generalizing g with
  | nil => simp <;> grind
  | cons d ds ih =>
    simp only [List.foldl_cons]
    have := ih (unionBox g d)
    simp only [unionBox] at this ⊢; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part29.cs"
  let g := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part30.cs"
  let tp := ["text.TextpathLayoutRules"]
  [ ⟨``linked_filters_head, .impl, s, f, "L330-L353", ["property.filter"], "TryGetLinkedFilters starts with the referenced filter."⟩,
    ⟨``linked_filters_stop, .impl, s, f, "L330-L353", ["property.filter"], "A recursive filter href chain stops."⟩,
    ⟨``run_bounds_contains_glyph, .impl, s, f, "L379-L388", [], "Stretched run bounds include the glyph path."⟩,
    ⟨``end_offset_relative, .impl, s, f, "L443-L489", tp ++ ["attribute.dx"], "Text-path runs advance by dx and their advance along the path."⟩,
    ⟨``placements_need_samples, .impl, s, f, "L443-L489", tp, "Placement needs runs and at least two path samples."⟩,
    ⟨``overrides_nonneg, .impl, s, f, "L491-L564", ["attribute.textLength"], "Text-path run length overrides are non-negative."⟩,
    ⟨``overrides_vector, .impl, s, f, "L491-L564", ["attribute.textLength"], "Run length overrides are proportional to natural advances."⟩,
    ⟨``overrides_skip, .impl, s, f, "L491-L564", ["attribute.textLength"], "Runs without a natural advance get no override."⟩,
    ⟨``run_override_own, .impl, s, f, "L566-L587", ["attribute.textLength"], "A run's own textLength suppresses the shared override."⟩,
    ⟨``absolute_position_y_ignored, .impl, s, g, "L21-L43", tp ++ ["attribute.y"], "On a horizontal text path y is ignored."⟩,
    ⟨``absolute_position_x, .impl, s, g, "L21-L43", tp ++ ["attribute.x"], "On a horizontal text path x is a new absolute offset along the path."⟩,
    ⟨``end_offset_absolute, .impl, s, f, "L443-L489", tp, "An absolute x restarts the text-path cursor."⟩,
    ⟨``user_space_offset_fallback, .impl, s, g, "L45-L74", [], "Without a projection user-space offsets add along the path."⟩,
    ⟨``glyph_run_ok_counts, .impl, s, g, "L318-L333", [], "TryCreateGlyphRunPath needs one point per glyph."⟩,
    ⟨``cluster_spacing_zero, .impl, s, g, "L477-L494", ["property.letter-spacing"], "Stretch clusters without letter/word spacing get none."⟩,
    ⟨``remove_controls_clean, .impl, s, g, "L502-L529", ["property.unicode-bidi"], "RemoveBidiFormattingControls removes every bidi control."⟩,
    ⟨``remove_controls_idem, .impl, s, g, "L502-L529", ["property.unicode-bidi"], "RemoveBidiFormattingControls is idempotent."⟩,
    ⟨``stretch_clusters_prefers_shaped, .impl, s, g, "L538-L549", ["attribute.method"], "Stretch clusters prefer shaped clusters over the fallback."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextPathRuns
