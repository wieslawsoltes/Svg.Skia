import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.4–10.5 `text` / `tspan` positioning: `x y dx dy rotate`, `textLength`

  * per-character attribute values come from the *nearest* ancestor `text`/`tspan` that
    supplies a value for that character;
  * `rotate`: extra numbers are ignored; extra characters reuse the *last* number of that
    element's list;
  * the current text position advances by each glyph's advance; an absolute `x` resets it,
    `dx` shifts it (and therefore every later glyph);
  * `textLength` with `lengthAdjust="spacing"`: advances are adjusted so the run has exactly the
    requested length; with `spacingAndGlyphs` glyphs are scaled by `textLength / natural`.
-/

namespace SvgSkiaLean.Spec.Text.Positioning

/-- One element's list for a character range `[start, stop)`, innermost layers first. -/
structure Layer where
  start : Nat
  stop : Nat
  values : List Rat

/-- `x`/`y`/`dx`/`dy`: value for character `i` from the nearest element supplying one. -/
def charValue : List Layer → Nat → Option Rat
  | [], _ => none
  | l :: ls, i =>
    if l.start ≤ i ∧ i < l.stop then
      match l.values[i - l.start]? with
      | some v => some v
      | none => charValue ls i
    else charValue ls i

/-- `rotate`: like `charValue`, but characters past the list reuse its last number. -/
def rotateValue : List Layer → Nat → Option Rat
  | [], _ => none
  | l :: ls, i =>
    if l.start ≤ i ∧ i < l.stop ∧ l.values ≠ [] then
      some (l.values.getD (i - l.start) (l.values.getLastD 0))
    else rotateValue ls i

theorem nearest_ancestor_wins (i : Nat) :
    charValue [⟨2, 4, [7]⟩, ⟨0, 10, [0, 1, 2, 3]⟩] 2 = some 7 ∧
    charValue [⟨2, 4, [7]⟩, ⟨0, 10, [0, 1, 2, 3]⟩] 3 = some 3 ∧
    charValue [⟨2, 4, [7]⟩, ⟨0, 10, [0, 1, 2, 3]⟩] 5 = none ∧
    charValue [] i = none := by
  refine ⟨?_, ?_, ?_, rfl⟩ <;> simp [charValue]

theorem rotate_last_value_propagates :
    rotateValue [⟨0, 5, [10, 20]⟩] 0 = some 10 ∧ rotateValue [⟨0, 5, [10, 20]⟩] 4 = some 20 ∧
    rotateValue [⟨0, 2, [10, 20, 30]⟩] 2 = none ∧
    rotateValue [⟨1, 3, [5]⟩, ⟨0, 5, [10, 20]⟩] 2 = some 5 := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> simp [rotateValue]

/-- Glyph x positions: `x_i = (absolute x_i or current) + dx_i`, then advance. -/
def layout : List Rat → (Nat → Option Rat) → (Nat → Rat) → Nat → Rat → List Rat
  | [], _, _, _, _ => []
  | a :: as, xs, dxs, i, cur =>
    let xi := (xs i).getD cur + dxs i
    xi :: layout as xs dxs (i + 1) (xi + a)

/-- Without positioning attributes glyphs follow each other by their advances. -/
theorem layout_plain (a b c start : Rat) :
    layout [a, b, c] (fun _ => none) (fun _ => 0) 0 start = [start, start + a, start + a + b] := by
  simp [layout]; grind

/-- `dx` on one glyph shifts it and every following glyph; an absolute `x` resets the pen. -/
theorem dx_and_x_effects (a b c start d x : Rat) :
    layout [a, b, c] (fun _ => none) (fun i => if i = 1 then d else 0) 0 start =
      [start, start + a + d, start + a + d + b] ∧
    layout [a, b, c] (fun i => if i = 1 then some x else none) (fun _ => 0) 0 start =
      [start, x, x + b] := by
  constructor <;> simp [layout] <;> grind

/-- Text chunks start at character 0 and at every character with an absolute `x` (or `y`). -/
def chunkStarts (n : Nat) (hasAbs : Nat → Bool) : List Nat :=
  (List.range n).filter (fun i => i == 0 || hasAbs i)

theorem chunk_starts_example :
    chunkStarts 6 (fun i => i == 3) = [0, 3] ∧ chunkStarts 3 (fun _ => false) = [0] := by decide

/-- `lengthAdjust="spacing"`: each of the `n` advances gets `(L - natural)/n` extra. -/
def adjustSpacing (advances : List Rat) (L : Rat) : List Rat :=
  let extra := (L - advances.sum) / advances.length
  advances.map (· + extra)

theorem sum_map_add (as : List Rat) (e : Rat) : (as.map (· + e)).sum = as.sum + as.length * e := by
  induction as with
  | nil => simp; grind
  | cons a as ih => simp only [List.map_cons, List.sum_cons, ih, List.length_cons]; push_cast; grind

theorem text_length_spacing (advances : List Rat) (L : Rat) (h : advances ≠ []) :
    (adjustSpacing advances L).sum = L := by
  simp only [adjustSpacing, sum_map_add]
  have hn : (advances.length : Rat) ≠ 0 := by
    have : advances.length ≠ 0 := by simpa using h
    exact_mod_cast this
  grind

/-- `spacingAndGlyphs`: horizontal glyph scale factor. -/
def glyphStretch (natural L : Rat) : Rat := L / natural

theorem text_length_glyphs (advances : List Rat) (L : Rat) (h : advances.sum ≠ 0) :
    glyphStretch advances.sum L * advances.sum = L := Rat.div_mul_cancel h

/-- `SVGTextContentElement.LENGTHADJUST_*`. -/
def lengthAdjustCodes : List (String × Nat) := [("spacing", 1), ("spacingAndGlyphs", 2)]

theorem length_adjust_codes : lengthAdjustCodes.map (·.2) = [1, 2] := by decide

/-- For every character beyond the element's `rotate` list, the element's *last* number is
  used; characters within the list get their own number. -/
theorem rotate_extra_characters_last (l : Layer) (ls : List Layer) (i : Nat)
    (hs : l.start ≤ i) (he : i < l.stop) (hv : l.values ≠ []) :
    (l.values.length ≤ i - l.start → rotateValue (l :: ls) i = some (l.values.getLast hv)) ∧
    (∀ h : i - l.start < l.values.length, rotateValue (l :: ls) i = some l.values[i - l.start]) := by
  have hc : l.start ≤ i ∧ i < l.stop ∧ l.values ≠ [] := ⟨hs, he, hv⟩
  refine ⟨fun hl => ?_, fun h => ?_⟩
  · rw [rotateValue, ite_eq_left hc, List.getD_eq_getElem?_getD, List.getElem?_eq_none hl,
      List.getLastD_eq_getLast?, List.getLast?_eq_some_getLast hv]
    rfl
  · rw [rotateValue, ite_eq_left hc, List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
    rfl

/-- A descendant without its own `rotate` numbers defers to its ancestors' lists. -/
theorem rotate_defers_to_ancestor (st sp i : Nat) (ls : List Layer) :
    rotateValue (⟨st, sp, []⟩ :: ls) i = rotateValue ls i := by
  simp [rotateValue]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let t := "spec:text.html#TSpanElement"
  [ ⟨``nearest_ancestor_wins, .spec, s, t, "-",
      ["text.TSpanElement", "text.TextElement", "element.tspan", "element.text", "attribute.x",
       "attribute.y", "attribute.dx", "attribute.dy", "text.InterfaceSVGTextPositioningElement"],
      "Per-character x/y/dx/dy come from the nearest ancestor supplying a value."⟩,
    ⟨``rotate_last_value_propagates, .spec, s, t, "-",
      ["text.TSpanElement#1", "text.TSpanElement#5", "text.TSpanElement", "attribute.rotate"],
      "rotate: extra characters reuse the last number; extra numbers are ignored."⟩,
    ⟨``rotate_extra_characters_last, .spec, s, t, "-",
      ["text.TSpanElement#1", "text.TSpanElement#5", "text.TSpanElement#2", "attribute.rotate"],
      "For every character past the rotate list, the list's last number is applied."⟩,
    ⟨``rotate_defers_to_ancestor, .spec, s, t, "-", ["text.TSpanElement#2", "attribute.rotate"],
      "A tspan without rotate numbers takes the rotation from its ancestors' lists."⟩,
    ⟨``layout_plain, .spec, s, "spec:text.html#TextLayout", "-",
      ["text.TextLayoutIntroduction#1", "text.TextLayout", "text.TextLayoutIntroduction", "text.Introduction", "text.Chapter"],
      "Glyphs advance the current text position by their advances."⟩,
    ⟨``dx_and_x_effects, .spec, s, t, "-", ["text.TSpanElement", "attribute.dx", "attribute.x"],
      "dx shifts the current and all following glyphs; absolute x resets the pen."⟩,
    ⟨``chunk_starts_example, .spec, s, "spec:text.html#TextAlignmentProperties", "-",
      ["text.TextAlignmentProperties", "text.AlignmentProperties"],
      "Each absolute x/y starts a new text chunk."⟩,
    ⟨``text_length_spacing, .spec, s, "spec:text.html#TextElement", "-",
      ["text.TextElement#2", "text.TextElement#3", "text.TextElement", "attribute.textLength", "attribute.lengthAdjust"],
      "lengthAdjust=spacing makes the run exactly textLength long."⟩,
    ⟨``text_length_glyphs, .spec, s, "spec:text.html#TextElement", "-",
      ["text.TextElement#2", "attribute.textLength", "attribute.lengthAdjust"],
      "lengthAdjust=spacingAndGlyphs scales glyphs by textLength/natural."⟩,
    ⟨``length_adjust_codes, .spec, s, "spec:text.html#InterfaceSVGTextContentElement", "-",
      ["text.InterfaceSVGTextContentElement", "text.InterfaceSVGTextElement",
       "text.InterfaceSVGTSpanElement"],
      "LENGTHADJUST_SPACING = 1, LENGTHADJUST_SPACINGANDGLYPHS = 2."⟩ ]

end SvgSkiaLean.Spec.Text.Positioning
