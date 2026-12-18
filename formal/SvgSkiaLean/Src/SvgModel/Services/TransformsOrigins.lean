import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/TransformsService.cs — optional numbers, units, transform-origin, rects

  `GetOptionalNumbers` reads `<number-optional-number>` (one value is used twice). Percentages in
  `objectBoundingBox` units become fractions (SVG 1.1 §7.11). `transform-origin` comes from a
  declaration (`inherit` takes the computed value, `initial`/`unset` none) or the attribute; one
  or two tokens, a lone vertical keyword or a vertical keyword first is swapped into the
  y position, keywords are percentages of the reference box, lengths are offsets from its
  corner; an origin at (0, 0) is no origin. `CalculateRect` resolves pattern/filter/mask
  rectangles in user space or the bounding box; a non-positive size gives no rectangle.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.TransformsOrigins

def lower (s : List Char) : List Char := s.map Char.toLower

/-! ## GetOptionalNumbers (L119-L137) and Normalize (L144-L149) -/

def optionalNumbers {α : Type} (d1 d2 : α) : Option (List α) → α × α
  | some [a] => (a, a)
  | some [a, b] => (a, b)
  | _ => (d1, d2)

theorem optional_numbers_cases {α : Type} (d1 d2 a b c : α) :
    optionalNumbers d1 d2 (some [a]) = (a, a) ∧ optionalNumbers d1 d2 (some [a, b]) = (a, b) ∧
    optionalNumbers d1 d2 (some [a, b, c]) = (d1, d2) ∧ optionalNumbers d1 d2 none = (d1, d2) := ⟨rfl, rfl, rfl, rfl⟩

inductive Unit' where
  | percent (v : Rat)
  | user (v : Rat)
  | other (v : Rat)
  deriving DecidableEq

def normalize (bbox : Bool) : Unit' → Unit'
  | .percent v => if bbox then .user (v / 100) else .percent v
  | u => u

theorem normalize_bbox_percent : normalize true (.percent 50) = .user (1 / 2) := by decide +kernel

theorem normalize_user_space (u : Unit') : normalize false u = u := by cases u <;> rfl

/-! ## Transform origin (L249-L414) -/

/-- Raw origin text: declaration first (`inherit` → computed, `initial`/`unset` → none), else the
    attribute. -/
def rawOrigin (declared computed attr : Option (List Char)) : Option (List Char) :=
  match declared with
  | some d =>
    if lower d == "inherit".toList then computed
    else if lower d == "initial".toList || lower d == "unset".toList then none
    else some d
  | none => attr

theorem raw_origin_initial (c a : Option (List Char)) : rawOrigin (some "initial".toList) c a = none := by
  have h1 : (lower "initial".toList == "inherit".toList) = false := by decide
  have h2 : (lower "initial".toList == "initial".toList || lower "initial".toList == "unset".toList) = true := by decide
  simp only [rawOrigin, h1, h2, ite_true, Bool.false_eq_true, ite_false]

theorem raw_origin_inherit (c a : Option (List Char)) : rawOrigin (some "inherit".toList) c a = c := by
  have h : (lower "inherit".toList == "inherit".toList) = true := by decide
  simp only [rawOrigin, h, ite_true]

theorem raw_origin_attribute (c a : Option (List Char)) : rawOrigin none c a = a := rfl

/-- `IsVerticalOriginKeyword` (L410-L414). -/
def isVertical (t : List Char) : Bool := lower t == "top".toList || lower t == "bottom".toList

theorem vertical_keywords : isVertical "TOP".toList = true ∧ isVertical "left".toList = false := by decide

/-- Token placement: a vertical keyword first (with a non-vertical second) moves to y. -/
def placeTokens : List (List Char) → Option (List Char × List Char)
  | [] => none
  | [x] => if isVertical x then some ("50%".toList, x) else some (x, "50%".toList)
  | x :: y :: _ => if isVertical x && !isVertical y then some (y, x) else some (x, y)

theorem place_tokens_examples :
    placeTokens ["top".toList] = some ("50%".toList, "top".toList) ∧
    placeTokens ["bottom".toList, "left".toList] = some ("left".toList, "bottom".toList) ∧
    placeTokens ["left".toList] = some ("left".toList, "50%".toList) ∧ placeTokens [] = none := by decide

/-- `TryGetTransformOriginKeywordUnit` (L369-L408): keyword percentages per axis. -/
def keywordPercent (t : List Char) (horizontal : Bool) : Option Rat :=
  let t := lower t
  if t == "center".toList then some 50
  else if horizontal then (if t == "left".toList then some 0 else if t == "right".toList then some 100 else none)
  else if t == "top".toList then some 0 else if t == "bottom".toList then some 100 else none

theorem keyword_percent_examples :
    keywordPercent "Right".toList true = some 100 ∧ keywordPercent "right".toList false = none ∧
    keywordPercent "bottom".toList false = some 100 ∧ keywordPercent "center".toList false = some 50 := by decide

/-- `TryResolveTransformOriginComponent` (L328-L367) on the reference-box edge `start` and
    extent `size`: percentages are of the extent, lengths are offsets, both from the edge. -/
def originComponent (start size : Rat) : Unit' → Rat
  | .percent p => start + size * p / 100
  | .user v | .other v => start + v

theorem origin_component_box_relative (s z v : Rat) :
    originComponent s z (.user v) = s + v ∧ originComponent s z (.percent 0) = s := by
  have : (0 : Rat) / 100 = 0 := by decide +kernel
  simp [originComponent, Rat.mul_zero, this, Rat.add_zero]

/-- `ResolveTransformReferenceBox` (L315-L326): box-based `transform-box` values use the
    geometry, `view-box` the viewport; each falls back to the other when empty. -/
def referenceBox {α : Type} (geometryBox : Bool) (geometry viewport : α) (geometryEmpty viewportEmpty : Bool) : α :=
  if geometryBox then (if geometryEmpty then viewport else geometry)
  else if viewportEmpty then geometry else viewport

theorem reference_box_cases {α : Type} (g v : α) :
    referenceBox true g v false false = g ∧ referenceBox false g v false false = v ∧
    referenceBox true g v true false = v ∧ referenceBox false g v false true = g := ⟨rfl, rfl, rfl, rfl⟩

/-- `TryResolveTransformOrigin` (L249-L313): an origin at (0, 0) is reported as none. -/
def originResult (x y : Rat) : Option (Rat × Rat) := if x = 0 ∧ y = 0 then none else some (x, y)

theorem origin_zero_none : originResult 0 0 = none := by simp [originResult]

theorem origin_nonzero (x : Rat) (h : x ≠ 0) (y : Rat) : originResult x y = some (x, y) := by simp [originResult, h]

/-! ## CalculateRect (L506-L559) -/

/-- One axis in bounding-box units: numbers are fractions of the box, percentages already
    resolved against it; both are offset by the box edge (positions only). -/
def bboxCoord (edge size : Rat) (isPercent : Bool) (v : Rat) : Rat := (if isPercent then v else v * size) + edge

def calculateRect (bbox : Bool) (bx by' bw bh : Rat) (x y w h : Rat × Bool) : Option (Rat × Rat × Rat × Rat) :=
  if w.1 ≤ 0 || h.1 ≤ 0 then none
  else if bbox then
    some (bboxCoord bx bw x.2 x.1, bboxCoord by' bh y.2 y.1,
      if w.2 then w.1 else w.1 * bw, if h.2 then h.1 else h.1 * bh)
  else some (x.1, y.1, w.1, h.1)

theorem calculate_rect_nonpositive (b : Bool) (bx by' bw bh : Rat) (x y h : Rat × Bool) :
    calculateRect b bx by' bw bh x y (0, false) h = none := by simp [calculateRect]

theorem calculate_rect_bbox_fraction :
    calculateRect true 10 20 100 50 (1 / 10, false) (0, false) (1 / 2, false) (1, false) = some (20, 20, 50, 50) := by
  decide +kernel

theorem calculate_rect_user_space (bx by' bw bh : Rat) :
    calculateRect false bx by' bw bh (3, false) (4, false) (5, false) (6, false) = some (3, 4, 5, 6) := by
  have h1 : ¬ (5 : Rat) ≤ 0 := by decide +kernel
  have h2 : ¬ (6 : Rat) ≤ 0 := by decide +kernel
  simp [calculateRect, h1, h2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/TransformsService"
  let f := "src/Svg.Model/Services/TransformsService.cs"
  [ ⟨``optional_numbers_cases, .impl, s, f, "L119-L137", ["types.BasicDataTypes"], "One number is used for both values."⟩,
    ⟨``normalize_bbox_percent, .impl, s, f, "L144-L149", ["coords.ObjectBoundingBoxUnits"], "bbox percentages become fractions."⟩,
    ⟨``normalize_user_space, .impl, s, f, "L144-L149", ["coords.ObjectBoundingBoxUnits"], "userSpaceOnUse keeps units."⟩,
    ⟨``raw_origin_initial, .impl, s, f, "L249-L313", ["coords.TransformAttribute"], "initial clears transform-origin."⟩,
    ⟨``raw_origin_inherit, .impl, s, f, "L249-L313", ["coords.TransformAttribute"], "inherit uses the computed origin."⟩,
    ⟨``raw_origin_attribute, .impl, s, f, "L249-L313", ["coords.TransformAttribute"], "Without CSS the attribute is used."⟩,
    ⟨``place_tokens_examples, .impl, s, f, "L249-L313", ["coords.TransformAttribute"], "Vertical keywords move to y."⟩,
    ⟨``origin_zero_none, .impl, s, f, "L249-L313", ["coords.TransformAttribute"], "A zero origin is no origin."⟩,
    ⟨``origin_nonzero, .impl, s, f, "L249-L313", ["coords.TransformAttribute"], "Non-zero origins are kept."⟩,
    ⟨``reference_box_cases, .impl, s, f, "L315-L326", ["coords.TransformAttribute"], "transform-box picks the box."⟩,
    ⟨``origin_component_box_relative, .impl, s, f, "L328-L367", ["coords.TransformAttribute"], "Origins are box-relative."⟩,
    ⟨``keyword_percent_examples, .impl, s, f, "L369-L408", ["coords.TransformAttribute"], "Keywords are per-axis percentages."⟩,
    ⟨``vertical_keywords, .impl, s, f, "L410-L414", ["coords.TransformAttribute"], "top and bottom are vertical."⟩,
    ⟨``calculate_rect_nonpositive, .impl, s, f, "L506-L559", ["coords.ObjectBoundingBoxUnits"], "Non-positive sizes give no rect."⟩,
    ⟨``calculate_rect_bbox_fraction, .impl, s, f, "L506-L559", ["coords.ObjectBoundingBoxUnits"], "bbox numbers are fractions."⟩,
    ⟨``calculate_rect_user_space, .impl, s, f, "L506-L559", ["coords.ObjectBoundingBoxUnits"], "User-space rects are kept."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.TransformsOrigins
