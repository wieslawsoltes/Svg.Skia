import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.cs — static rendering helpers, properties, selection ranges, lazy picture

  * Static `ToPicture`/`Draw`: a fragment that compiles to no model draws nothing; a path that does
    not open draws nothing.
  * `AnimationTime` is 0 without a controller; `AnimationMinimumRenderInterval` is clamped to ≥ 0.
  * Selection ranges: collapsed iff no characters but a caret; extents are copied (and sorted by
    visual order: line by line, left to right); caret metadata sits after the focus character for
    forward selections and before the start for backward ones.
  * `Picture` is created lazily from the model, at most once per model (racing creators dispose
    their copy; a picture for a replaced model is never installed).
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgModelCore

/-! ## Static helpers -/

def staticDraw (model : Option Nat) : Bool := model.isSome

theorem no_model_no_draw : staticDraw none = false := rfl

def drawPath (opened : Option Nat) (draw : Nat → Bool) : Bool := match opened with | some d => draw d | none => false

theorem unopened_path_no_draw (d : Nat → Bool) : drawPath none d = false := rfl

def toPicture (model : Option Nat) (convert : Nat → Option Nat) : Option Nat := model.bind convert

theorem empty_fragment_no_picture (c : Nat → Option Nat) : toPicture none c = none := rfl

/-! ## Properties -/

def animationTime (clock : Option Int) : Int := clock.getD 0

theorem static_time_zero : animationTime none = 0 := rfl

def clampInterval (v : Int) : Int := if v < 0 then 0 else v

theorem negative_interval_clamped (v : Int) (h : v < 0) : clampInterval v = 0 := by simp [clampInterval, h]
theorem interval_nonnegative (v : Int) : 0 ≤ clampInterval v := by unfold clampInterval; split <;> omega

/-! ## Selection ranges -/

def isCollapsed (start stop : Int) (hasCaret : Bool) : Bool := decide (max 0 (stop - start) = 0) && hasCaret

theorem nonempty_not_collapsed (s e : Int) (c : Bool) (h : s < e) : isCollapsed s e c = false := by
  simp [isCollapsed]; omega

theorem caretless_not_collapsed (s : Int) : isCollapsed s s false = false := by simp [isCollapsed]

/-- `CopySelectionExtents`: an exact copy. -/
def copyExtents {R : Type} (xs : List R) : List R := xs.map id

theorem copy_is_identical {R : Type} (xs : List R) : copyExtents xs = xs := by simp [copyExtents]

/-- `CompareSelectionExtentsInVisualOrder` on (sameLine?, top, left) keys. -/
def visualLess (sameLine : Bool) (top1 left1 top2 left2 : Int) : Bool :=
  if sameLine then left1 < left2 else (top1 < top2 || (top1 = top2 && left1 < left2))

theorem same_line_by_left (t1 t2 l1 l2 : Int) (h : l1 < l2) : visualLess true t1 l1 t2 l2 = true := by
  simp [visualLess, h]

theorem higher_line_first (t1 t2 l1 l2 : Int) (h : t1 < t2) : visualLess false t1 l1 t2 l2 = true := by
  simp [visualLess, h]

/-- `CopySelectionExtentsInVisualOrder`: a sorted permutation (`mergeSort` stands for `Array.Sort`). -/
def sortExtents (le : Int → Int → Bool) (xs : List Int) : List Int := xs.mergeSort le

theorem sorted_extents_same_count (le : Int → Int → Bool) (xs : List Int) : (sortExtents le xs).length = xs.length := by
  simp [sortExtents, List.length_mergeSort]

theorem sorted_extents_permutation (le : Int → Int → Bool) (xs : List Int) : (sortExtents le xs).Perm xs := by
  simp [sortExtents, List.mergeSort_perm]

/-- `AreSameVisualSelectionLine`: vertical overlap of at least half the smaller height. -/
def sameLine (t1 b1 t2 b2 : Int) : Bool :=
  let h1 := if b1 - t1 < 0 then t1 - b1 else b1 - t1
  let h2 := if b2 - t2 < 0 then t2 - b2 else b2 - t2
  decide (0 < min h1 h2) && decide (2 * (min b1 b2 - max t1 t2) ≥ min h1 h2)

theorem disjoint_lines_differ : sameLine 0 10 20 30 = false := by decide
theorem overlapping_lines_same : sameLine 0 10 2 12 = true := by decide

/-- `TryGetCaretMetadata`: where the caret sits. -/
inductive Caret | none | atChar (n : Int) | beforeStart (n : Int) | afterFocus (n : Int)
  deriving DecidableEq, Repr

def caret (count start stop : Int) (backward : Bool) : Caret :=
  if count = 0 ∨ start < 0 ∨ stop < start ∨ stop > count then .none
  else if start = stop then .atChar start
  else if backward then .beforeStart start
  else .afterFocus (stop - 1)

theorem forward_caret_after_focus : caret 10 2 5 false = .afterFocus 4 := by decide
theorem backward_caret_at_start : caret 10 2 5 true = .beforeStart 2 := by decide
theorem empty_text_no_caret (s e : Int) (b : Bool) : caret 0 s e b = .none := by simp [caret]
theorem caret_past_end_none (b : Bool) : caret 3 0 4 b = .none := by cases b <;> decide

/-! ## Lazy picture -/

inductive Pic | cached | none | created | discarded
  deriving DecidableEq, Repr

/-- `Picture.get`. -/
def picture (cached hasModel converted sameModel otherInstalled : Bool) : Pic :=
  if cached then .cached
  else if !hasModel || !converted then .none
  else if !sameModel || otherInstalled then .discarded
  else .created

theorem cached_picture_reused (m c s o : Bool) : picture true m c s o = .cached := rfl
theorem stale_model_picture_discarded (o : Bool) : picture false true true false o = .discarded := rfl
theorem racing_picture_discarded : picture false true true true true = .discarded := rfl
theorem no_model_no_picture (c s o : Bool) : picture false false c s o = .none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.Model.cs"
  [ ⟨``empty_fragment_no_picture, .impl, s, f, "L86-L97", [], "A fragment without a model has no picture."⟩,
    ⟨``no_model_no_draw, .impl, s, f, "L99-L113", [], "A fragment without a model draws nothing."⟩,
    ⟨``unopened_path_no_draw, .impl, s, f, "L115-L122", [], "A path that does not open draws nothing."⟩,
    ⟨``static_time_zero, .impl, s, f, "L180-L180", [], "Static documents report animation time 0."⟩,
    ⟨``negative_interval_clamped, .impl, s, f, "L185-L185", [], "Negative minimum render intervals are clamped."⟩,
    ⟨``interval_nonnegative, .impl, s, f, "L185-L185", [], "The minimum render interval is non-negative."⟩,
    ⟨``nonempty_not_collapsed, .impl, s, f, "L288-L288", [], "Non-empty selections are not collapsed."⟩,
    ⟨``caretless_not_collapsed, .impl, s, f, "L288-L288", [], "Collapsed selections need a caret."⟩,
    ⟨``copy_is_identical, .impl, s, f, "L337-L356", [], "Selection extents are copied exactly."⟩,
    ⟨``sorted_extents_same_count, .impl, s, f, "L358-L378", [], "Visual ordering keeps every extent."⟩,
    ⟨``sorted_extents_permutation, .impl, s, f, "L358-L378", [], "Visual ordering is a permutation."⟩,
    ⟨``same_line_by_left, .impl, s, f, "L380-L389", ["text.RelationshipWithBiDirectionality"], "Extents on one line order left to right."⟩,
    ⟨``higher_line_first, .impl, s, f, "L380-L389", [], "Higher lines come first."⟩,
    ⟨``disjoint_lines_differ, .impl, s, f, "L391-L396", [], "Vertically disjoint extents are on different lines."⟩,
    ⟨``overlapping_lines_same, .impl, s, f, "L391-L396", [], "Mostly overlapping extents share a line."⟩,
    ⟨``forward_caret_after_focus, .impl, s, f, "L425-L460", [], "Forward selections put the caret after the focus character."⟩,
    ⟨``backward_caret_at_start, .impl, s, f, "L425-L460", [], "Backward selections put the caret before the start."⟩,
    ⟨``empty_text_no_caret, .impl, s, f, "L425-L460", [], "Empty text has no caret."⟩,
    ⟨``caret_past_end_none, .impl, s, f, "L425-L460", [], "Ranges past the end have no caret."⟩,
    ⟨``cached_picture_reused, .perf, s, f, "L466-L509", [], "The picture is created once and reused."⟩,
    ⟨``stale_model_picture_discarded, .impl, s, f, "L466-L509", [], "Pictures of replaced models are discarded."⟩,
    ⟨``racing_picture_discarded, .memory, s, f, "L466-L509", [], "A racing duplicate picture is disposed."⟩,
    ⟨``no_model_no_picture, .impl, s, f, "L466-L509", [], "Without a model there is no picture."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgModelCore
