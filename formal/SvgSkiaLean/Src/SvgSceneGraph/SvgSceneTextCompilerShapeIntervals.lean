import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `shape-inside` line intervals and option records

  `InlineSizeTextShape.EffectiveBounds` (inset by padding − margin, empty when inverted),
  `ResolveHorizontalIntervals` / `ResolveVerticalIntervals` (scan-line crossings at the line
  centre, filled by the even-odd or non-zero rule) and their local `AddInterval` (inset, clamped
  to the shape bounds, wider than `TextLengthTolerance = 1.5`), `ToTextLineShape`,
  `InlineSizeTextArea.ToInlineSizeLineArea`, `ToTextLineShapes`, `ToTextLineAreaFlow`, and
  `InlineSizeLineBreakOptions.AllowsCharacterBreaks`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeIntervals

/-- `AllowsCharacterBreaks`. -/
def allowsCharacterBreaks (overflowAnywhere breakAll lineAnywhere : Bool) : Bool := overflowAnywhere || breakAll || lineAnywhere

theorem character_breaks_keep_all : allowsCharacterBreaks false false false = false ∧ allowsCharacterBreaks false true false = true :=
  ⟨rfl, rfl⟩

/-- `EffectiveBounds` on one axis: `[lo + inset, hi − inset]` or empty. -/
def effective (lo hi inset : Rat) : Option (Rat × Rat) :=
  if lo + inset < hi - inset then some (lo + inset, hi - inset) else none

theorem effective_inside (lo hi i : Rat) (h : 0 ≤ i) (a b : Rat) (e : effective lo hi i = some (a, b)) :
    lo ≤ a ∧ b ≤ hi ∧ a < b := by
  unfold effective at e; split at e
  · simp only [Option.some.injEq, Prod.mk.injEq] at e; obtain ⟨rfl, rfl⟩ := e; refine ⟨?_, ?_, ?_⟩ <;> grind
  · simp at e

/-- `AddInterval`: inset, clamp to the bounds, keep only intervals wider than 1.5. -/
def addInterval (lo hi inset a b : Rat) : Option (Rat × Rat) :=
  let l := max lo (min a b + inset)
  let r := min hi (max a b - inset)
  if l + 3/2 < r then some (l, r) else none

theorem add_interval_inside (lo hi i a b l r : Rat) (h : addInterval lo hi i a b = some (l, r)) :
    lo ≤ l ∧ r ≤ hi ∧ l + 3/2 < r := by
  unfold addInterval at h; dsimp only at h; split at h
  · simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨rfl, rfl⟩ := h; refine ⟨?_, ?_, ?_⟩ <;> grind
  · simp at h

/-- The interval is independent of the crossing order. -/
theorem add_interval_symm (lo hi i a b : Rat) : addInterval lo hi i a b = addInterval lo hi i b a := by
  simp only [addInterval]
  have h1 : min a b = min b a := by grind
  have h2 : max a b = max b a := by grind
  rw [h1, h2]

theorem add_interval_vertical (lo hi : Rat) : addInterval lo hi 0 (lo + 1) (lo + 2) = none := by
  simp [addInterval]; intro; grind

/-- The even-odd fill: crossings are paired in order. -/
def evenOdd : List Rat → List (Rat × Rat)
  | a :: b :: rest => (a, b) :: evenOdd rest
  | _ => []

theorem even_odd_count (cs : List Rat) : (evenOdd cs).length = cs.length / 2 := by
  induction cs using evenOdd.induct with
  | case1 a b rest ih => simp [evenOdd, ih]; omega
  | case2 l h => cases l with
    | nil => rfl
    | cons a t => cases t with
      | nil => simp [evenOdd]
      | cons b r => exact absurd rfl (h a b r)

/-- The non-zero fill: an interval opens when the winding leaves 0 and closes when it returns. -/
def nonZero : Int → Option Rat → List (Rat × Int) → List (Rat × Rat)
  | _, _, [] => []
  | w, start, (x, d) :: rest =>
    let w' := w + d
    if w = 0 ∧ w' ≠ 0 then nonZero w' (some x) rest
    else if w ≠ 0 ∧ w' = 0 then
      (match start with | some s => [(s, x)] | none => []) ++ nonZero w' none rest
    else nonZero w' start rest

/-- Nested same-direction contours give one interval under the non-zero rule, two under even-odd. -/
theorem fill_rules_differ : nonZero 0 none [(0, 1), (2, 1), (8, -1), (10, -1)] = [(0, 10)] ∧
    evenOdd [0, 2, 8, 10] = [(0, 2), (8, 10)] := by decide

/-- `ResolveHorizontalIntervals` / `ResolveVerticalIntervals`: no intervals when the line misses
    the shape; the whole bounds when there is no outline. -/
def intervals (lo hi lineA lineB : Rat) (samples : Nat) (fill : List (Rat × Rat)) : List (Rat × Rat) :=
  if hi ≤ lo ∨ lineB ≤ lo ∨ hi ≤ lineA then [] else if samples < 2 then [(lo, hi)] else fill

theorem horizontal_line_miss (lo hi a b : Rat) (n : Nat) (f : List (Rat × Rat)) (h : b ≤ lo) : intervals lo hi a b n f = [] := by
  simp [intervals, h]

theorem vertical_no_outline (lo hi a b : Rat) (f : List (Rat × Rat)) (h1 : lo < hi) (h2 : lo < b) (h3 : a < hi) :
    intervals lo hi a b 1 f = [(lo, hi)] := by
  have : ¬ (hi ≤ lo ∨ b ≤ lo ∨ hi ≤ a) := by grind
  simp [intervals, this]

/-- `ToTextLineShape` / `ToTextLineShapes` / `ToInlineSizeLineArea`: element-wise copies. -/
def copyAll {S : Type} (xs : List S) : List S := xs.map id

theorem to_text_line_shape_copy {S : Type} (xs : List S) : (copyAll xs).length = xs.length := by simp [copyAll]

theorem to_text_line_shapes_empty {S : Type} : copyAll ([] : List S) = [] := rfl

theorem to_inline_line_area_same {S : Type} (xs : List S) : copyAll xs = xs := List.map_id xs

/-- `ToTextLineAreaFlow`. -/
inductive Flow | hLtr | hRtl | vRl | vLr
  deriving DecidableEq, Repr

def toAreaFlow : Flow → Nat | .hLtr => 0 | .hRtl => 1 | .vRl => 2 | .vLr => 3

theorem to_area_flow_injective (a b : Flow) (h : toAreaFlow a = toAreaFlow b) : a = b := by
  cases a <;> cases b <;> simp_all [toAreaFlow]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.cs"
  [ ⟨``character_breaks_keep_all, .impl, s, f, "L100-L100", [], "Character breaks need overflow-wrap/word-break/line-break anywhere."⟩,
    ⟨``effective_inside, .impl, s, f, "L145-L156", [], "Effective shape bounds lie inside the shape bounds."⟩,
    ⟨``fill_rules_differ, .impl, s, f, "L159-L250", ["property.fill-rule"], "Shape intervals follow the non-zero or even-odd fill rule."⟩,
    ⟨``add_interval_inside, .impl, s, f, "L239-L247", [], "Horizontal intervals are clamped to the bounds and wider than 1.5."⟩,
    ⟨``horizontal_line_miss, .impl, s, f, "L159-L250", [], "Lines outside the shape get no intervals."⟩,
    ⟨``vertical_no_outline, .impl, s, f, "L252-L343", [], "Without an outline the whole bounds is one interval."⟩,
    ⟨``add_interval_symm, .impl, s, f, "L332-L340", [], "Vertical intervals do not depend on crossing order."⟩,
    ⟨``to_text_line_shape_copy, .impl, s, f, "L345-L360", [], "ToTextLineShape copies every sample."⟩,
    ⟨``to_inline_line_area_same, .impl, s, f, "L446-L457", [], "Line area fragments are copied."⟩,
    ⟨``to_text_line_shapes_empty, .impl, s, f, "L459-L473", [], "No shapes convert to no line shapes."⟩,
    ⟨``to_area_flow_injective, .impl, s, f, "L475-L484", ["property.writing-mode"], "ToTextLineAreaFlow keeps the flows apart."⟩,
    ⟨``even_odd_count, .impl, s, f, "L159-L250", ["property.fill-rule"], "Even-odd intervals pair the crossings."⟩,
    ⟨``add_interval_vertical, .impl, s, f, "L332-L340", [], "Intervals of 1.5 or less are dropped."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeIntervals
