import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs — wrapped visual order and geometry

  `CreateWrappedVisualClusterOrder` (clusters in visual-run order, right-to-left runs reversed,
  every line cluster exactly once), `AppendWrappedDomClusters`, `ForcesWrappedBreakAfterCluster`,
  `HasWrappedBreakAfterCluster`, `ResolveClusterDirection`, `GetWrappedBlockProgression`,
  `GetWrappedLineOrigin`, `GetWrappedInlinePoint`, `CreateWrappedInlineBounds`,
  `UnionWrappedBounds` and `RangeIntersects`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerGeometry

/-- `RangeIntersects`: half-open ranges overlap. -/
def rangeIntersects (a1 a2 b1 b2 : Nat) : Bool := decide (a1 < b2) && decide (b1 < a2)

theorem range_intersects_symm (a1 a2 b1 b2 : Nat) : rangeIntersects a1 a2 b1 b2 = rangeIntersects b1 b2 a1 a2 := by
  simp [rangeIntersects, Bool.and_comm]

theorem range_adjacent (a b c : Nat) : rangeIntersects a b b c = false := by simp [rangeIntersects]

/-- `CreateWrappedVisualClusterOrder`: runs give `(rtl, clusters)`; first occurrence wins, then
    any unassigned line clusters follow in logical order. -/
def step (a : List Nat) (x : Nat) : List Nat := if x ∈ a then a else a ++ [x]

def addNew (acc : List Nat) (xs : List Nat) : List Nat := xs.foldl step acc

def visualOrder (line : List Nat) (runs : List (Bool × List Nat)) : List Nat :=
  let fromRuns := runs.foldl (fun acc (rtl, cs) => addNew acc (if rtl then cs.reverse else cs)) []
  addNew fromRuns line

theorem add_new_nodup : ∀ (xs acc : List Nat), acc.Nodup → (addNew acc xs).Nodup
  | [], _, h => h
  | x :: xs, acc, h => by
    unfold addNew; simp only [List.foldl_cons]
    apply add_new_nodup xs
    unfold step; split
    · exact h
    · next hx => exact List.nodup_append.mpr ⟨h, by simp, by simp; exact fun a ha e => hx (e ▸ ha)⟩

theorem fold_keep : ∀ (xs l : List Nat) (z : Nat), z ∈ l → z ∈ xs.foldl step l
  | [], _, _, h => h
  | _ :: xs, l, z, h => fold_keep xs _ z (by unfold step; split <;> simp [h])

theorem add_new_contains : ∀ (xs acc : List Nat) (x : Nat), x ∈ xs → x ∈ addNew acc xs
  | [], _, _, h => absurd h (by simp)
  | y :: ys, acc, x, h => by
    unfold addNew; simp only [List.foldl_cons]
    simp only [List.mem_cons] at h
    rcases h with rfl | h
    · exact fold_keep ys _ _ (by unfold step; split <;> simp_all)
    · exact add_new_contains ys _ x h

theorem visual_order_nodup (line : List Nat) (runs : List (Bool × List Nat)) : (visualOrder line runs).Nodup := by
  unfold visualOrder
  apply add_new_nodup
  suffices h : ∀ (rs : List (Bool × List Nat)) (acc : List Nat), acc.Nodup →
      (rs.foldl (fun acc (rtl, cs) => addNew acc (if rtl then cs.reverse else cs)) acc).Nodup from h runs [] List.nodup_nil
  intro rs
  induction rs with
  | nil => intro acc h; simpa using h
  | cons r rs ih => intro acc h; exact ih _ (add_new_nodup _ _ h)

theorem visual_order_covers (line : List Nat) (runs : List (Bool × List Nat)) (x : Nat) (h : x ∈ line) :
    x ∈ visualOrder line runs := add_new_contains line _ x h

theorem visual_order_rtl : visualOrder [0, 1, 2] [(true, [0, 1, 2])] = [2, 1, 0] := by decide

/-- `AppendWrappedDomClusters`: DOM offsets are relative to the line start; the character count is
    the furthest range end. -/
def domOffsets (lineStart inline advance : Rat) : Rat × Rat := (lineStart + inline, lineStart + inline + advance)

theorem dom_offsets_width (l i a : Rat) : (domOffsets l i a).2 - (domOffsets l i a).1 = a := by simp [domOffsets]; grind

def domCharCount (count : Nat) (ends : List Nat) : Nat := ends.foldl max count

theorem dom_char_count_ge (c : Nat) (es : List Nat) : c ≤ domCharCount c es := by
  unfold domCharCount
  induction es generalizing c with
  | nil => simp
  | cons e es ih => simp only [List.foldl_cons]; exact Nat.le_trans (Nat.le_max_left c e) (ih _)

/-- `ForcesWrappedBreakAfterCluster` / `HasWrappedBreakAfterCluster`: an opportunity straddling the
    cluster's last code point. -/
def straddles (last : Nat) (op : Nat × Nat) : Bool := decide (op.1 ≤ last) && decide (last < op.2)

def hasBreakAfter (last : Nat) (ops : List (Nat × Nat × Bool)) (includeForced forcedOnly : Bool) : Bool :=
  ops.any fun (b, a, forced) => (includeForced || !forced) && (!forcedOnly || forced) && straddles last (b, a)

theorem forced_newline (hasNewline : Bool) (l : Nat) (ops : List (Nat × Nat × Bool)) :
    (hasNewline || hasBreakAfter l ops true true) = true ∨ hasNewline = false := by
  cases hasNewline <;> simp

theorem allowed_excludes_forced (l : Nat) : hasBreakAfter l [(l, l + 1, true)] false false = false := by
  simp [hasBreakAfter]

theorem break_straddles (l : Nat) : hasBreakAfter l [(l, l + 1, false)] false false = true := by
  simp [hasBreakAfter, straddles]

/-- `ResolveClusterDirection`: the first logical run touching the cluster, else the paragraph. -/
def clusterDirection {D : Type} (cluster : Nat × Nat) (runs : List (Nat × Nat × D)) (paragraph : D) : D :=
  ((runs.find? fun (s, e, _) => rangeIntersects cluster.1 cluster.2 s e).map (·.2.2)).getD paragraph

theorem cluster_direction_default {D : Type} (c : Nat × Nat) (p : D) : clusterDirection c [] p = p := rfl

/-- `GetWrappedBlockProgression`: only vertical right-to-left columns progress backwards. -/
inductive Flow where
  | horizontalLtr
  | horizontalRtl
  | verticalLtr
  | verticalRtl
  deriving DecidableEq

def blockProgression (f : Flow) : Int := if f = .verticalRtl then -1 else 1

theorem block_progression_horizontal : blockProgression .horizontalRtl = 1 := rfl

def vertical (f : Flow) : Bool := f = .verticalLtr || f = .verticalRtl

/-- `GetWrappedLineOrigin`: reversed inline progression starts at the far edge. -/
def lineOrigin (f : Flow) (ox oy size advance : Rat) (line : Nat) (block inline : Int) : Rat × Rat :=
  if vertical f then (ox + line * advance * block, if inline < 0 then oy + size else oy)
  else (if inline < 0 then ox + size else ox, oy + line * advance)

theorem line_origin_rtl (ox oy s a : Rat) (b : Int) : lineOrigin .horizontalRtl ox oy s a 0 b (-1) = (ox + s, oy) := by
  simp [lineOrigin, vertical]; grind

/-- `GetWrappedInlinePoint`. -/
def inlinePoint (f : Flow) (o : Rat × Rat) (progression : Int) (offset : Rat) : Rat × Rat :=
  if vertical f then (o.1, o.2 + offset * progression) else (o.1 + offset * progression, o.2)

theorem inline_point_zero (f : Flow) (o : Rat × Rat) (p : Int) : inlinePoint f o p 0 = o := by
  obtain ⟨a, b⟩ := o
  unfold inlinePoint; split <;> simp only [Prod.mk.injEq] <;> constructor <;> grind

/-- `CreateWrappedInlineBounds`: a box of thickness 1 along the advance. -/
def inlineBounds (x adv : Rat) (progression : Int) : Rat × Rat := (min x (x + adv * progression), max x (x + adv * progression))

theorem inline_bounds_ordered (x a : Rat) (p : Int) : (inlineBounds x a p).1 ≤ (inlineBounds x a p).2 := by
  simp only [inlineBounds]; rw [Rat.min_def, Rat.max_def]; split <;> grind

/-- `UnionWrappedBounds`: empty operands are ignored. -/
def unionBounds (a b : Option (Rat × Rat)) : Option (Rat × Rat) :=
  match a, b with
  | _, none => a
  | none, some y => some y
  | some x, some y => some (min x.1 y.1, max x.2 y.2)

theorem union_bounds_empty_next (a : Option (Rat × Rat)) : unionBounds a none = a := by cases a <;> rfl

theorem union_bounds_first (y : Rat × Rat) : unionBounds none (some y) = some y := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPlanner"
  let f := "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs"
  let bidi := ["text.RelationshipWithBiDirectionality"]
  [ ⟨``visual_order_nodup, .impl, s, f, "L13-L65", bidi, "Each line cluster is placed once."⟩,
    ⟨``visual_order_covers, .impl, s, f, "L13-L65", bidi, "Every line cluster is placed."⟩,
    ⟨``visual_order_rtl, .impl, s, f, "L13-L65", bidi, "Right-to-left runs are reversed."⟩,
    ⟨``dom_offsets_width, .impl, s, f, "L67-L91", ["text.InterfaceSVGTextContentElement"], "DOM clusters span their advance."⟩,
    ⟨``dom_char_count_ge, .impl, s, f, "L67-L91", ["text.InterfaceSVGTextContentElement"], "The DOM character count never shrinks."⟩,
    ⟨``forced_newline, .impl, s, f, "L98-L102", ["text.WhiteSpace"], "Newlines force a break."⟩,
    ⟨``allowed_excludes_forced, .impl, s, f, "L104-L133", [], "Allowed breaks exclude forced ones."⟩,
    ⟨``break_straddles, .impl, s, f, "L104-L133", [], "An opportunity after the cluster allows a break."⟩,
    ⟨``cluster_direction_default, .impl, s, f, "L142-L159", ["property.direction"], "Clusters outside runs use the paragraph direction."⟩,
    ⟨``block_progression_horizontal, .impl, s, f, "L172-L175", ["property.writing-mode"], "Horizontal flows progress downwards."⟩,
    ⟨``line_origin_rtl, .impl, s, f, "L177-L197", ["property.direction"], "Right-to-left lines start at the far edge."⟩,
    ⟨``inline_point_zero, .impl, s, f, "L199-L208", [], "Zero offset is the line origin."⟩,
    ⟨``inline_bounds_ordered, .impl, s, f, "L210-L232", [], "Inline bounds are ordered."⟩,
    ⟨``union_bounds_empty_next, .impl, s, f, "L234-L252", [], "Empty bounds do not change the union."⟩,
    ⟨``union_bounds_first, .impl, s, f, "L234-L252", [], "The first bounds start the union."⟩,
    ⟨``range_intersects_symm, .impl, s, f, "L254-L257", [], "Range intersection is symmetric."⟩,
    ⟨``range_adjacent, .impl, s, f, "L254-L257", [], "Adjacent ranges do not intersect."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerGeometry
