import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs — gradient and pattern shaders

  `CreateLinearGradient` and `CreateTwoPointConicalGradient` (attributes come from the first
  gradient in the `href` chain that specifies them, with the SVG defaults otherwise; spread methods
  map to tile modes; objectBoundingBox maps the unit square onto the bounds; a zero radius paints
  the last stop colour), `CreatePatternShader` (patterns already being expanded are refused),
  `CreateVisibleOverflowPatternPicture`, `CountIntersectingRepeats`, `IsRepeatSearchTooLarge`,
  `Intersects`, `HasPositiveArea`, `IsFinite`, `PushActivePattern` and `ActivePatternScope.Dispose`
  (the active-pattern set is restored).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingShaders

/-- The first server in the chain that specifies an attribute, else the default. -/
def firstDefined {α : Type} (chain : List (Option α)) (d : α) : α := (chain.findSome? id).getD d

theorem first_defined_skips {α : Type} (v d : α) (rest : List (Option α)) : firstDefined (none :: some v :: rest) d = v := by
  simp [firstDefined]

/-- Linear gradient defaults: `x1 = y1 = y2 = 0%`, `x2 = 100%`. -/
def linearDefaults (x1 y1 x2 y2 : List (Option Rat)) : Rat × Rat × Rat × Rat :=
  (firstDefined x1 0, firstDefined y1 0, firstDefined x2 100, firstDefined y2 0)

theorem linear_defaults_empty : linearDefaults [] [] [] [] = (0, 0, 100, 0) := rfl

/-- Spread method to tile mode. -/
inductive Spread where
  | pad
  | reflect
  | repeat
  deriving DecidableEq

inductive Tile where
  | clamp
  | mirror
  | repeat
  deriving DecidableEq

def tileMode : Spread → Tile
  | .reflect => .mirror
  | .repeat => .repeat
  | .pad => .clamp

theorem tile_mode_default : tileMode (firstDefined [] .pad) = .clamp := rfl

/-- objectBoundingBox: the unit square maps onto the bounds. -/
def bbox (l t w h : Rat) (p : Rat × Rat) : Rat × Rat := (w * p.1 + l, h * p.2 + t)

theorem bbox_far_corner (l t w h : Rat) : bbox l t w h (1, 1) = (w + l, h + t) := by simp [bbox]

/-- `CreateLinearGradient`: non-finite coordinates or missing stops give no shader; one stop gives
    a solid colour. -/
inductive Shader where
  | none
  | color
  | gradient
  deriving DecidableEq

def linearShader (finite : Bool) (stops : Nat) : Shader :=
  if !finite || stops = 0 then .none else if stops = 1 then .color else .gradient

theorem linear_single_stop : linearShader true 1 = .color := rfl

theorem linear_non_finite (n : Nat) : linearShader false n = .none := rfl

/-- `CreateTwoPointConicalGradient`: defaults, negative and zero radius. -/
def radialDefaults (cx cy r fx fy fr : List (Option Rat)) : Rat × Rat × Rat × Rat × Rat × Rat :=
  let c1 := firstDefined cx 50
  let c2 := firstDefined cy 50
  (c1, c2, firstDefined r 50, firstDefined fx c1, firstDefined fy c2, firstDefined fr 0)

theorem radial_focal_defaults_to_center (cx cy : Rat) :
    radialDefaults [some cx] [some cy] [] [] [] [] = (cx, cy, 50, cx, cy, 0) := rfl

inductive Radial where
  | none
  | lastStop
  | radial
  | conical
  deriving DecidableEq

def radialShader (radius : Rat) (stops : Nat) (focalAtCenter : Bool) (fr : Rat) : Radial :=
  if radius < 0 || stops = 0 then .none
  else if radius = 0 then .lastStop
  else if focalAtCenter && fr = 0 then .radial else .conical

theorem radial_zero_radius (n : Nat) (f : Bool) (fr : Rat) (h : 0 < n) : radialShader 0 n f fr = .lastStop := by
  simp [radialShader]; omega

theorem radial_negative (n : Nat) (f : Bool) (fr : Rat) : radialShader (-1) n f fr = .none := by
  have : (-1 : Rat) < 0 := by decide +kernel
  simp [radialShader, this]

theorem radial_plain (n : Nat) (h : 0 < n) : radialShader 1 n true 0 = .radial := by
  simp [radialShader]; constructor <;> first | omega | decide +kernel

/-- `CreatePatternShader`: patterns being expanded are refused (no recursion). -/
def patternShader (active : List Nat) (pattern content : Nat) (compiled : Bool) : Bool :=
  !(active.contains pattern) && !(active.contains content) && compiled

theorem pattern_recursion (a : List Nat) (p c : Nat) (b : Bool) (h : p ∈ a) : patternShader a p c b = false := by
  simp [patternShader, h]

/-- `Intersects`: strict overlap on both axes (intervals per axis). -/
def intersects (a b : Rat × Rat) : Bool := decide (a.1 < b.2) && decide (b.1 < a.2)

theorem intersects_symm (a b : Rat × Rat) : intersects a b = intersects b a := by
  simp [intersects, Bool.and_comm]

theorem touching_not_intersecting (x y z : Rat) : intersects (x, y) (y, z) = false := by simp [intersects]

/-- `HasPositiveArea` / `IsFinite`. -/
def positiveArea (w h : Rat) : Bool := decide (0 < w) && decide (0 < h)

theorem positive_area_flat (w : Rat) : positiveArea w 0 = false := by simp [positiveArea]

def isFinite (v : Option Rat) : Bool := v.isSome

theorem is_finite_nan : isFinite none = false := rfl

/-- `IsRepeatSearchTooLarge`: more than 256 grid cells, or an empty grid. -/
def tooLarge (minX maxX minY maxY : Int) : Bool :=
  let w := maxX - minX + 1
  let h := maxY - minY + 1
  decide (w ≤ 0) || decide (h ≤ 0) || decide (256 < w * h)

theorem too_large_vectors : tooLarge 0 15 0 15 = false ∧ tooLarge 0 16 0 15 = true ∧ tooLarge 1 0 0 0 = true := by decide

/-- `CountIntersectingRepeats`: at most one per grid cell. -/
def countRepeats (cells : List Bool) : Nat := (cells.filter id).length

theorem count_repeats_le (cs : List Bool) : countRepeats cs ≤ cs.length := by
  simp [countRepeats, List.length_filter_le]

/-- `CreateVisibleOverflowPatternPicture`: the original picture is kept when there is nothing to
    add or too much to copy. -/
def overflowPicture (tileOk sourceOk tooBig : Bool) (count : Nat) (singleSelf : Bool) : Bool :=
  tileOk && sourceOk && !tooBig && count ≠ 0 && !(count = 1 && singleSelf) && count ≤ 256

theorem overflow_single_self : overflowPicture true true false 1 true = false := rfl

theorem overflow_too_many : overflowPicture true true false 257 false = false := rfl

/-- `PushActivePattern` / `ActivePatternScope.Dispose`: the active set is restored. -/
def push (s : Nat → Bool) (p c : Nat) : (Nat → Bool) × Bool × Bool :=
  (fun x => x == p || x == c || s x, !s p, p != c && !(c == p || s c))

def dispose (s : Nat → Bool) (p c : Nat) (addedP addedC : Bool) : Nat → Bool :=
  fun x => if addedP && x == p then false else if addedC && x == c then false else s x

theorem push_marks_active (s : Nat → Bool) (p c : Nat) : (push s p c).1 p = true ∧ (push s p c).1 c = true := by
  simp [push]

theorem dispose_restores (s : Nat → Bool) (p c x : Nat) :
    dispose (push s p c).1 p c (push s p c).2.1 (push s p c).2.2 x = s x := by
  simp only [push, dispose]
  by_cases hx : x = p
  · subst hx
    by_cases h : s x = true
    · by_cases hc : x = c
      · subst hc; simp [h]
      · have : (c == x) = false := by simp; exact fun e => hc e.symm
        simp [h, hc, this]
    · simp at h; simp [h]
  · by_cases hc : x = c
    · subst hc
      by_cases h : s x = true
      · simp [h, hx]
      · simp at h; simp [h, hx]; exact fun e => hx e.symm
    · simp [hx, hc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  let f := "src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs"
  let lg := ["pservers.LinearGradients"]
  let rg := ["pservers.RadialGradients"]
  let pt := ["pservers.Patterns"]
  [ ⟨``linear_defaults_empty, .impl, s, f, "L14-L156", lg, "Linear gradients default to 0% 0% 100% 0%."⟩,
    ⟨``first_defined_skips, .impl, s, f, "L14-L156", ["attribute.xlink:href"], "Attributes come from the first gradient that sets them."⟩,
    ⟨``tile_mode_default, .impl, s, f, "L14-L156", ["attribute.spreadMethod"], "The default spread method pads."⟩,
    ⟨``bbox_far_corner, .impl, s, f, "L14-L156", ["attribute.gradientUnits"], "objectBoundingBox maps (1,1) to the far corner."⟩,
    ⟨``linear_single_stop, .impl, s, f, "L14-L156", ["pservers.GradientStops"], "One stop paints a solid colour."⟩,
    ⟨``linear_non_finite, .impl, s, f, "L14-L156", lg, "Non-finite vectors give no shader."⟩,
    ⟨``radial_focal_defaults_to_center, .impl, s, f, "L158-L327", rg, "The focal point defaults to the centre."⟩,
    ⟨``radial_zero_radius, .impl, s, f, "L158-L327", rg, "r = 0 paints the last stop colour."⟩,
    ⟨``radial_negative, .impl, s, f, "L158-L327", rg, "Negative radii give no shader."⟩,
    ⟨``radial_plain, .impl, s, f, "L158-L327", rg, "A centred focal point gives a plain radial gradient."⟩,
    ⟨``pattern_recursion, .impl, s, f, "L329-L381", pt, "Patterns cannot paint themselves."⟩,
    ⟨``overflow_single_self, .impl, s, f, "L383-L437", pt, "A tile that only overlaps itself is kept."⟩,
    ⟨``overflow_too_many, .impl, s, f, "L383-L437", pt, "Too many overflow copies keep the original tile."⟩,
    ⟨``count_repeats_le, .impl, s, f, "L439-L464", pt, "At most one copy per grid cell."⟩,
    ⟨``too_large_vectors, .impl, s, f, "L472-L479", pt, "Grids beyond 256 cells are too large."⟩,
    ⟨``intersects_symm, .impl, s, f, "L484-L485", [], "Rectangle intersection is symmetric."⟩,
    ⟨``touching_not_intersecting, .impl, s, f, "L484-L485", [], "Touching rectangles do not intersect."⟩,
    ⟨``positive_area_flat, .impl, s, f, "L490-L491", [], "Flat rectangles have no area."⟩,
    ⟨``is_finite_nan, .impl, s, f, "L493-L494", [], "NaN is not finite."⟩,
    ⟨``push_marks_active, .impl, s, f, "L496-L502", pt, "Pushed patterns are active."⟩,
    ⟨``dispose_restores, .impl, s, f, "L523-L544", pt, "Disposing restores the active pattern set."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingShaders
