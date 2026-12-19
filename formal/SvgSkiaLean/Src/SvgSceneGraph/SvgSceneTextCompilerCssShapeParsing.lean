import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part24.cs — CSS basic shape parsing

  `TryParseInsetOffsets` and `TryResolveCssCornerRadiusValues` (the CSS one-to-four value
  expansion), `TryParseInsetRoundRadii` (optional `/` between horizontal and vertical radii),
  `AppendInsetShapePath`, `TryParseCircleShape`, `TryParseEllipseShape`,
  `TryResolveCssEllipseRadius` and `TryParsePolygonShape`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeParsing

/-- Inset offsets (top, right, bottom, left) from one to four values. -/
def insetOffsets : List Rat → Option (Rat × Rat × Rat × Rat)
  | [t] => some (t, t, t, t)
  | [t, r] => some (t, r, t, r)
  | [t, r, b] => some (t, r, b, r)
  | [t, r, b, l] => some (t, r, b, l)
  | _ => none

theorem inset_two_values (t r : Rat) : insetOffsets [t, r] = some (t, r, t, r) := rfl

theorem inset_too_many (a b c d e : Rat) : insetOffsets [a, b, c, d, e] = none := rfl

/-- The inset rectangle must keep a positive size. -/
def insetRect (L T R B : Rat) (t r b l : Rat) : Option (Rat × Rat × Rat × Rat) :=
  if L + l < R - r ∧ T + t < B - b then some (L + l, T + t, R - r, B - b) else none

theorem inset_rect_width (L T R B t r b l : Rat) (q : Rat × Rat × Rat × Rat)
    (h : insetRect L T R B t r b l = some q) : q.2.2.1 - q.1 = (R - L) - r - l := by
  unfold insetRect at h
  split at h
  · cases h; grind
  · cases h

/-- Corner radii (top-left, top-right, bottom-right, bottom-left); negatives are rejected. -/
def cornerRadii (vs : List Rat) : Option (Rat × Rat × Rat × Rat) :=
  if vs.any (· < 0) then none else
  match vs with
  | [a] => some (a, a, a, a)
  | [a, b] => some (a, b, a, b)
  | [a, b, c] => some (a, b, c, b)
  | [a, b, c, d] => some (a, b, c, d)
  | _ => none

theorem corner_radii_negative (vs : List Rat) (v : Rat) (hv : v ∈ vs) (h : v < 0) : cornerRadii vs = none := by
  have : vs.any (· < 0) = true := List.any_eq_true.mpr ⟨v, hv, by simp [h]⟩
  simp [cornerRadii, this]

theorem corner_radii_single (a : Rat) (h : 0 ≤ a) : cornerRadii [a] = some (a, a, a, a) := by
  have : ¬ a < 0 := by grind
  simp [cornerRadii, this]

/-- `TryParseInsetRoundRadii`: without a slash both axes use the same arguments. -/
def roundArguments (slash : Option (String × String)) (value : String) : Option (String × String) :=
  match slash with
  | some (h, v) => if h.isEmpty || v.isEmpty then none else some (h, v)
  | none => some (value, value)

theorem round_arguments_same (v : String) : roundArguments none v = some (v, v) := rfl

theorem round_arguments_empty_half (v : String) (h : String) : roundArguments (some (h, "")) v = none := by
  simp [roundArguments]

/-- `AppendInsetShapePath`: commands emitted (a rectangle, or the rounded outline). -/
inductive PathCmd where
  | rect
  | move
  | line
  | cubic
  | close
  deriving DecidableEq

def corner (rx ry : Rat) : PathCmd := if 0 < rx ∧ 0 < ry then .cubic else .line

def insetPath (empty : Bool) (corners : List (Rat × Rat)) : List PathCmd :=
  if empty then [.rect] else .move :: (corners.flatMap fun (rx, ry) => [.line, corner rx ry]) ++ [.close]

theorem inset_path_empty (cs : List (Rat × Rat)) : insetPath true cs = [.rect] := rfl

theorem inset_path_length (cs : List (Rat × Rat)) : (insetPath false cs).length = 2 * cs.length + 2 := by
  simp [insetPath]
  induction cs with
  | nil => rfl
  | cons c cs ih => simp at ih ⊢; omega

/-- `TryParseCircleShape`: the radius keyword defaults to `closest-side`; a positive radius is required. -/
inductive Radius where
  | default
  | closest
  | farthest
  | length (v : Rat)

def circleRadius (r : Radius) (closest farthest : Rat) : Rat :=
  match r with
  | .default => closest
  | .closest => closest
  | .farthest => farthest
  | .length v => v

def circleOk (r : Radius) (c f : Rat) : Bool := decide (0 < circleRadius r c f)

theorem circle_default_closest (c f : Rat) : circleRadius .default c f = circleRadius .closest c f := rfl

theorem circle_zero_length (c f : Rat) : circleOk (.length 0) c f = false := by simp [circleOk, circleRadius]

/-- `TryResolveCssEllipseRadius` (`GetEllipseShapeRadius`): closest side never exceeds farthest. -/
def sideRadius (center near far : Rat) (closest : Bool) : Rat :=
  let n := max (center - near) (near - center)
  let f := max (far - center) (center - far)
  if closest then min n f else max n f

theorem side_closest_le_farthest (c n f : Rat) : sideRadius c n f true ≤ sideRadius c n f false := by
  simp only [sideRadius, ite_true, Bool.false_eq_true, ite_false]
  rw [Rat.min_def, Rat.max_def]; split <;> split <;> grind

/-- `TryParseEllipseShape`: zero tokens use closest sides, one token serves both axes, two are
    per axis; more fail. -/
def ellipseTokens {T : Type} (ts : List T) : Option (Option T × Option T) :=
  match ts with
  | [] => some (none, none)
  | [a] => some (some a, some a)
  | [a, b] => some (some a, some b)
  | _ => none

theorem ellipse_one_token {T : Type} (a : T) : ellipseTokens [a] = some (some a, some a) := rfl

theorem ellipse_three_tokens {T : Type} (a b c : T) : ellipseTokens [a, b, c] = none := rfl

def ellipseWidth (rx : Rat) : Rat := (rx + rx)

theorem ellipse_width (cx rx : Rat) : (cx + rx) - (cx - rx) = ellipseWidth rx := by simp [ellipseWidth]; grind

/-- `TryParsePolygonShape`: optional fill rule, then x/y pairs; at least three points. -/
def polygon (parts : List (Option (Rat × Rat))) (rule : Option Bool) : Option (Bool × List (Rat × Rat)) :=
  match parts.mapM id with
  | some ps => if 3 ≤ ps.length then some (rule.getD false, ps) else none
  | none => none

theorem polygon_two_points (a b : Rat × Rat) (r : Option Bool) : polygon [some a, some b] r = none := by
  simp [polygon]

theorem polygon_bad_pair (ps : List (Option (Rat × Rat))) (r : Option Bool) : polygon (none :: ps) r = none := by
  simp [polygon]

theorem polygon_evenodd (a b c : Rat × Rat) : polygon [some a, some b, some c] (some true) = some (true, [a, b, c]) := by
  simp [polygon]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part24.cs"
  let sh : List String := []
  [ ⟨``inset_two_values, .impl, s, f, "L21-L73", sh, "Two inset values repeat for bottom and left."⟩,
    ⟨``inset_too_many, .impl, s, f, "L21-L73", sh, "More than four inset values are rejected."⟩,
    ⟨``inset_rect_width, .impl, s, f, "L21-L73", sh, "Inset rectangles shrink by the left and right offsets."⟩,
    ⟨``round_arguments_same, .impl, s, f, "L75-L114", sh, "Without a slash both radius axes match."⟩,
    ⟨``round_arguments_empty_half, .impl, s, f, "L75-L114", sh, "An empty half of a slash is rejected."⟩,
    ⟨``corner_radii_negative, .impl, s, f, "L116-L157", sh, "Negative corner radii are rejected."⟩,
    ⟨``corner_radii_single, .impl, s, f, "L116-L157", sh, "One radius applies to all corners."⟩,
    ⟨``inset_path_empty, .impl, s, f, "L296-L380", sh, "Square insets are plain rectangles."⟩,
    ⟨``inset_path_length, .impl, s, f, "L296-L380", sh, "Rounded insets emit a line and a corner per side."⟩,
    ⟨``circle_default_closest, .impl, s, f, "L382-L424", sh, "Circle radius defaults to closest-side."⟩,
    ⟨``circle_zero_length, .impl, s, f, "L382-L424", sh, "Zero radius circles are rejected."⟩,
    ⟨``ellipse_one_token, .impl, s, f, "L437-L489", sh, "One ellipse radius serves both axes."⟩,
    ⟨``ellipse_three_tokens, .impl, s, f, "L437-L489", sh, "Three ellipse radii are rejected."⟩,
    ⟨``ellipse_width, .impl, s, f, "L437-L489", sh, "The ellipse box is twice the radius wide."⟩,
    ⟨``side_closest_le_farthest, .impl, s, f, "L491-L517", sh, "closest-side never exceeds farthest-side."⟩,
    ⟨``polygon_two_points, .impl, s, f, "L528-L575", sh, "Polygons need three points."⟩,
    ⟨``polygon_bad_pair, .impl, s, f, "L528-L575", sh, "A malformed polygon point rejects the shape."⟩,
    ⟨``polygon_evenodd, .impl, s, f, "L528-L575", sh, "evenodd selects the even-odd fill rule."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeParsing
