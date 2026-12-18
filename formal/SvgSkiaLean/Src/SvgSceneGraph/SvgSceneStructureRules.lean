import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.cs — `image`, `use`, `switch`; SvgFontTextRenderer SVG-font gate

  SVG 1.1 §5.6–§5.8, §20:
  * raster images get the implicit viewBox `0 0 width height` (`srcRect = SKRect.Create(0, 0,
    skImage.Width, skImage.Height)`), SVG images the size from `GetDimensions` (viewBox-based when
    the document has no absolute size);
  * a negative image `width`/`height` is an error: after `ResolveImageAutoSize`, `width <= 0f ||
    height <= 0f` makes the node non-renderable;
  * a circular `use` reference is an error: `HasRecursiveReference` makes `referencedElement`
    `null` and the `use` renders nothing;
  * `switch` renders its first direct child that passes conditional processing
    (`TryGetActiveSwitchChild`), so valid SVG alternatives inside a `switch` are rendered;
  * SVG fonts are used for viewing unless the host disables them
    (`SvgFontTextRenderer.TryGetLayout`: `assetLoader is { EnableSvgFonts: false }` → no layout).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneStructureRules

/-- Raster source rectangle: `(0, 0, width, height)` of the decoded image. -/
def rasterSrcRect (w h : Rat) : Rat × Rat × Rat × Rat := (0, 0, w, h)

theorem raster_implicit_viewbox (w h : Rat) : rasterSrcRect w h = (0, 0, w, h) := rfl

/-- Renderability of an `image` after auto-sizing. -/
def imageRenderable (w h : Rat) : Bool := !(w ≤ 0 || h ≤ 0)

theorem negative_image_size_not_rendered (w h : Rat) (hn : w < 0 ∨ h < 0) :
    imageRenderable w h = false := by
  rcases hn with hn | hn <;> simp [imageRenderable] <;> grind

/-- The referenced element of a `use` (`none` for a circular reference). -/
def useTarget {E : Type} (recursive : Bool) (resolved : Option E) : Option E :=
  if recursive then none else resolved

theorem circular_use_renders_nothing {E : Type} (resolved : Option E) :
    useTarget true resolved = none := rfl

/-- `TryGetActiveSwitchChild`: the first known child that passes conditional processing. -/
def activeChild {E : Type} (known passes : E → Bool) : List E → Option E
  | [] => none
  | c :: cs => if known c && passes c then some c else activeChild known passes cs

/-- A valid SVG alternative that passes the tests and has no passing predecessor is rendered. -/
theorem switch_renders_first_passing {E : Type} (known passes : E → Bool) (before : List E) (c : E)
    (after : List E) (hb : ∀ x ∈ before, (known x && passes x) = false)
    (hc : (known c && passes c) = true) :
    activeChild known passes (before ++ c :: after) = some c := by
  induction before with
  | nil => simp [activeChild, hc]
  | cons x xs ih =>
    have hx := hb x (by simp)
    simp only [List.cons_append, activeChild, hx, Bool.false_eq_true, ite_false]
    exact ih (fun y hy => hb y (by simp [hy]))

/-- `TryGetLayout`: SVG fonts are used unless the host disables them. -/
def svgFontsUsed (enableSvgFonts : Option Bool) : Bool := enableSvgFonts != some false

theorem svg_fonts_for_viewing : svgFontsUsed none = true ∧ svgFontsUsed (some true) = true ∧
    svgFontsUsed (some false) = false := ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  [ ⟨``raster_implicit_viewbox, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs", "L209-L214", ["struct.ImageElement#2"],
      "Raster images use the implicit viewBox 0 0 width height."⟩,
    ⟨``negative_image_size_not_rendered, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs", "L232-L237",
      ["struct.ImageElement#3", "element.image"],
      "A negative image width/height makes the image non-renderable."⟩,
    ⟨``circular_use_renders_nothing, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs", "L451-L454", ["struct.UseElement#1"],
      "A circular use reference renders nothing."⟩,
    ⟨``switch_renders_first_passing, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs", "L174-L192",
      ["extend.AnExample#1", "struct.SwitchElement"],
      "switch renders its first child that passes conditional processing."⟩,
    ⟨``svg_fonts_for_viewing, .impl, "Svg.SceneGraph/SvgFontTextRenderer",
      "src/Svg.SceneGraph/SvgFontTextRenderer.cs", "L39-L52", ["fonts.SVGFontsOverview#1"],
      "SVG fonts are used for viewing unless the host disables them."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneStructureRules
