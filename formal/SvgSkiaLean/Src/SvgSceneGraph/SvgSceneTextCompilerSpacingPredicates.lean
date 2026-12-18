import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs — spacing, `textLength` and positioning predicates

  SVG 1.1 §10.11 (`letter-spacing`, `word-spacing`) and §10.5 (`textLength`, default
  `lengthAdjust="spacing"`). Modelled: `HasSpacingAdjustment`, `HasSpacingAdjustments`,
  `HasEffectiveSpacingAdjustments`, `ResolveSpacingValue` / `ResolveSpacingPercentageBasis`,
  `HasOwnTextLengthAdjustment`, `TryGetOwnTextLength`, `GetOwnLengthAdjust`,
  `HasPerGlyphLayoutAdjustments`, `HasInheritedRotateValues`, `CanNeedMixedScriptSpacingRunLayout`,
  `SuppressesLetterSpacingForRun` (cursive-only runs), `SupportsLetterSpacing`,
  `SupportsTextPathLetterSpacing`, `IsWhitespaceCodepoint`, `IsTextPathWhitespace`, the scalar
  scans `ContainsCursiveTrackingCodepoint` / `ContainsEmojiPresentationCodepoint` /
  `ContainsBrowserCompatibleRunCodepoint`, the descendant chunk scans
  (`HasPositionedDescendantTextChunk`, `HasAbsolutelyPositionedDescendantTextChunk`) and
  `ApplyBaselineShiftToResetInitialAxes`. Unit conversion and Unicode classes are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSpacingPredicates

inductive Spacing | none | empty | length (v : Rat) | percent (v : Rat)
  deriving DecidableEq, Repr

/-- `HasSpacingAdjustment`. -/
def hasSpacing : Spacing → Bool
  | .none | .empty => false
  | .length v | .percent v => v != 0

theorem has_spacing_zero : hasSpacing (.length 0) = false ∧ hasSpacing .none = false ∧ hasSpacing (.percent 5) = true := by
  decide

/-- `HasSpacingAdjustments`. -/
def hasSpacings (letter word : Spacing) : Bool := hasSpacing letter || hasSpacing word

theorem has_spacings_normal : hasSpacings .none .empty = false := rfl

/-- `HasEffectiveSpacingAdjustments` (`byScalar` = the per-scalar check). -/
def effectiveSpacing (empty : Bool) (letter word : Spacing) (byScalar : Bool) : Bool :=
  if empty || !hasSpacings letter word then false else byScalar

theorem effective_spacing_requires (e : Bool) (l w : Spacing) (b : Bool) (h : effectiveSpacing e l w b = true) :
    e = false ∧ hasSpacings l w = true ∧ b = true := by
  cases e <;> cases hs : hasSpacings l w <;> simp_all [effectiveSpacing]

/-- `ResolveSpacingPercentageBasis`: 1.5 × the font size, else the cluster advance (≥ 0). -/
def percentBasis (fontSize fallback : Rat) : Rat := if 0 < fontSize then fontSize * (3/2) else max 0 fallback

/-- `ResolveSpacingValue` (`device` = the converted length). -/
def spacingValue (s : Spacing) (fontSize fallback : Rat) (device : Rat → Rat) : Rat :=
  match s with
  | .none | .empty => 0
  | .percent v => percentBasis fontSize fallback * (v / 100)
  | .length v => device v

theorem spacing_value_vectors (d : Rat → Rat) :
    spacingValue .none 16 0 d = 0 ∧ spacingValue (.percent 100) 16 0 d = 24 ∧ spacingValue (.length 3) 16 0 d = d 3 := by
  refine ⟨rfl, ?_, rfl⟩
  have : percentBasis 16 0 * (100 / 100) = 24 := by decide +kernel
  exact this

theorem percent_basis_nonneg (s f : Rat) : 0 ≤ percentBasis s f := by unfold percentBasis; split <;> grind

/-- `HasOwnTextLengthAdjustment` / `TryGetOwnTextLength`. -/
def ownTextLength (raw : Option String) (device : Rat) : Option Rat :=
  match raw with
  | some r => if r.toList.all Char.isWhitespace then none else if 0 < device then some device else none
  | none => none

theorem own_text_length_pos (r : Option String) (d v : Rat) (h : ownTextLength r d = some v) : 0 < v := by
  unfold ownTextLength at h; repeat' split at h
  all_goals simp_all

inductive Adjust | spacing | spacingAndGlyphs
  deriving DecidableEq, Repr

/-- `GetOwnLengthAdjust`: `spacing` unless `lengthAdjust` is specified (SVG 1.1 initial value). -/
def ownAdjust (specified : Bool) (attr : Adjust) : Adjust := if specified then attr else .spacing

theorem own_adjust_default (a : Adjust) : ownAdjust false a = .spacing := rfl

/-- `HasPerGlyphLayoutAdjustments`. -/
def perGlyph (rotate inheritedRotate shift spacing ownLength : Bool) : Bool :=
  rotate || inheritedRotate || shift || spacing || ownLength

theorem per_glyph_none : perGlyph false false false false false = false ∧ perGlyph false false false false true = true := by
  decide

/-- `HasInheritedRotateValues`: some ancestor text element has a non-blank `rotate`. -/
def inheritedRotate (ancestors : List (Option String)) : Bool :=
  ancestors.any fun r => match r with | some s => !s.toList.all Char.isWhitespace | none => false

theorem inherited_rotate_blank : inheritedRotate [none, some " "] = false ∧ inheritedRotate [some "30"] = true := by decide

/-- `CanNeedMixedScriptSpacingRunLayout`. -/
def mixedScript (empty : Bool) (letter : Spacing) (mixedDirections resolver : Bool) : Bool :=
  !empty && hasSpacing letter && mixedDirections && resolver

theorem mixed_script_needs_letter_spacing (e m r : Bool) : mixedScript e .none m r = false := by
  simp [mixedScript, hasSpacing]

/-- `SuppressesLetterSpacingForRun`: code points are (white space, cursive, supports spacing). -/
def suppresses (cps : List (Bool × Bool × Bool)) : Bool :=
  let rel := cps.filter (fun c => !c.1)
  rel.any (·.2.1) && !(rel.any fun c => !c.2.1 && c.2.2)

/-- Letter-spacing is only suppressed for purely cursive runs (white space aside). -/
theorem suppresses_mixed (pre post : List (Bool × Bool × Bool)) :
    suppresses (pre ++ (false, false, true) :: post) = false := by
  simp [suppresses]

theorem suppresses_arabic : suppresses [(false, true, false), (true, false, true), (false, true, false)] = true := by decide

/-- `SupportsLetterSpacing` / `SupportsTextPathLetterSpacing`. -/
def supportsLetter (empty cursive : Bool) : Bool := !empty && !cursive

def supportsTextPathLetter (simpleAscii : Bool) (len index : Nat) (cpSupports : Bool) : Bool :=
  if simpleAscii then index < len else cpSupports

theorem supports_letter_cursive (e : Bool) : supportsLetter e true = false := by cases e <;> rfl

theorem supports_text_path_ascii (n i : Nat) (b : Bool) (h : i < n) : supportsTextPathLetter true n i b = true := by
  simp [supportsTextPathLetter, h]

/-- `IsWhitespaceCodepoint` / `IsTextPathWhitespace`. -/
def isWsCodepoint (cp : List Char) : Bool := match cp with | c :: _ => c.isWhitespace | [] => false

def textPathWs (simpleAscii : Bool) (text : List Char) (i : Nat) (cpWs : Bool) : Bool :=
  if simpleAscii then match text[i]? with | some c => c.isWhitespace | none => false else cpWs

theorem ws_codepoint_vectors : isWsCodepoint [] = false ∧ isWsCodepoint [' '] = true ∧ isWsCodepoint ['a', ' '] = false := by
  decide

theorem text_path_ws_out_of_range (t : List Char) (b : Bool) : textPathWs true t t.length b = false := by
  simp [textPathWs]

/-- `ContainsCursiveTrackingCodepoint` / `ContainsEmojiPresentationCodepoint` /
    `ContainsBrowserCompatibleRunCodepoint` over decoded scalars. -/
def containsAny (p : Nat → Bool) (scalars : List Nat) : Bool := scalars.any p

theorem browser_compatible_union (e c : Nat → Bool) (ss : List Nat) :
    containsAny (fun s => e s || c s) ss = (containsAny e ss || containsAny c ss) := by
  simp only [containsAny]
  induction ss with
  | nil => rfl
  | cons s ss ih => simp only [List.any_cons, ih]; cases e s <;> cases c s <;> simp

theorem contains_empty (p : Nat → Bool) : containsAny p [] = false := rfl

theorem contains_emoji_vector : containsAny (fun s => decide (0x1F000 ≤ s ∧ s ≤ 0x1FAFF)) [0x41, 0x1F600] = true := by decide

/-- One level of `HasPositionedDescendantTextChunk` / `HasAbsolutelyPositionedDescendantTextChunk`:
    child text elements as (has x/y, has dx/dy or shift, recursive answer). -/
def positionedDesc (cs : List (Bool × Bool × Bool)) : Bool := cs.any fun c => c.1 || c.2.1 || c.2.2
def absoluteDesc (cs : List (Bool × Bool × Bool)) : Bool := cs.any fun c => c.1 || c.2.2

/-- An absolutely positioned descendant is in particular a positioned descendant. -/
theorem absolute_implies_positioned (cs : List (Bool × Bool × Bool)) (h : absoluteDesc cs = true) :
    positionedDesc cs = true := by
  simp only [absoluteDesc, positionedDesc, List.any_eq_true, Bool.or_eq_true] at *
  obtain ⟨c, hc, h⟩ := h
  exact ⟨c, hc, by rcases h with h | h <;> simp [h]⟩

theorem relative_only_not_absolute : absoluteDesc [(false, true, false)] = false ∧ positionedDesc [(false, true, false)] = true := by
  decide

/-- `ApplyBaselineShiftToResetInitialAxes`: the shift applies only on reset axes. -/
def shiftReset (rx ry : Bool) (shift cur : Rat × Rat) : Rat × Rat :=
  (if rx then cur.1 + shift.1 else cur.1, if ry then cur.2 + shift.2 else cur.2)

theorem shift_reset_none (s c : Rat × Rat) : shiftReset false false s c = c := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs"
  let sp := ["property.letter-spacing", "property.word-spacing"]
  [ ⟨``relative_only_not_absolute, .impl, s, f, "L21-L41", ["attribute.dx"], "Relative offsets make a positioned but not absolutely positioned descendant."⟩,
    ⟨``absolute_implies_positioned, .impl, s, f, "L43-L65", ["attribute.x"], "Absolutely positioned descendants are positioned descendants."⟩,
    ⟨``shift_reset_none, .impl, s, f, "L140-L164", ["property.baseline-shift"], "Baseline shift only applies to reset axes."⟩,
    ⟨``per_glyph_none, .impl, s, f, "L252-L261", ["attribute.rotate", "attribute.textLength"], "Per-glyph layout is needed for rotate, shifts, spacing or textLength."⟩,
    ⟨``inherited_rotate_blank, .impl, s, f, "L263-L275", ["attribute.rotate"], "Blank inherited rotate values are ignored."⟩,
    ⟨``has_spacings_normal, .impl, s, f, "L277-L281", sp, "Unset letter and word spacing are no adjustment."⟩,
    ⟨``mixed_script_needs_letter_spacing, .impl, s, f, "L283-L292", sp, "Mixed-script spacing layout needs letter-spacing."⟩,
    ⟨``effective_spacing_requires, .impl, s, f, "L294-L303", sp, "Effective spacing needs text and a spacing adjustment."⟩,
    ⟨``suppresses_mixed, .impl, s, f, "L395-L398", sp, "Letter-spacing is kept for runs with non-cursive letters."⟩,
    ⟨``contains_empty, .impl, s, f, "L400-L417", sp, "Empty text has no cursive code point."⟩,
    ⟨``contains_emoji_vector, .impl, s, f, "L419-L436", [], "ContainsEmojiPresentationCodepoint finds emoji scalars."⟩,
    ⟨``browser_compatible_union, .impl, s, f, "L438-L450", [], "Browser-compatible runs contain emoji or cursive scalars."⟩,
    ⟨``suppresses_arabic, .impl, s, f, "L452-L477", sp, "Purely cursive runs suppress letter-spacing."⟩,
    ⟨``own_text_length_pos, .impl, s, f, "L485-L498", ["attribute.textLength"], "TryGetOwnTextLength yields a positive length."⟩,
    ⟨``own_adjust_default, .impl, s, f, "L500-L506", ["attribute.lengthAdjust"], "lengthAdjust defaults to spacing."⟩,
    ⟨``has_spacing_zero, .impl, s, f, "L508-L513", sp, "Zero spacing is no adjustment."⟩,
    ⟨``spacing_value_vectors, .impl, s, f, "L515-L529", sp, "Spacing resolves lengths and percentages."⟩,
    ⟨``percent_basis_nonneg, .impl, s, f, "L531-L537", sp, "The percentage spacing basis is non-negative."⟩,
    ⟨``ws_codepoint_vectors, .impl, s, f, "L539-L542", ["text.WhiteSpace"], "IsWhitespaceCodepoint tests the first char."⟩,
    ⟨``text_path_ws_out_of_range, .impl, s, f, "L544-L553", ["text.WhiteSpace"], "Out-of-range text-path indexes are not white space."⟩,
    ⟨``supports_letter_cursive, .impl, s, f, "L555-L563", sp, "Cursive code points do not take letter-spacing."⟩,
    ⟨``supports_text_path_ascii, .impl, s, f, "L565-L574", sp, "Simple ASCII text-path code points take letter-spacing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSpacingPredicates
