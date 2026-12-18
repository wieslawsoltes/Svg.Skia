import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextPathLayoutPlanner.cs — line plans, stretch plans and outline warping

  `TryCreateLinePlacementPlan` (vertical lines step by the line advance), `TryCreateStretchClusterPlan`
  (glyph scale or spacing gaps reaching the target advance), `TryCreateStretchTextClusterRanges` /
  `TryCreateFallbackStretchTextClusterRanges`, `TryWarpTextOutlinePath` /
  `TryWarpTextOutlinePathOrFallback` and `TryMapTextPoint` (open paths clamp the distance, closed
  paths wrap it).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathPlannerMapping

/-- `TryCreateLinePlacementPlan`: lines and at least two samples; a usable path length. -/
def lineGuard (lines samples : Nat) (pathLength : Rat) (closed : Bool) : Bool :=
  lines > 0 && samples ≥ 2 && (decide (0 < pathLength) || closed)

theorem line_guard_no_lines (s : Nat) (l : Rat) (c : Bool) : lineGuard 0 s l c = false := rfl

def lineVOffset (base lineBase : Rat) (vertical : Bool) (advance : Rat) (i : Nat) : Rat :=
  base + lineBase + (if vertical && advance != 0 then advance * i else 0)

theorem line_v_offset_horizontal (b l a : Rat) (i : Nat) : lineVOffset b l false a i = b + l := by simp [lineVOffset]; grind

/-- `TryCreateStretchClusterPlan`: the spacing gaps add up to the missing advance. -/
def gap (n : Nat) (target natural : Rat) : Rat := (target - natural) / ((n : Rat) - 1)

theorem gaps_reach_target (n : Nat) (t c : Rat) (hn : 1 < n) : c + ((n : Rat) - 1) * gap n t c = t := by
  unfold gap
  have : ((n : Rat) - 1) ≠ 0 := by
    have : (1 : Rat) < n := by exact_mod_cast hn
    grind
  grind

def scaleX (scaleGlyphs : Bool) (adjusted natural : Rat) : Rat := if scaleGlyphs && decide (0 < adjusted) then adjusted / natural else 1

theorem scale_reaches_target (a n : Rat) (ha : 0 < a) (hn : n ≠ 0) : n * scaleX true a n = a := by
  simp [scaleX, ha]; grind

def stretchGuard (clusters : Nat) (natural : Rat) (distribute : Bool) (target : Rat) : Bool :=
  clusters > 0 && decide (0 < natural) && (!distribute || (clusters > 1 && decide (0 < target)))

theorem stretch_gap_single_cluster (n t : Rat) : stretchGuard 1 n true t = false := by simp [stretchGuard]

/-- `TryCreateStretchTextClusterRanges`: sorted distinct starts become contiguous ranges ending at
    the text end. -/
def ranges (starts : List Nat) (len : Nat) : List (Nat × Nat) :=
  match starts with
  | [] => []
  | s :: rest => (s, (rest.head?).getD len) :: ranges rest len

theorem ranges_vector : ranges [0, 2, 3] 5 = [(0, 2), (2, 3), (3, 5)] := rfl

theorem ranges_length (ss : List Nat) (n : Nat) : (ranges ss n).length = ss.length := by
  induction ss with
  | nil => rfl
  | cons s ss ih => simp [ranges, ih]

def clusterInText (start len : Int) : Bool := decide (0 ≤ start) && decide (start < len)

theorem cluster_out_of_text (l : Int) : clusterInText l l = false := by simp [clusterInText]

/-- `TryCreateFallbackStretchTextClusterRanges`: empty text has no ranges. -/
def fallbackRanges (text : String) (elements : List (Nat × Nat)) : Option (List (Nat × Nat)) :=
  if text.isEmpty || elements.isEmpty then none else some elements

theorem fallback_empty_text (e : List (Nat × Nat)) : fallbackRanges "" e = none := rfl

/-- `TryWarpTextOutlinePath`: supported command kinds; a path of only `close` is not drawn. -/
inductive Cmd where
  | move
  | line
  | quad
  | cubic
  | rect
  | roundRect
  | oval
  | circle
  | poly
  | close
  | arc
  deriving DecidableEq

def warp (cs : List Cmd) (mapOk : Bool) : Bool :=
  cs.all (· != .arc) && mapOk && cs.any (· != .close)

theorem warp_rejects_arc (cs : List Cmd) (m : Bool) (h : Cmd.arc ∈ cs) : warp cs m = false := by
  have : cs.all (· != .arc) = false := by
    rw [List.all_eq_false]; exact ⟨.arc, h, by decide⟩
  simp [warp, this]

theorem warp_only_close : warp [.close] true = false := rfl

/-- `TryWarpTextOutlinePathOrFallback`: a renderable bounding box is warped instead. -/
def warpOrFallback (warped renderable rectOk : Bool) : Bool := warped || (renderable && rectOk)

theorem warp_fallback_box : warpOrFallback false true true = true := rfl

/-- `TryMapTextPoint`: distance along the path. -/
def mapDistance (closed : Bool) (len d : Rat) (wrap : Rat → Rat) : Rat :=
  if closed then wrap d else if d < 0 then 0 else if len < d then len else d

theorem map_distance_clamped (len d : Rat) (w : Rat → Rat) (h : 0 ≤ len) :
    0 ≤ mapDistance false len d w ∧ mapDistance false len d w ≤ len := by
  unfold mapDistance; simp only [Bool.false_eq_true, ite_false]
  split
  · exact ⟨Rat.le_refl, h⟩
  · split <;> constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextPathLayoutPlanner"
  let f := "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.cs"
  let tp := ["element.textPath"]
  [ ⟨``line_guard_no_lines, .impl, s, f, "L186-L238", tp, "Without lines there is no placement plan."⟩,
    ⟨``line_v_offset_horizontal, .impl, s, f, "L186-L238", tp, "Horizontal lines keep the base offset."⟩,
    ⟨``gaps_reach_target, .impl, s, f, "L240-L300", ["attribute.textLength"], "Spacing gaps make the run reach its target."⟩,
    ⟨``scale_reaches_target, .impl, s, f, "L240-L300", ["attribute.lengthAdjust"], "Glyph scaling reaches the target."⟩,
    ⟨``stretch_gap_single_cluster, .impl, s, f, "L240-L300", ["attribute.textLength"], "A single cluster cannot distribute gaps."⟩,
    ⟨``ranges_vector, .impl, s, f, "L302-L359", ["text.CharactersAndGlyphs"], "Cluster ranges run to the next start."⟩,
    ⟨``ranges_length, .impl, s, f, "L302-L359", [], "One range per cluster start."⟩,
    ⟨``cluster_out_of_text, .impl, s, f, "L302-L359", [], "Clusters must start inside the text."⟩,
    ⟨``fallback_empty_text, .impl, s, f, "L361-L379", [], "Empty text has no fallback ranges."⟩,
    ⟨``warp_rejects_arc, .impl, s, f, "L381-L504", ["attribute.method"], "Unsupported commands cannot be warped."⟩,
    ⟨``warp_only_close, .impl, s, f, "L381-L504", ["attribute.method"], "A path of only close is not warped."⟩,
    ⟨``warp_fallback_box, .impl, s, f, "L506-L527", ["attribute.method"], "Unwarpable glyphs fall back to their box."⟩,
    ⟨``map_distance_clamped, .impl, s, f, "L529-L562", tp, "Open paths clamp the mapped distance."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathPlannerMapping
