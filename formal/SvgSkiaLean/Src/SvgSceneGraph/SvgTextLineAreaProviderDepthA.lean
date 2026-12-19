import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLineAreaProvider.cs — quantified laws (resolution)

  Line-area dispatch, horizontal/vertical fragment resolution and inline progression. Shape
  interval queries, interval subtraction and normalisation are parameters, so the laws hold
  for any shapes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaProviderDepthA

/-- `ResolveLineArea`: vertical providers resolve vertical areas, others horizontal ones. -/
def resolveLineArea {A : Type} (vertical : Bool) (resolveV resolveH : Int → Int → A) (block advance : Int) : A :=
  if vertical then resolveV block advance else resolveH block advance

theorem resolve_line_area_dispatch {A : Type} (vertical : Bool) (rv rh : Int → Int → A) (b a : Int) :
    (vertical = true → resolveLineArea vertical rv rh b a = rv b a) ∧
    (vertical = false → resolveLineArea vertical rv rh b a = rh b a) := by
  constructor <;> rintro rfl <;> rfl

/-- `ResolveHorizontalLineArea`: no advance means an empty area at the left edge. -/
def resolveHorizontal {A : Type} (empty : Int → A) (fromIntervals : List (Int × Int) → A)
    (fragments : List (Int × Int)) (left advance : Int) : A :=
  if advance ≤ 0 then empty left else fromIntervals fragments

theorem resolve_horizontal_cases {A : Type} (empty : Int → A) (fi : List (Int × Int) → A)
    (fr : List (Int × Int)) (left advance : Int) :
    (advance ≤ 0 → resolveHorizontal empty fi fr left advance = empty left) ∧
    (0 < advance → resolveHorizontal empty fi fr left advance = fi fr) := by
  constructor
  · intro h; simp [resolveHorizontal, h]
  · intro h; simp [resolveHorizontal, show ¬ advance ≤ 0 by omega]

/-- The shared fragment pipeline: start from the inside shape's intervals (or the whole
    bounds), subtract each exclusion interval clamped to the bounds, then normalise. -/
def fragments (subtract : List (Int × Int) → Int × Int → List (Int × Int))
    (normalize : List (Int × Int) → List (Int × Int)) (lo hi : Int)
    (inside : Option (List (Int × Int))) (excl : List (Int × Int)) : List (Int × Int) :=
  let iv := inside.getD [(lo, hi)]
  if iv = [] then [] else normalize ((excl.map (fun e => (max lo e.1, min hi e.2))).foldl subtract iv)

/-- `ResolveHorizontalLineAreaFragments`: a line band that leaves finite vertical bounds has no
    fragments. -/
def horizontalFragments (subtract : List (Int × Int) → Int × Int → List (Int × Int))
    (normalize : List (Int × Int) → List (Int × Int)) (finite : Bool) (bTop bBottom left right tol : Int)
    (lineTop lineBottom : Int) (inside : Option (List (Int × Int))) (excl : List (Int × Int)) : List (Int × Int) :=
  if finite && (decide (lineTop < bTop - tol) || decide (lineBottom > bBottom + tol)) then []
  else fragments subtract normalize left right inside excl

/-- Lines outside finite bounds or with no inside-shape intervals get no fragments; without
    shapes the line spans the bounds; exclusions are always clamped to the bounds. -/
theorem horizontal_fragments_cases (subtract : List (Int × Int) → Int × Int → List (Int × Int))
    (normalize : List (Int × Int) → List (Int × Int)) (finite : Bool) (bTop bBottom left right tol lt lb : Int)
    (inside : Option (List (Int × Int))) (excl : List (Int × Int)) :
    (finite = true → lt < bTop - tol → horizontalFragments subtract normalize finite bTop bBottom left right tol lt lb inside excl = []) ∧
    (inside = some [] → horizontalFragments subtract normalize finite bTop bBottom left right tol lt lb inside excl = []) ∧
    (finite = false → inside = none → excl = [] →
      horizontalFragments subtract normalize finite bTop bBottom left right tol lt lb inside excl = normalize [(left, right)]) ∧
    (∀ e ∈ excl.map (fun e => (max left e.1, min right e.2)), left ≤ e.1 ∧ e.2 ≤ right) := by
  refine ⟨fun hf ht => by simp [horizontalFragments, hf, ht], fun hi => ?_, fun hf hi he => ?_, ?_⟩
  · unfold horizontalFragments fragments; split <;> simp [hi]
  · subst hf hi he; simp [horizontalFragments, fragments]
  · intro e he
    simp only [List.mem_map] at he
    obtain ⟨x, _, rfl⟩ := he
    omega

/-- `ResolveVerticalLineAreaFragments`: a column that misses finite horizontal bounds has no
    fragments. -/
def verticalFragments (subtract : List (Int × Int) → Int × Int → List (Int × Int))
    (normalize : List (Int × Int) → List (Int × Int)) (finite : Bool) (bLeft bRight top bottom tol : Int)
    (lineLeft lineRight : Int) (inside : Option (List (Int × Int))) (excl : List (Int × Int)) : List (Int × Int) :=
  if finite && (decide (lineRight ≤ bLeft + tol) || decide (lineLeft ≥ bRight - tol)) then []
  else fragments subtract normalize top bottom inside excl

theorem vertical_fragments_cases (subtract : List (Int × Int) → Int × Int → List (Int × Int))
    (normalize : List (Int × Int) → List (Int × Int)) (finite : Bool) (bLeft bRight top bottom tol ll lr : Int)
    (inside : Option (List (Int × Int))) (excl : List (Int × Int)) :
    (finite = true → lr ≤ bLeft + tol → verticalFragments subtract normalize finite bLeft bRight top bottom tol ll lr inside excl = []) ∧
    (finite = true → bRight - tol ≤ ll → verticalFragments subtract normalize finite bLeft bRight top bottom tol ll lr inside excl = []) ∧
    (finite = false → inside = none → excl = [] →
      verticalFragments subtract normalize finite bLeft bRight top bottom tol ll lr inside excl = normalize [(top, bottom)]) := by
  refine ⟨fun hf h => by simp [verticalFragments, hf, h], fun hf h => ?_, fun hf hi he => ?_⟩
  · simp [verticalFragments, hf, show ll ≥ bRight - tol by omega]
  · subst hf hi he; simp [verticalFragments, fragments]

/-- `GetInlineProgression`. -/
def inlineProgression (reversed : Bool) : Int := if reversed then -1 else 1

theorem inline_progression_sign (reversed : Bool) :
    inlineProgression reversed * inlineProgression reversed = 1 ∧ (inlineProgression reversed = -1 ↔ reversed = true) := by
  cases reversed <;> simp [inlineProgression]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLineAreaProvider"
  let f := "src/Svg.SceneGraph/SvgTextLineAreaProvider.cs"
  [ ⟨``resolve_line_area_dispatch, .impl, s, f, "L455-L460", [], "Line areas are resolved vertically or horizontally by the provider's flow."⟩,
    ⟨``resolve_horizontal_cases, .impl, s, f, "L706-L720", [], "Horizontal line areas are empty without advance, else built from fragments."⟩,
    ⟨``horizontal_fragments_cases, .impl, s, f, "L722-L758", [], "Horizontal fragments vanish outside bounds or shapes and clamp exclusions to the bounds."⟩,
    ⟨``vertical_fragments_cases, .impl, s, f, "L783-L818", [], "Vertical fragments vanish for columns outside the bounds; without shapes they span the bounds."⟩,
    ⟨``inline_progression_sign, .impl, s, f, "L865-L868", [], "Inline progression is -1 exactly for reversed inline direction, else 1."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaProviderDepthA
