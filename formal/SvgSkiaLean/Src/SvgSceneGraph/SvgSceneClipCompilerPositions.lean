import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneClipCompiler.cs / Part01.cs — CSS positions and inset radii

  * `circle()`/`ellipse()` centres are CSS Values 4 `<position>`s: one value (keyword or length;
    `top`/`bottom` set the vertical axis), two values (keywords in either order), or two
    edge-offset pairs (`right 10px top 5px`); the missing axis defaults to `center`.
  * `inset(… round <border-radius>)`: one to four horizontal radii, optionally `/` and one to four
    vertical radii, expanded like `border-radius` and scaled down together when adjacent radii
    exceed the box (CSS Backgrounds 3 §5.5).
  * `clip-rule` on a clip child wins over the `<clipPath>` element's (the property is inherited).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerPositions

inductive Tok | left | right | top | bottom | center | len (v : Rat)
  deriving DecidableEq

def isHorizontal : Tok → Bool | .left | .right => true | _ => false
def isVertical : Tok → Bool | .top | .bottom => true | _ => false

/-- `TryResolvePositionComponent`: offset along one axis of a box of size `size`. -/
def component (vertical : Bool) (size : Rat) : Tok → Option Rat
  | .center => some (size / 2)
  | .len v => some v
  | t =>
    if (if vertical then isHorizontal t else isVertical t) then none
    else if t = .left ∨ t = .top then some 0 else some size

/-- `TryResolveShapePosition`: centre relative to the box origin. -/
def position (w h : Rat) (ts : List Tok) : Option (Rat × Rat) :=
  match ts with
  | [t] =>
    if isVertical t then (component true h t).map fun y => (w / 2, y)
    else (component false w t).map fun x => (x, h / 2)
  | [a, b] =>
    let (x, y) := if isVertical a || isHorizontal b then (b, a) else (a, b)
    match component false w x, component true h y with
    | some px, some py => some (px, py)
    | _, _ => none
  | [e1, o1, e2, o2] =>
    let (he, ho, ve, vo) := if isVertical e1 then (e2, o2, e1, o1) else (e1, o1, e2, o2)
    match ho, vo with
    | .len dx, .len dy =>
      if isHorizontal he && isVertical ve then
        some (if he = .left then dx else w - dx, if ve = .top then dy else h - dy)
      else none
    | _, _ => none
  | _ => none

theorem center_keyword : position 20 10 [.center] = some (10, 5) := by decide +kernel
theorem top_sets_vertical : position 20 10 [.top] = some (10, 0) := by decide +kernel
theorem keyword_order_free : position 20 10 [.top, .right] = position 20 10 [.right, .top] := by decide +kernel
theorem lengths_in_order (x y : Rat) : position 20 10 [.len x, .len y] = some (x, y) := by
  simp [position, isVertical, isHorizontal, component]
theorem edge_offsets : position 20 10 [.right, .len 5, .top, .len 2] = some (15, 2) := by decide +kernel
theorem edge_offsets_any_order : position 20 10 [.top, .len 2, .right, .len 5] = some (15, 2) := by decide +kernel
theorem axis_mismatch_rejected : position 20 10 [.left, .left] = none := by decide +kernel
theorem three_values_rejected (a b c : Tok) : position 20 10 [a, b, c] = none := rfl

theorem vertical_component_rejects_left (s : Rat) : component true s .left = none := rfl
theorem component_far_edge (s : Rat) : component false s .right = some s := rfl
theorem keyword_classes : isHorizontal .left = true ∧ isHorizontal .top = false ∧ isVertical .bottom = true ∧
    isVertical .center = false := by decide
theorem vertical_keyword_class : isVertical .top = true ∧ isVertical .left = false := by decide

/-! ## Inset radii -/

/-- `TryResolveCornerRadii`: `border-radius` expansion to (top-left, top-right, bottom-right, bottom-left). -/
def expand : List Rat → Option (Rat × Rat × Rat × Rat)
  | [a] => some (a, a, a, a)
  | [a, b] => some (a, b, a, b)
  | [a, b, c] => some (a, b, c, b)
  | [a, b, c, d] => some (a, b, c, d)
  | _ => none

theorem one_radius_all_corners (r : Rat) : expand [r] = some (r, r, r, r) := rfl
theorem two_radii_diagonal (a b : Rat) : expand [a, b] = some (a, b, a, b) := rfl
theorem too_many_radii (a b c d e : Rat) : expand [a, b, c, d, e] = none := rfl

/-- `ReduceRadiusFactor`. -/
def reduce (factor sum avail : Rat) : Rat := if sum > 0 ∧ sum > avail then min factor (avail / sum) else factor

theorem reduce_never_grows (f s a : Rat) : reduce f s a ≤ f := by
  unfold reduce; split
  · rw [Rat.min_def]; split
    · exact Rat.le_refl
    · rename_i h; exact Rat.le_of_lt (Rat.not_le.mp h)
  · exact Rat.le_refl
theorem fitting_radii_unscaled (f s a : Rat) (h : s ≤ a) : reduce f s a = f := by
  unfold reduce; split
  · rename_i hs; exact absurd h (Rat.not_le.mpr hs.2)
  · rfl
theorem oversized_radii_halved : reduce 1 40 20 = 1 / 2 := by decide +kernel

/-- `TryResolveInsetRadii`: horizontal and vertical lists (vertical defaults to horizontal). -/
def insetRadii (horizontal : List Rat) (vertical : Option (List Rat)) : Option ((Rat × Rat × Rat × Rat) × (Rat × Rat × Rat × Rat)) :=
  match expand horizontal, expand (vertical.getD horizontal) with
  | some hx, some vy => some (hx, vy)
  | _, _ => none

theorem slash_optional (rs : List Rat) : insetRadii rs none = insetRadii rs (some rs) := rfl
theorem empty_radii_rejected : insetRadii [] none = none := rfl

/-! ## clip-rule -/

inductive Rule | nonzero | evenodd
  deriving DecidableEq

/-- `TryGetOwnClipRule` / `MaskingService.ToFillRule`. -/
def effectiveRule (own clipPath : Option Rule) (inherited : Rule) : Rule :=
  match own with
  | some r => r
  | none => clipPath.getD inherited

theorem own_rule_wins (c : Option Rule) (i r : Rule) : effectiveRule (some r) c i = r := rfl
theorem clip_path_rule_fallback (r i : Rule) : effectiveRule none (some r) i = r := rfl
theorem inherited_rule_last (i : Rule) : effectiveRule none none i = i := rfl

/-- `ParseExplicitClipRule` (lower-cased, both copies). -/
def parseRule (lowered : String) : Option Rule :=
  if lowered = "nonzero" then some .nonzero else if lowered = "evenodd" then some .evenodd else none

theorem inherit_falls_through : parseRule "inherit" = none := by decide
theorem evenodd_parsed : parseRule "evenodd" = some .evenodd := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneClipCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs"
  let g := "src/Svg.SceneGraph/SvgSceneClipCompiler.cs"
  let m := "src/Svg.Model/Services/MaskingService.cs"
  [ ⟨``center_keyword, .impl, s, f, "L249-L317", ["property.clip-path"], "at center is the box centre (fixed)."⟩,
    ⟨``top_sets_vertical, .impl, s, f, "L249-L317", [], "A single top keyword sets the vertical axis."⟩,
    ⟨``keyword_order_free, .impl, s, f, "L249-L317", [], "Keyword pairs work in either order."⟩,
    ⟨``lengths_in_order, .impl, s, f, "L249-L317", [], "Two lengths are x then y."⟩,
    ⟨``edge_offsets, .impl, s, f, "L249-L317", [], "Edge-offset pairs offset from the named edges."⟩,
    ⟨``edge_offsets_any_order, .impl, s, f, "L249-L317", [], "Edge-offset pairs work in either order."⟩,
    ⟨``axis_mismatch_rejected, .impl, s, f, "L249-L317", [], "Two horizontal keywords are rejected."⟩,
    ⟨``three_values_rejected, .impl, s, f, "L249-L317", [], "Three-value positions are rejected."⟩,
    ⟨``vertical_component_rejects_left, .impl, s, f, "L319-L347", [], "left is not a vertical position."⟩,
    ⟨``component_far_edge, .impl, s, f, "L319-L347", [], "right resolves to the box width."⟩,
    ⟨``keyword_classes, .impl, s, f, "L349-L353", [], "Keywords split into horizontal and vertical."⟩,
    ⟨``vertical_keyword_class, .impl, s, f, "L355-L359", [], "top and bottom are vertical keywords."⟩,
    ⟨``one_radius_all_corners, .impl, s, g, "L619-L641", ["property.clip-path"], "One radius rounds all corners."⟩,
    ⟨``two_radii_diagonal, .impl, s, g, "L619-L641", [], "Two radii alternate diagonally."⟩,
    ⟨``too_many_radii, .impl, s, g, "L619-L641", [], "More than four radii are rejected."⟩,
    ⟨``reduce_never_grows, .impl, s, g, "L643-L649", [], "Radius scaling never enlarges radii."⟩,
    ⟨``fitting_radii_unscaled, .impl, s, g, "L643-L649", [], "Fitting radii are not scaled."⟩,
    ⟨``oversized_radii_halved, .impl, s, g, "L591-L616", [], "Radii twice the box are halved."⟩,
    ⟨``slash_optional, .impl, s, g, "L591-L616", [], "Without / the vertical radii equal the horizontal ones."⟩,
    ⟨``empty_radii_rejected, .impl, s, g, "L591-L616", [], "round needs a radius."⟩,
    ⟨``own_rule_wins, .impl, s, f, "L635-L646", ["property.clip-rule"], "A child's own clip-rule wins."⟩,
    ⟨``clip_path_rule_fallback, .impl, s, m, "L29-L37", ["property.clip-rule"], "The clipPath's clip-rule applies otherwise."⟩,
    ⟨``inherited_rule_last, .impl, s, m, "L29-L37", [], "Then the inherited value applies."⟩,
    ⟨``inherit_falls_through, .impl, s, m, "L46-L54", [], "inherit is not an explicit clip-rule."⟩,
    ⟨``evenodd_parsed, .impl, s, m, "L46-L54", [], "evenodd is parsed."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerPositions
