import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs — text path sampling and lookup

  `BuildPathSamples` with its local `AppendSample`, `AppendEllipseSamples`,
  `AppendRoundRectSamples` and `AppendCorner`; the two `TryGetPathPointAndTangent` lookups
  (linear interpolation within the sampled segment, clamping at the ends);
  `TryCreateTextPathGeometryCacheKey` (inline path data wins over a reference) and
  `TryGetCachedTextPathGeometry`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSamples

/-- Cumulative sample distances along a figure: each appended sample adds its segment length. -/
def cumulative : Rat → List Rat → List Rat
  | d, [] => [d]
  | d, s :: ss => d :: cumulative (d + s) ss

theorem cumulative_monotone (ss : List Rat) (h : ∀ s ∈ ss, 0 ≤ s) :
    ∀ d x : Rat, x ∈ cumulative d ss → d ≤ x := by
  induction ss with
  | nil => intro d x hx; simp [cumulative] at hx; grind
  | cons s ss ih =>
    intro d x hx
    simp only [cumulative, List.mem_cons] at hx
    have hs : 0 ≤ s := h s (by simp)
    rcases hx with hx | hx
    · grind
    · have := ih (fun t ht => h t (by simp [ht])) (d + s) x hx; grind

theorem cumulative_last (ss : List Rat) : ∀ d : Rat, (cumulative d ss).getLast? = some (d + ss.sum) := by
  induction ss with
  | nil => intro d; simp [cumulative]; grind
  | cons s ss ih => intro d; simp only [cumulative, List.getLast?_cons, ih, Option.getD_some, List.sum_cons]; grind

/-- `AppendSample`: the first sample of a figure does not move the distance. -/
def appendDistance (hasCurrent : Bool) (total segment : Rat) : Rat := if hasCurrent then total + segment else total

theorem append_first_keeps_distance (t s : Rat) : appendDistance false t s = t := rfl

/-- `AppendEllipseSamples`: degenerate radii add nothing; otherwise a move plus one sample per step. -/
def ellipseSamples (rx ry : Rat) (steps : Nat) : Nat := if rx ≤ 0 ∨ ry ≤ 0 then 0 else steps + 1

theorem ellipse_degenerate (ry : Rat) (n : Nat) : ellipseSamples 0 ry n = 0 := by simp [ellipseSamples]

/-- `AppendRoundRectSamples`: radii are clamped to half the size; square corners use five samples. -/
def clampRadius (r size : Rat) : Rat := min (max r (-r)) (size / 2)

theorem clamp_radius_half (r w : Rat) : clampRadius r w ≤ w / 2 := by
  unfold clampRadius; rw [Rat.min_def]; split <;> grind

def roundRectSamples (w h rx ry : Rat) (arcSteps : Nat) : Nat :=
  if w ≤ 0 ∨ h ≤ 0 then 0
  else if clampRadius rx w ≤ 0 ∨ clampRadius ry h ≤ 0 then 5
  else 4 * (arcSteps + 1) + 2

theorem round_rect_square (w h ry : Rat) (n : Nat) (hw : 0 < w) (hh : 0 < h) : roundRectSamples w h 0 ry n = 5 := by
  have : clampRadius 0 w ≤ 0 := by simp [clampRadius]; grind
  simp [roundRectSamples, this]; grind

/-- `AppendCorner`: the last arc sample lands at `start + sweep`. -/
def cornerAngle (start sweep : Rat) (step steps : Nat) : Rat := start + sweep * step / steps

theorem corner_last_angle (a s : Rat) (n : Nat) (h : 0 < n) : cornerAngle a s n n = a + s := by
  unfold cornerAngle
  have : (n : Rat) ≠ 0 := by exact_mod_cast (Nat.pos_iff_ne_zero.mp h)
  grind

/-- Interpolation inside a sampled segment (`TryGetPathPointAndTangent`). -/
def lerp (prevD curD prevX curX d : Rat) : Rat := prevX + (curX - prevX) * ((d - prevD) / (curD - prevD))

theorem lerp_at_end (pd cd px cx : Rat) (h : pd ≠ cd) : lerp pd cd px cx cd = cx := by
  unfold lerp
  have : cd - pd ≠ 0 := by grind
  grind

theorem lerp_at_start (pd cd px cx : Rat) : lerp pd cd px cx pd = px := by simp [lerp]; grind

/-- The preferred-segment overload clamps at both ends of the path. -/
def locate (firstX lastX lastD : Rat) (inner : Rat → Rat) (d : Rat) : Rat :=
  if d ≤ 0 then firstX else if lastD ≤ d then lastX else inner d

theorem locate_past_end (fx lx ld : Rat) (f : Rat → Rat) (d : Rat) (h0 : 0 < d) (h : ld ≤ d) :
    locate fx lx ld f d = lx := by
  have : ¬ d ≤ 0 := by grind
  simp [locate, this, h]

theorem locate_before_start (fx lx ld : Rat) (f : Rat → Rat) (d : Rat) (h : d ≤ 0) : locate fx lx ld f d = fx := by
  simp [locate, h]

/-- `TryGetPathPointAndTangent` without samples fails. -/
def lookupOk (count : Nat) : Bool := count > 0

theorem lookup_empty : lookupOk 0 = false := rfl

/-- `TryCreateTextPathGeometryCacheKey`: inline path data is keyed directly, otherwise the
    referenced element must resolve. -/
inductive Source where
  | inline
  | referenced
  deriving DecidableEq

def cacheKeySource (hasInline : Bool) (resolved : Bool) : Option Source :=
  if hasInline then some .inline else if resolved then some .referenced else none

theorem cache_key_inline_first (r : Bool) : cacheKeySource true r = some .inline := rfl

theorem cache_key_unresolved : cacheKeySource false false = none := rfl

/-- `TryGetCachedTextPathGeometry`: a lookup in the geometry cache. -/
def cached {K V : Type} [BEq K] (cache : List (K × V)) (k : K) : Option V := cache.lookup k

theorem cached_hit {K V : Type} [BEq K] [LawfulBEq K] (rest : List (K × V)) (k : K) (v : V) :
    cached ((k, v) :: rest) k = some v := by simp [cached, List.lookup]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs"
  let tp := ["element.textPath"]
  [ ⟨``cumulative_monotone, .impl, s, f, "L21-L232", tp, "Path sample distances never decrease."⟩,
    ⟨``cumulative_last, .impl, s, f, "L21-L232", tp, "The last sample distance is the total length."⟩,
    ⟨``append_first_keeps_distance, .impl, s, f, "L35-L49", [], "The first sample of a figure keeps the distance."⟩,
    ⟨``ellipse_degenerate, .impl, s, f, "L66-L87", [], "Degenerate ellipses add no samples."⟩,
    ⟨``clamp_radius_half, .impl, s, f, "L89-L131", ["element.rect"], "Rounded rectangle radii are at most half the size."⟩,
    ⟨``round_rect_square, .impl, s, f, "L89-L131", ["element.rect"], "Square corners use five samples."⟩,
    ⟨``corner_last_angle, .impl, s, f, "L110-L119", [], "Corner arcs end at start plus sweep."⟩,
    ⟨``lerp_at_end, .impl, s, f, "L234-L295", tp, "Interpolation reaches the segment end point."⟩,
    ⟨``lerp_at_start, .impl, s, f, "L234-L295", tp, "Interpolation starts at the segment start point."⟩,
    ⟨``lookup_empty, .impl, s, f, "L234-L295", tp, "Empty sample lists have no point."⟩,
    ⟨``locate_past_end, .impl, s, f, "L297-L354", tp, "Distances past the end use the last sample."⟩,
    ⟨``locate_before_start, .impl, s, f, "L297-L354", tp, "Distances before the start use the first sample."⟩,
    ⟨``cache_key_inline_first, .impl, s, f, "L433-L485", tp, "Inline path data is keyed before references."⟩,
    ⟨``cache_key_unresolved, .impl, s, f, "L433-L485", tp, "Unresolved references produce no key."⟩,
    ⟨``cached_hit, .impl, s, f, "L579-L609", [], "Cached geometry is returned on a hit."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSamples
