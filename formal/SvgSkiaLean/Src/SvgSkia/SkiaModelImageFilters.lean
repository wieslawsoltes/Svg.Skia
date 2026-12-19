import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Part02.cs — paints, image filters, fonts

  * Paint image filters need a shader or a colour; a crop rectangle is forwarded when present.
  * Image filters (SVG 1.1 §15) map one-to-one onto SkiaSharp. A filter whose required input
    (background, colour filter, displacement, image, kernel, merge list, paint, shader or picture)
    is missing or fails to convert produces no filter.
  * Merge inputs keep their positions; an input that fails to convert leaves a `null` slot, which
    Skia reads as the dynamic source image.
  * A missing paint colour converts to transparent; a missing paint or font converts to nothing.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelImageFilters

/-- `CreatePaint`: `none` without a shader or colour, or when the shader fails to convert. -/
def paintFilter (hasShader hasColor shaderConverts : Bool) (crop : Option Nat) : Option (Option Nat) :=
  if !hasShader && !hasColor then none
  else if hasShader && !shaderConverts then none
  else some crop

theorem empty_paint_no_filter (s : Bool) (c : Option Nat) : paintFilter false false s c = none := rfl
theorem colour_paint_filter (s : Bool) (c : Option Nat) : paintFilter false true s c = some c := rfl
theorem crop_forwarded (c : Nat) : paintFilter true false true (some c) = some (some c) := rfl

inductive Kind | arithmetic | blend | blur | colorFilter | dilate | displacement | distantDiffuse
  | distantSpecular | erode | image | matrixConvolution | merge | offset | paint | shader | picture
  | pointDiffuse | pointSpecular | spotDiffuse | spotSpecular | tile | unknown
  deriving DecidableEq

/-- Whether the filter kind needs an input that may be missing. -/
def needsInput : Kind → Bool
  | .arithmetic | .blend | .colorFilter | .displacement | .image | .matrixConvolution | .merge
  | .paint | .shader | .picture => true
  | _ => false

/-- `ToSKImageFilter`: the native kind, or `none`. -/
def toImageFilter (k : Kind) (inputPresent : Bool) : Option Kind :=
  if k = .unknown then none else if needsInput k && !inputPresent then none else some k

theorem missing_background_no_filter : toImageFilter .arithmetic false = none ∧ toImageFilter .blend false = none := by
  decide
theorem missing_kernel_no_filter : toImageFilter .matrixConvolution false = none := by decide
theorem lighting_needs_no_input (b : Bool) :
    toImageFilter .spotSpecular b = some .spotSpecular ∧ toImageFilter .distantDiffuse b = some .distantDiffuse := by
  cases b <;> decide
theorem unknown_filter_none (b : Bool) : toImageFilter .unknown b = none := rfl
theorem kind_preserved (k : Kind) (b : Bool) (t : Kind) (h : toImageFilter k b = some t) : t = k := by
  unfold toImageFilter at h; split at h <;> (try split at h) <;> simp_all

/-- `ToSKImageFilters`: positions are kept; failed conversions leave `none` slots. -/
def toImageFilters {α β : Type} (conv : α → Option β) : Option (List α) → Option (List (Option β))
  | none => none
  | some fs => some (fs.map conv)

theorem merge_list_length {α β : Type} (c : α → Option β) (fs : List α) :
    ((toImageFilters c (some fs)).map List.length) = some fs.length := by simp [toImageFilters]
theorem missing_list_none {α β : Type} (c : α → Option β) : toImageFilters c none = none := rfl
theorem failed_input_leaves_slot {α β : Type} (c : α → Option β) (f : α) (h : c f = none) :
    toImageFilters c (some [f]) = some [none] := by simp [toImageFilters, h]

/-- `ToSKPathEffect`: only dash effects convert. -/
inductive PathEffect | dash (intervals : List Nat) (phase : Nat) | other

def toPathEffect : PathEffect → Option (List Nat × Nat)
  | .dash i p => some (i, p)
  | .other => none

theorem dash_converted (i : List Nat) (p : Nat) : toPathEffect (.dash i p) = some (i, p) := rfl
theorem other_effect_none : toPathEffect .other = none := rfl

/-- `ToSKSamplingOptions`: cubic resamplers win over filter/mipmap modes. -/
inductive Sampling | cubic (b c : Nat) | modes (filter mipmap : Nat)
  deriving DecidableEq

def toSampling (useCubic : Bool) (b c filter mipmap : Nat) : Sampling :=
  if useCubic then .cubic b c else .modes filter mipmap

theorem cubic_wins (b c f m : Nat) : toSampling true b c f m = .cubic b c := rfl
theorem modes_cast (b c f m : Nat) : toSampling false b c f m = .modes f m := rfl

/-- `ToSKFont(SKFont?)`. -/
def toFont {α β : Type} (conv : α → β) : Option α → Option β
  | none => none
  | some f => some (conv f)

theorem null_font_none {α β : Type} (c : α → β) : toFont c none = none := rfl

/-- `ToSKPaint`: a missing colour is transparent (`SKColor.Empty`). -/
def paintColor (c : Option (Nat × Nat × Nat × Nat)) : Nat × Nat × Nat × Nat := c.getD (0, 0, 0, 0)

def toPaint {α β : Type} (conv : α → β) : Option α → Option β
  | none => none
  | some p => some (conv p)

theorem missing_colour_transparent : paintColor none = (0, 0, 0, 0) := rfl
theorem null_paint_none {α β : Type} (c : α → β) : toPaint c none = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.Part02.cs"
  [ ⟨``empty_paint_no_filter, .impl, s, f, "L12-L38", ["filters.feFloodElement"], "Paints without shader or colour make no filter."⟩,
    ⟨``colour_paint_filter, .impl, s, f, "L12-L38", [], "Colour paints make a shader filter."⟩,
    ⟨``crop_forwarded, .impl, s, f, "L12-L38", ["filters.FilterPrimitiveSubRegion"], "Crop rectangles are forwarded."⟩,
    ⟨``missing_background_no_filter, .impl, s, f, "L40-L411", ["filters.feCompositeElement"], "Two-input filters need a background."⟩,
    ⟨``missing_kernel_no_filter, .impl, s, f, "L40-L411", ["filters.feConvolveMatrixElement"], "Convolution needs a kernel."⟩,
    ⟨``lighting_needs_no_input, .impl, s, f, "L40-L411", ["filters.LightSourceDefinitions"], "Lighting filters always convert."⟩,
    ⟨``unknown_filter_none, .impl, s, f, "L40-L411", [], "Unknown filters convert to nothing."⟩,
    ⟨``kind_preserved, .impl, s, f, "L40-L411", [], "Conversions keep the filter kind."⟩,
    ⟨``merge_list_length, .impl, s, f, "L413-L433", ["filters.feMergeElement"], "Merge inputs keep their positions."⟩,
    ⟨``missing_list_none, .impl, s, f, "L413-L433", [], "A missing list converts to nothing."⟩,
    ⟨``failed_input_leaves_slot, .impl, s, f, "L413-L433", [], "A failed input leaves a null (source) slot."⟩,
    ⟨``dash_converted, .impl, s, f, "L435-L450", ["property.stroke-dasharray"], "Dash effects convert."⟩,
    ⟨``other_effect_none, .impl, s, f, "L435-L450", [], "Other path effects convert to nothing."⟩,
    ⟨``cubic_wins, .impl, s, f, "L501-L514", [], "Cubic resampling wins."⟩,
    ⟨``modes_cast, .impl, s, f, "L501-L514", [], "Filter and mipmap modes are forwarded."⟩,
    ⟨``null_font_none, .impl, s, f, "L529-L546", [], "A missing font converts to nothing."⟩,
    ⟨``missing_colour_transparent, .impl, s, f, "L548-L584", [], "A missing paint colour is transparent."⟩,
    ⟨``null_paint_none, .impl, s, f, "L548-L584", [], "A missing paint converts to nothing."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelImageFilters
