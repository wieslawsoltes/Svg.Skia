import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs, Part03.cs — `use` of `symbol`/`svg` with non-positive size

  SVG 1.1 5.6 (struct.UseElement#2): a negative `width` or `height` on `use` is an error, and for a
  referenced `symbol` or `svg` a zero value disables rendering. Chrome, checked over HTTP, draws
  nothing for a `use` of a `symbol` or `svg` whose explicit `width` or `height` is zero or negative,
  and ignores `width`/`height` for other targets (a `use` of a `rect` with `width="-40"` draws the
  rect). `UseDimensionsDisableRendering` encodes exactly this, and `TryCompileDirectUseNode` marks
  the instance non-renderable. Before, the size fell back to the symbol's size or 100%. The rest of
  the document renders as before (Chrome-aligned for the "error" wording).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneUseNonPositiveSize

inductive Target | symbol | svg | other
  deriving DecidableEq

/-- `UseDimensionsDisableRendering` (sizes in hundredths; `none` = not specified). -/
def disables (t : Target) (w h : Option Int) : Bool :=
  (t == .symbol || t == .svg) && ((match w with | some v => v ≤ 0 | none => false) || (match h with | some v => v ≤ 0 | none => false))

theorem negative_width_symbol_hidden (w : Int) (h : Option Int) (hw : w < 0) : disables .symbol (some w) h = true := by
  simp [disables]; omega

theorem zero_height_svg_hidden (w : Option Int) : disables .svg w (some 0) = true := by
  cases w <;> simp [disables]

theorem other_targets_ignore_size (w h : Option Int) : disables .other w h = false := by
  simp [disables]

theorem positive_sizes_render (t : Target) (w h : Int) (hw : 0 < w) (hh : 0 < h) : disables t (some w) (some h) = false := by
  cases t <;> simp [disables] <;> omega

theorem unspecified_sizes_render (t : Target) : disables t none none = false := by
  cases t <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs"
  let r := ["struct.UseElement#2"]
  [ ⟨``negative_width_symbol_hidden, .impl, s, f, "L55-L64", r, "A negative use width on a symbol draws nothing (Chrome)."⟩,
    ⟨``zero_height_svg_hidden, .impl, s, f, "L55-L64", r ++ ["struct.UseElement"], "Zero use height on an svg disables rendering."⟩,
    ⟨``other_targets_ignore_size, .impl, s, f, "L55-L64", r, "width/height are ignored for other referenced elements."⟩,
    ⟨``positive_sizes_render, .impl, s, f, "L55-L64", r, "Positive sizes render."⟩,
    ⟨``unspecified_sizes_render, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs", "L456-L476", r,
      "Without explicit sizes the instance renders (sizes fall back to the referenced element)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneUseNonPositiveSize
