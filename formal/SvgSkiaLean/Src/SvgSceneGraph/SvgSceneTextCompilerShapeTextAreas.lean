import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part22.cs — inline-size and shape text areas

  `TryCreateInlineSizeTextArea` (shape-inside first, else an inline-size band aligned by the text
  anchor), `TryCreateShapeInsideTextArea` (first line block coordinate),
  `TryResolveShapeSubtractShapes`, `TryResolveShapeTextShapes` (strict or skipping invalid
  tokens), `TryResolveShapeTextShapeToken` (basic shape, then url reference, then image),
  `TryResolveImageShapeTextShape` and `TryResolveImageShapeAlpha`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeTextAreas

/-- `TryCreateInlineSizeTextArea`: which area is produced. -/
inductive Area where
  | shapeInside
  | band (start finish : Rat)
  deriving DecidableEq

def inlineArea (shapeInsideOk activeShape : Bool) (inlineSize : Option Rat) (subtractOk : Bool) (alignedStart : Rat) :
    Option Area :=
  if shapeInsideOk then some .shapeInside
  else if activeShape then none
  else match inlineSize with
    | some w => if 0 < w ∧ subtractOk then some (.band alignedStart (alignedStart + w)) else none
    | none => none

theorem inline_area_shape_first (a : Bool) (w : Option Rat) (s : Bool) (x : Rat) :
    inlineArea true a w s x = some .shapeInside := rfl

theorem inline_area_band_width (w x a b : Rat) (h : inlineArea false false (some w) true x = some (.band a b)) :
    b - a = w := by
  unfold inlineArea at h
  simp only [Bool.false_eq_true, ite_false, and_true] at h
  split at h
  · cases h; grind
  · cases h

theorem inline_area_active_shape (w : Option Rat) (s : Bool) (x : Rat) : inlineArea false true w s x = none := rfl

/-- `TryCreateShapeInsideTextArea`: the first line sits one baseline offset inside the first shape. -/
def firstLine (vertical : Bool) (reversedBlock : Bool) (left right top offset : Rat) : Rat :=
  if vertical then (if reversedBlock then right - offset else left + offset) else top + offset

theorem first_line_horizontal (r : Bool) (l rt t o : Rat) : firstLine false r l rt t o = t + o := rfl

theorem first_line_vertical_rl (l r t o : Rat) : firstLine true true l r t o = r - o := rfl

/-- `TryResolveShapeTextShapes`: tokens resolve to shapes with a positive size. -/
def valid (s : Option (Rat × Rat)) : Bool :=
  match s with
  | some (w, h) => decide (0 < w) && decide (0 < h)
  | none => false

def resolveShapes (skip : Bool) (tokens : List (Option (Rat × Rat))) : Option (List (Rat × Rat)) :=
  if tokens.isEmpty then none
  else if skip then some (tokens.filterMap fun t => if valid t then t else none)
  else if tokens.all valid then
    let ss := tokens.filterMap id
    if ss.isEmpty then none else some ss
  else none

theorem resolve_strict_invalid (ts : List (Option (Rat × Rat))) (t : Option (Rat × Rat)) (ht : t ∈ ts) (hv : valid t = false) :
    resolveShapes false ts = none := by
  have hne : ts.isEmpty = false := by cases ts <;> simp_all
  have hall : ts.all valid = false := by
    rw [List.all_eq_false]; exact ⟨t, ht, by simp [hv]⟩
  simp [resolveShapes, hne, hall]

theorem resolve_skip_le (ts : List (Option (Rat × Rat))) (ss : List (Rat × Rat)) (h : resolveShapes true ts = some ss) :
    ss.length ≤ ts.length := by
  unfold resolveShapes at h
  split at h
  · cases h
  · simp only [ite_true, Option.some.injEq] at h
    subst h
    exact List.length_filterMap_le _ _

/-- `TryResolveShapeSubtractShapes`: `none` succeeds with no shapes. -/
def subtract (present : Bool) (resolved : Option (List (Rat × Rat))) : Option (List (Rat × Rat)) :=
  if present then resolved else some []

theorem subtract_none (r : Option (List (Rat × Rat))) : subtract false r = some [] := rfl

/-- `TryResolveShapeTextShapeToken`: basic shapes, then url references, then images. -/
inductive Source where
  | basic
  | reference
  | image
  deriving DecidableEq

def tokenSource (basic reference image : Bool) : Option Source :=
  if basic then some .basic else if reference then some .reference else if image then some .image else none

theorem token_basic_first (r i : Bool) : tokenSource true r i = some .basic := rfl

theorem token_image_last : tokenSource false false true = some .image := rfl

/-- `TryResolveImageShapeTextShape`: without a box keyword the reference box is the image. -/
def referenceBox (keyword : Option (Rat × Rat)) (w h : Nat) : Rat × Rat := keyword.getD ((w : Rat), (h : Rat))

theorem reference_box_image (w h : Nat) : referenceBox none w h = ((w : Rat), (h : Rat)) := rfl

/-- `TryResolveImageShapeAlpha`: the provider is used only when its buffer covers the image. -/
inductive AlphaSource where
  | provider
  | decoded
  deriving DecidableEq

def alphaSource (provider : Option (Nat × Nat × Nat)) (decodes : Bool) : Option AlphaSource :=
  match provider with
  | some (w, h, len) =>
    if 0 < w ∧ 0 < h ∧ w * h ≤ len then some .provider else if decodes then some .decoded else none
  | none => if decodes then some .decoded else none

theorem alpha_short_buffer (d : Bool) : alphaSource (some (2, 2, 3)) d = if d then some .decoded else none := by
  simp [alphaSource]

theorem alpha_provider_ok (w h : Nat) (d : Bool) (hw : 0 < w) (hh : 0 < h) :
    alphaSource (some (w, h, w * h)) d = some .provider := by
  simp [alphaSource, hw, hh]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part22.cs"
  [ ⟨``inline_area_shape_first, .impl, s, f, "L298-L370", [], "shape-inside takes precedence over inline-size."⟩,
    ⟨``inline_area_band_width, .impl, s, f, "L298-L370", [], "The inline-size band is inline-size wide."⟩,
    ⟨``inline_area_active_shape, .impl, s, f, "L298-L370", [], "A failed active shape gives no area."⟩,
    ⟨``first_line_horizontal, .impl, s, f, "L372-L420", [], "Horizontal shape text starts below the shape top."⟩,
    ⟨``first_line_vertical_rl, .impl, s, f, "L372-L420", ["property.writing-mode"], "Right-to-left block flow starts at the shape's right edge."⟩,
    ⟨``subtract_none, .impl, s, f, "L422-L438", [], "No shape-subtract means no subtracted shapes."⟩,
    ⟨``resolve_strict_invalid, .impl, s, f, "L440-L484", [], "One invalid shape rejects strict resolution."⟩,
    ⟨``resolve_skip_le, .impl, s, f, "L440-L484", [], "Skipping resolution keeps at most one shape per token."⟩,
    ⟨``token_basic_first, .impl, s, f, "L486-L509", [], "Basic shapes are tried first."⟩,
    ⟨``token_image_last, .impl, s, f, "L486-L509", [], "Images are the last resort."⟩,
    ⟨``reference_box_image, .impl, s, f, "L511-L554", [], "Image shapes default to the image box."⟩,
    ⟨``alpha_short_buffer, .impl, s, f, "L556-L581", [], "Short provider alpha buffers fall back to decoding."⟩,
    ⟨``alpha_provider_ok, .impl, s, f, "L556-L581", [], "Complete provider alpha buffers are used."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeTextAreas
