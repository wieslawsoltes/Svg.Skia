import SvgSkiaLean.Spec.Text.FontsTablesBaselines

/-!
  # SVG 1.1 §10.7.3 Glyph orientation within a text run

  * Glyph orientation alters the orientation of characters relative to the inline-progression
    direction: in vertical text an upright glyph advances by its height, a glyph rotated by
    90° by its width.
  * Rotated text keeps ligatures and other glyph combining: the rotation applies to the glyph
    clusters produced by substitution.
  * Which characters `auto` rotates may vary across user agents: any policy keeping full-width
    (ideographic) characters upright and rotating others by 0° or 90° conforms.
  * An `<angle>` value is rounded to the closest of 0°, 90°, 180°, 270°.
-/

namespace SvgSkiaLean.Spec.Text.GlyphOrientation

open SvgSkiaLean.Spec.Text.FontsTablesBaselines (ligate ligate_preserves_text)

/-- Inline advance of a glyph `(width, height)` in vertical text at a given orientation. -/
def verticalAdvance (orientation : Nat) (w h : Rat) : Rat :=
  if orientation = 90 ∨ orientation = 270 then w else h

theorem orientation_changes_advance (w h : Rat) :
    verticalAdvance 0 w h = h ∧ verticalAdvance 90 w h = w ∧ verticalAdvance 270 w h = w := by
  simp [verticalAdvance]

/-- Rotated layout: substitute first, then rotate each resulting glyph cluster. -/
def rotatedRun (isLig : Char → Char → Bool) (s : List Char) : List (List Char × Nat) :=
  (ligate isLig s).map fun c => (c, 90)

theorem rotation_keeps_ligatures (isLig : Char → Char → Bool) (s : List Char) :
    (rotatedRun isLig s).map (·.1) = ligate isLig s ∧
    ((rotatedRun isLig s).map (·.1)).flatten = s ∧ ∀ g ∈ rotatedRun isLig s, g.2 = 90 := by
  have e : (rotatedRun isLig s).map (·.1) = ligate isLig s := by
    simp [rotatedRun, List.map_map, Function.comp_def]
  refine ⟨e, ?_, by simp [rotatedRun]⟩
  rw [e]; exact (ligate_preserves_text isLig s).1

def conformingAuto (fullWidth : Char → Bool) (policy : Char → Nat) : Prop :=
  ∀ c, (fullWidth c = true → policy c = 0) ∧ (policy c = 0 ∨ policy c = 90)

theorem auto_rotation_may_vary :
    let fw : Char → Bool := fun c => c == '漢'
    let uaA : Char → Nat := fun c => if fw c then 0 else 90
    let uaB : Char → Nat := fun c => if fw c || c == '1' then 0 else 90
    conformingAuto fw uaA ∧ conformingAuto fw uaB ∧ uaA '1' ≠ uaB '1' := by
  refine ⟨fun c => ?_, fun c => ?_, by decide⟩ <;> by_cases h : c = '漢' <;> simp [h] <;>
    (try by_cases h' : c = '1') <;> simp_all

/-- Round an angle in `[0, 360)` to the closest permitted orientation. -/
def roundOrientation (a : Rat) : Nat :=
  if a < 45 then 0 else if a < 135 then 90 else if a < 225 then 180 else if a < 315 then 270 else 0

/-- Cyclic distance in degrees between `a ∈ [0, 360)` and a permitted orientation. -/
def cyclicDist (a : Rat) (o : Nat) : Rat :=
  let d := if a ≤ o then (o : Rat) - a else a - o
  if d ≤ 180 then d else 360 - d

theorem round_to_closest (a : Rat) (h0 : 0 ≤ a) (h1 : a < 360) :
    roundOrientation a ∈ [0, 90, 180, 270] ∧ 0 ≤ cyclicDist a (roundOrientation a) ∧
      cyclicDist a (roundOrientation a) ≤ 45 := by
  unfold roundOrientation cyclicDist
  by_cases c1 : a < 45 <;> by_cases c2 : a < 135 <;> by_cases c3 : a < 225 <;>
    by_cases c4 : a < 315 <;> simp only [c1, c2, c3, c4, ite_true, ite_false] <;>
    refine ⟨by decide, ?_⟩ <;> push_cast <;> split <;> split <;> constructor <;> grind

/-- The canonical policy (upright full-width, everything else rotated 90°) conforms. -/
theorem canonical_auto_conforms (fullWidth : Char → Bool) :
    conformingAuto fullWidth (fun c => if fullWidth c then 0 else 90) := by
  intro c; cases h : fullWidth c <;> simp [h]

/-- User agents may differ: re-deciding any non-full-width character between 0° and 90° keeps
  a conforming policy conforming. -/
theorem auto_rotation_ua_choice (fullWidth : Char → Bool) (policy : Char → Nat) (c : Char)
    (o : Nat) (hp : conformingAuto fullWidth policy) (hc : fullWidth c = false)
    (ho : o = 0 ∨ o = 90) :
    conformingAuto fullWidth (fun x => if x = c then o else policy x) := by
  intro x
  by_cases hx : x = c
  · subst hx; simp [hc, ho]
  · simp only [hx, ite_false]; exact hp x

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#GlyphOrientation"
  [ ⟨``orientation_changes_advance, .spec, s, a, "-", ["text.GlyphOrientation#1"],
      "Altering glyph orientation changes which glyph dimension advances the inline direction."⟩,
    ⟨``rotation_keeps_ligatures, .spec, s, a, "-", ["text.GlyphOrientation#2"],
      "Rotated runs keep ligature clusters; rotation applies after glyph combining."⟩,
    ⟨``auto_rotation_may_vary, .spec, s, a, "-", ["text.GlyphOrientation#3"],
      "Different user agents may conformingly auto-rotate different characters."⟩,
    ⟨``canonical_auto_conforms, .spec, s, a, "-", ["text.GlyphOrientation#3"],
      "For every full-width classification, upright-ideographs/rotate-others conforms."⟩,
    ⟨``auto_rotation_ua_choice, .spec, s, a, "-", ["text.GlyphOrientation#3"],
      "Any non-full-width character's auto rotation (0 or 90) is a free user-agent choice."⟩,
    ⟨``round_to_closest, .spec, s, a, "-",
      ["text.GlyphOrientation#4", "property.glyph-orientation-vertical",
       "property.glyph-orientation-horizontal"],
      "Angles are rounded to the closest of 0, 90, 180, 270 degrees."⟩ ]

end SvgSkiaLean.Spec.Text.GlyphOrientation
