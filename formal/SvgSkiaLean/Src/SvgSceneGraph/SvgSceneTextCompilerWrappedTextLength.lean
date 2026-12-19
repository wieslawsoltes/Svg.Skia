import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part20.cs — wrapped `inline-size` + `textLength`

  `CreateWrappedTextLengthLineTargets` distributes the specified `textLength` over the wrapped
  lines in proportion to their natural advances (equally when the lines have no natural
  advance; `TextLengthTolerance = 1.5`), the last non-empty line taking the rounding remainder.
  Also `CanUseWrappedInlineSizeTextLengthLayout`, `HasUnsupportedRootWrappedTextLengthPositioning`,
  `ContainsFlattenedAbsolutePositions`, `AllowsInlineSizeWrapping`/`PreservesLineEdgeWhitespace`
  over code points, `CountSourceCodepointRuns`, `GetWrappedTextLengthLineNaturalAdvance` and
  `GetInterCodepointSpacingAdvance`. Natural advances and resolved spacings are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrappedTextLength

theorem rep_sum (n : Nat) (x : Rat) : (List.replicate n x).sum = n * x := by
  induction n with
  | zero => simp
  | succ n ih => simp [List.replicate_succ, ih]; grind

/-- Add `r` to the element at index `i`. -/
def addAt : List Rat → Nat → Rat → List Rat
  | [], _, _ => []
  | x :: xs, 0, r => (x + r) :: xs
  | x :: xs, n + 1, r => x :: addAt xs n r

theorem add_at_sum : ∀ (l : List Rat) (i : Nat) (r : Rat), i < l.length → (addAt l i r).sum = l.sum + r
  | [], _, _, h => by simp at h
  | x :: xs, 0, r, _ => by simp [addAt]; grind
  | x :: xs, n + 1, r, h => by
    simp only [addAt, List.sum_cons]
    rw [add_at_sum xs n r (by simp at h; omega)]; grind

/-- The last index holding a positive value. -/
def lastPos : List Rat → Option Nat
  | [] => none
  | a :: as => match lastPos as with
    | some i => some (i + 1)
    | none => if 0 < a then some 0 else none

theorem last_pos_lt : ∀ (l : List Rat) (i : Nat), lastPos l = some i → i < l.length
  | [], _, h => by simp [lastPos] at h
  | a :: as, i, h => by
    simp only [lastPos] at h
    split at h
    · rename_i j hj; simp only [Option.some.injEq] at h; subst h; simp [last_pos_lt as j hj]
    · split at h <;> simp_all; omega

theorem last_pos_some : ∀ (l : List Rat), (∀ a ∈ l, 0 ≤ a) → 0 < l.sum → ∃ i, lastPos l = some i
  | [], _, h => by simp at h
  | a :: as, hn, h => by
    simp only [lastPos]
    split
    · rename_i j _; exact ⟨j + 1, rfl⟩
    · rename_i hnone
      by_cases ha : 0 < a
      · exact ⟨0, by simp [ha]⟩
      · exfalso
        have hs : 0 < as.sum := by simp at h hn; grind
        obtain ⟨j, hj⟩ := last_pos_some as (fun x hx => hn x (by simp [hx])) hs
        simp_all

/-- `CreateWrappedTextLengthLineTargets` over the natural line advances. -/
def lineTargets (natural : List Rat) (len : Rat) : List Rat :=
  if natural = [] ∨ len ≤ 0 then natural.map (fun _ => 0)
  else
    let nat := natural.map (max 0)
    let total := nat.sum
    if total ≤ 3/2 then List.replicate nat.length (len / nat.length)
    else
      let props := nat.map fun a => if a ≤ 0 then 0 else len * a / total
      match lastPos nat with
      | some i => addAt props i (len - props.sum)
      | none => props

/-- The line targets always add up to the specified `textLength`, so the wrapped paragraph
    honours `textLength` exactly (SVG 1.1 §10.5). -/
theorem line_targets_sum (natural : List Rat) (len : Rat) (hn : natural ≠ []) (hl : 0 < len) :
    (lineTargets natural len).sum = len := by
  unfold lineTargets
  have h1 : ¬ (natural = [] ∨ len ≤ 0) := by grind
  simp only [h1, ite_false]
  split
  · rw [rep_sum]
    have : (natural.map (max 0)).length ≠ 0 := by simp [hn]
    have : ((natural.map (max 0)).length : Rat) ≠ 0 := by exact_mod_cast this
    grind
  · rename_i ht
    have hnn : ∀ a ∈ natural.map (max 0), (0 : Rat) ≤ a := by
      intro a ha; simp only [List.mem_map] at ha; obtain ⟨b, _, rfl⟩ := ha; grind
    obtain ⟨i, hi⟩ := last_pos_some _ hnn (by grind)
    simp only [hi]
    rw [add_at_sum _ _ _ (by have := last_pos_lt _ _ hi; simpa using this)]
    grind

theorem line_targets_vector : lineTargets [10, 30] 80 = [20, 60] ∧ lineTargets [0, 1] 10 = [5, 5] := by
  decide +kernel

/-- `CanUseWrappedInlineSizeTextLengthLayout` (conjunction of the eligibility predicates). -/
structure WrapFeat where
  ownTextLength : Bool
  explicitInlineSize : Bool
  allowsWrapping : Bool
  vertical : Bool
  rtl : Bool
  rotate : Bool
  baselineShift : Bool
  unsupportedPositioning : Bool
  shapeLayout : Bool
  positionedDescendant : Bool
  unsupportedContent : Bool
  overflowMarker : Bool

def canUseWrapped (f : WrapFeat) : Bool :=
  f.ownTextLength && f.explicitInlineSize && f.allowsWrapping && !f.vertical && !f.rtl && !f.rotate &&
  !f.baselineShift && !f.unsupportedPositioning && !f.shapeLayout && !f.positionedDescendant &&
  !f.unsupportedContent && !f.overflowMarker

theorem can_use_wrapped_requires (f : WrapFeat) (h : canUseWrapped f = true) :
    f.ownTextLength = true ∧ f.explicitInlineSize = true ∧ f.vertical = false ∧ f.overflowMarker = false := by
  simp only [canUseWrapped, Bool.and_eq_true, Bool.not_eq_true'] at h
  grind

/-- `HasUnsupportedRootWrappedTextLengthPositioning`: any of `x`, `y`, `dx`, `dy` lists more than
    one value. -/
def unsupportedPositioning (nx ny ndx ndy : Nat) : Bool := nx > 1 || ny > 1 || ndx > 1 || ndy > 1

theorem unsupported_positioning_iff (a b c d : Nat) :
    unsupportedPositioning a b c d = false ↔ a ≤ 1 ∧ b ≤ 1 ∧ c ≤ 1 ∧ d ≤ 1 := by
  simp [unsupportedPositioning, and_assoc]

/-- `ContainsFlattenedAbsolutePositions`. -/
def containsAbsolute (cps : List (Option Rat × Option Rat)) : Bool := cps.any fun c => c.1.isSome || c.2.isSome

theorem contains_absolute_iff (cps : List (Option Rat × Option Rat)) :
    containsAbsolute cps = false ↔ ∀ c ∈ cps, c.1 = none ∧ c.2 = none := by
  simp [containsAbsolute]

/-- `AllowsInlineSizeWrapping` over code points. -/
def allowsWrapping (cps : List Bool) : Bool := cps.all id

theorem allows_wrapping_iff (cps : List Bool) : allowsWrapping cps = true ↔ false ∉ cps := by
  simp only [allowsWrapping, List.all_eq_true, id]
  constructor
  · intro h hf; exact absurd (h false hf) (by decide)
  · intro h x hx; cases x <;> simp_all

/-- `PreservesLineEdgeWhitespace` over code points. -/
def preservesEdge (cps : List Bool) : Bool := cps.any id

theorem preserves_edge_iff (cps : List Bool) : preservesEdge cps = true ↔ true ∈ cps := by
  simp [preservesEdge]

/-- `CountSourceCodepointRuns`. -/
def countSource (idx : List Int) : Nat := (idx.filter (0 ≤ ·)).length

theorem count_source_le (idx : List Int) : countSource idx ≤ idx.length ∧ countSource [-1, 0, 3] = 2 :=
  ⟨by simp [countSource, List.length_filter_le], by decide⟩

/-- `GetInterCodepointSpacingAdvance`: letter-spacing where supported plus word-spacing on white
    space. -/
def interSpacing (supportsLetter isWhitespace : Bool) (letter word : Rat) : Rat :=
  (if supportsLetter then letter else 0) + (if isWhitespace then word else 0)

theorem inter_spacing_cases (l w : Rat) :
    interSpacing false false l w = 0 ∧ interSpacing true false l w = l ∧ interSpacing true true l w = l + w := by
  simp [interSpacing] <;> grind

/-- `GetWrappedTextLengthLineNaturalAdvance` with valid source indexes: natural advances plus the
    spacing after every run but the last. Runs are `(natural, spacing)`. -/
def lineNatural : List (Rat × Rat) → Rat
  | [] => 0
  | [r] => r.1
  | r :: rs => r.1 + r.2 + lineNatural rs

/-- Trailing spacing is excluded: the last run contributes only its natural advance. -/
theorem line_natural_last (rs : List (Rat × Rat)) (r : Rat × Rat) :
    lineNatural (rs ++ [r]) = (rs.map fun x => x.1 + x.2).sum + r.1 := by
  induction rs with
  | nil => simp [lineNatural] <;> grind
  | cons a as ih => cases as with
    | nil => simp [lineNatural] <;> grind
    | cons b bs => simp only [List.cons_append, lineNatural] at *; rw [ih]; simp <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part20.cs"
  [ ⟨``can_use_wrapped_requires, .impl, s, f, "L275-L290", ["attribute.textLength"], "Wrapped textLength layout needs own textLength, explicit inline-size, horizontal text."⟩,
    ⟨``line_targets_sum, .impl, s, f, "L292-L346", ["attribute.textLength", "text.TextLayout"], "Wrapped textLength line targets add up to the specified length."⟩,
    ⟨``line_targets_vector, .impl, s, f, "L292-L346", ["attribute.textLength"], "Line targets are proportional, or equal for lines without advance."⟩,
    ⟨``unsupported_positioning_iff, .impl, s, f, "L348-L354", ["attribute.x", "attribute.dx"], "Root positioning lists of more than one value are unsupported."⟩,
    ⟨``contains_absolute_iff, .impl, s, f, "L356-L367", ["attribute.x", "attribute.y"], "ContainsFlattenedAbsolutePositions detects any absolute x or y."⟩,
    ⟨``allows_wrapping_iff, .impl, s, f, "L369-L380", [], "Wrapping needs every code point's style to allow it."⟩,
    ⟨``preserves_edge_iff, .impl, s, f, "L382-L393", ["text.WhiteSpace"], "Line-edge white space is preserved if any code point preserves it."⟩,
    ⟨``count_source_le, .impl, s, f, "L395-L407", [], "CountSourceCodepointRuns counts the runs with a source index."⟩,
    ⟨``line_natural_last, .impl, s, f, "L409-L436", ["property.letter-spacing"], "Line natural advance has no trailing spacing after the last run."⟩,
    ⟨``inter_spacing_cases, .impl, s, f, "L438-L456", ["property.letter-spacing", "property.word-spacing"], "Inter-codepoint spacing adds letter-spacing and word-spacing on white space."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrappedTextLength
