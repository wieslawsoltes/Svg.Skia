import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `color-interpolation-filters`

  SVG 1.1 §11.7.1 / §15.7.2: `color-interpolation-filters` selects the colour space in which a
  filter primitive's colour operations take place: `sRGB` or `linearRGB` (`auto` = `linearRGB`).

  * `GetColorInterpolationFilters` maps `auto`/`linearRGB`/unknown to `LinearRGB` and `sRGB` to
    `SRGB`.
  * Each input result carries the space it is encoded in (`SvgSceneFilterResult.ColorSpace`;
    `SourceGraphic`/`SourceAlpha` are `SRGB`). `GetInputFilter` → `ApplyColourInterpolation(input,
    dst)` leaves an input already in `dst` untouched, and otherwise inserts the
    `SRGBToLinearGamma` or `LinearToSRGBGamma` colour filter.
  * The primitive's result is tagged with the primitive's space, and the final result is
    converted back to `SRGB` (L376-L382).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterColorInterpolation

inductive ColourInterpolation | auto | sRGB | linearRGB | other
  deriving DecidableEq, Repr

/-- `GetColorInterpolationFilters`. -/
def resolve : ColourInterpolation → ColourInterpolation
  | .auto => .linearRGB
  | .sRGB => .sRGB
  | .linearRGB => .linearRGB
  | .other => .linearRGB

/-- A working space actually used by the pipeline. -/
inductive Space | srgb | linear
  deriving DecidableEq, Repr

def toSpace : ColourInterpolation → Space
  | .sRGB => .srgb
  | _ => .linear

/-- `ApplyColourInterpolation(input, dst)` on pixel values, with the gamma filters as parameters. -/
def convert {C : Type} (toLin toSrgb : C → C) (src dst : Space) (v : C) : C :=
  if src = dst then v
  else match src, dst with
    | .srgb, .linear => toLin v
    | .linear, .srgb => toSrgb v
    | _, _ => v

/-- How a colour (given by its sRGB value) is encoded in a working space. -/
def encode {C : Type} (toLin : C → C) : Space → C → C
  | .srgb, c => c
  | .linear, c => toLin c

/-- Every primitive sees its inputs encoded in its resolved `color-interpolation-filters` space,
    whatever space the producing primitive used (the gamma filters are mutually inverse on
    linearised values). -/
theorem input_in_primitive_space {C : Type} (toLin toSrgb : C → C)
    (inv : ∀ c, toSrgb (toLin c) = c) (src : Space) (cif : ColourInterpolation) (c : C) :
    convert toLin toSrgb src (toSpace (resolve cif)) (encode toLin src c) =
      encode toLin (toSpace (resolve cif)) c := by
  cases src <;> cases cif <;> simp [convert, encode, toSpace, resolve, inv]

/-- `sRGB` makes the primitive work on the plain sRGB values. -/
theorem srgb_operations_in_srgb : toSpace (resolve .sRGB) = .srgb := rfl

/-- `linearRGB` (and `auto`) make the primitive work on linearised values. -/
theorem linear_operations_in_linear :
    toSpace (resolve .linearRGB) = .linear ∧ toSpace (resolve .auto) = .linear := ⟨rfl, rfl⟩

/-- The final result is handed to the canvas in sRGB. -/
theorem final_result_srgb {C : Type} (toLin toSrgb : C → C) (inv : ∀ c, toSrgb (toLin c) = c)
    (s : Space) (c : C) : convert toLin toSrgb s .srgb (encode toLin s c) = c := by
  cases s <;> simp [convert, encode, inv]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``input_in_primitive_space, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L350-L382",
      ["painting.ColorInterpolationProperties#3", "painting.ColorInterpolationProperties#4",
       "property.color-interpolation-filters", "filters.FilterPrimitivesOverview"],
      "Inputs are converted into the primitive's color-interpolation-filters space before use."⟩,
    ⟨``srgb_operations_in_srgb, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L452-L462",
      ["painting.ColorInterpolationProperties#3", "property.color-interpolation-filters"],
      "color-interpolation-filters sRGB: filter colour operations run on sRGB values."⟩,
    ⟨``linear_operations_in_linear, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L452-L462",
      ["painting.ColorInterpolationProperties#4", "property.color-interpolation-filters"],
      "color-interpolation-filters linearRGB/auto: filter colour operations run on linear values."⟩,
    ⟨``final_result_srgb, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L376-L382", ["property.color-interpolation-filters"],
      "The filter result is converted back to sRGB before compositing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterColorInterpolation
