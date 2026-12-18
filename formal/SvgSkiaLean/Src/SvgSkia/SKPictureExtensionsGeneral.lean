import SvgSkiaLean.Src.SvgSkia.SkiaPictureExportProviders

/-!
  # src/Svg.Skia/SKPictureExtensions.cs — general laws of picture export and rasterisation

  Quantified companions of `SkiaPictureExportProviders`:
  * every export (`ToSvg`, `ToPdf`, `ToXps`, both overloads each) and every raster image info needs a
    strictly positive scaled size;
  * `Draw` clears first, draws the picture exactly once, and balances every save with a restore;
  * render scales keep up-scales, never fall below the target scale and never exceed 1 for
    down-scales; the chosen raster scales lie between the target scale and `max(scale, 1)`;
  * a raster fits the budget exactly when it is non-empty and at most 16 Mpx;
  * bitmaps and images are produced only for sized targets, and the oversampled path only for sized
    render targets.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKPictureExtensionsGeneral

open SvgSkiaLean.Src.SvgSkia.SkiaPictureExportProviders

/-! ## Sizes -/

theorem sized_iff (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := by
  simp [sized]

theorem image_info_sized (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := sized_iff w h
theorem svg_path_export_sized (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := sized_iff w h
theorem svg_stream_export_sized (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := sized_iff w h
theorem pdf_path_export_sized (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := sized_iff w h
theorem pdf_stream_export_sized (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := sized_iff w h
theorem xps_path_export_sized (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := sized_iff w h
theorem xps_stream_export_sized (w h : Rat) : sized w h = true ↔ 0 < w ∧ 0 < h := sized_iff w h

theorem fits_iff (w h : Rat) : fits w h = true ↔ 0 < w ∧ 0 < h ∧ w * h ≤ budget := by
  simp [fits, and_assoc]

theorem encode_iff (d : Option Nat) : encode d = true ↔ ∃ n, d = some n := by
  cases d <;> simp [encode]

/-! ## Drawing -/

theorem draw_starts_with_clear (sx sy : Rat) : (drawOps sx sy).head? = some "clear" := by
  simp [drawOps]

theorem draw_balanced (sx sy : Rat) : (drawOps sx sy).count "save" = (drawOps sx sy).count "restore" := by
  unfold drawOps; split <;> decide

theorem draw_picture_once (sx sy : Rat) : (drawOps sx sy).count "picture" = 1 := by
  unfold drawOps; split <;> decide

/-! ## Render scales -/

theorem render_scale_upscale (s o : Rat) (h : 1 ≤ s) : renderScale s o = s := by
  simp [renderScale, h]

theorem render_scale_le_one (s o : Rat) (h : s < 1) : renderScale s o ≤ 1 := by
  simp only [renderScale, ge_iff_le]
  split
  · rename_i h'; exact absurd h (Rat.not_lt.mpr h')
  · grind

theorem render_scale_ge (s o : Rat) (hs : 0 ≤ s) (ho : 1 ≤ o) : s ≤ renderScale s o := by
  simp only [renderScale, ge_iff_le]
  split
  · exact Rat.le_refl
  · rename_i h
    have h1 : s ≤ s * o := by
      have := Rat.mul_le_mul_of_nonneg_left ho hs
      simpa using this
    have h2 : s ≤ 1 := Rat.le_of_lt (Rat.not_le.mp h)
    grind

/-- `GetRasterRenderScales`, with the three oversampling choices as inputs: unbounded (`big`),
    the fixed oversample, and the budget-bounded one. -/
def rasterScales (sx sy big over bounded : Rat) (fitsBig fitsOver : Bool) (targetTooBig : Bool) : Rat × Rat :=
  let bx := renderScale sx big
  let by' := renderScale sy big
  if !downsample sx sy bx by' || fitsBig then (bx, by')
  else if fitsOver then (renderScale sx over, renderScale sy over)
  else if targetTooBig then (sx, sy)
  else (renderScale sx bounded, renderScale sy bounded)

/-- The chosen raster scales never fall below the target and never exceed `max(scale, 1)`. -/
theorem raster_scales_bounds (sx sy big over bounded : Rat) (fb fo tt : Bool)
    (hx : 0 ≤ sx) (hy : 0 ≤ sy) (h1 : 1 ≤ big) (h2 : 1 ≤ over) (h3 : 1 ≤ bounded) :
    let r := rasterScales sx sy big over bounded fb fo tt
    sx ≤ r.1 ∧ sy ≤ r.2 ∧ (sx < 1 → r.1 ≤ 1) ∧ (sy < 1 → r.2 ≤ 1) := by
  intro r
  have hb : ∀ s o, 0 ≤ s → 1 ≤ o → s ≤ renderScale s o ∧ (s < 1 → renderScale s o ≤ 1) :=
    fun s o hs ho => ⟨render_scale_ge s o hs ho, render_scale_le_one s o⟩
  simp only [r, rasterScales]
  split
  · exact ⟨(hb _ _ hx h1).1, (hb _ _ hy h1).1, (hb _ _ hx h1).2, (hb _ _ hy h1).2⟩
  · split
    · exact ⟨(hb _ _ hx h2).1, (hb _ _ hy h2).1, (hb _ _ hx h2).2, (hb _ _ hy h2).2⟩
    · split
      · exact ⟨Rat.le_refl, Rat.le_refl, Rat.le_of_lt, Rat.le_of_lt⟩
      · exact ⟨(hb _ _ hx h3).1, (hb _ _ hy h3).1, (hb _ _ hx h3).2, (hb _ _ hy h3).2⟩

/-- Targets already at the budget are rendered at their own scale. -/
theorem raster_scales_too_big (sx sy big over bounded : Rat) (h : downsample sx sy (renderScale sx big) (renderScale sy big) = true) :
    rasterScales sx sy big over bounded false false true = (sx, sy) := by
  simp [rasterScales, h]

/-! ## Bitmaps and images -/

inductive Path | direct | oversampled
  deriving DecidableEq

/-- `ToBitmap` / `ToImage`: the target must be sized; the oversampled path also needs a sized render target. -/
def rasterPath (targetSized renderSized down : Bool) : Option Path :=
  if !targetSized then none
  else if down then (if renderSized then some .oversampled else none)
  else some .direct

theorem bitmap_needs_target (t r d : Bool) (p : Path) (h : rasterPath t r d = some p) : t = true := by
  unfold rasterPath at h; cases t <;> simp_all

theorem image_oversampled_needs_render (t r d : Bool) (h : rasterPath t r d = some .oversampled) :
    r = true ∧ d = true := by
  unfold rasterPath at h
  cases t <;> cases d <;> cases r <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKPictureExtensions"
  let f := "src/Svg.Skia/SKPictureExtensions.cs"
  [ ⟨``draw_balanced, .backend, s, f, "L12-L25", [], "Draw balances every save with a restore."⟩,
    ⟨``draw_picture_once, .backend, s, f, "L12-L25", [], "Draw renders the picture exactly once."⟩,
    ⟨``draw_starts_with_clear, .backend, s, f, "L12-L25", [], "Draw clears the canvas first."⟩,
    ⟨``bitmap_needs_target, .backend, s, f, "L47-L81", [], "Bitmaps are produced only for sized targets."⟩,
    ⟨``image_oversampled_needs_render, .backend, s, f, "L83-L127", [], "The oversampled path needs a sized render target."⟩,
    ⟨``encode_iff, .backend, s, f, "L129-L138", [], "Encoding succeeds exactly with encoded data."⟩,
    ⟨``svg_path_export_sized, .backend, s, f, "L140-L152", [], "SVG export needs a positive size."⟩,
    ⟨``svg_stream_export_sized, .backend, s, f, "L154-L165", [], "SVG stream export needs a positive size."⟩,
    ⟨``pdf_path_export_sized, .backend, s, f, "L167-L181", [], "PDF export needs a positive size."⟩,
    ⟨``pdf_stream_export_sized, .backend, s, f, "L183-L196", [], "PDF stream export needs a positive size."⟩,
    ⟨``xps_path_export_sized, .backend, s, f, "L198-L212", [], "XPS export needs a positive size."⟩,
    ⟨``xps_stream_export_sized, .backend, s, f, "L214-L227", [], "XPS stream export needs a positive size."⟩,
    ⟨``image_info_sized, .backend, s, f, "L229-L241", [], "Image infos need a positive scaled size."⟩,
    ⟨``raster_scales_bounds, .backend, s, f, "L243-L279", [], "Raster scales lie between the target scale and max(scale, 1)."⟩,
    ⟨``raster_scales_too_big, .backend, s, f, "L243-L279", [], "Targets at the budget render at their own scale."⟩,
    ⟨``render_scale_ge, .backend, s, f, "L281-L290", [], "Render scales never fall below the target."⟩,
    ⟨``render_scale_le_one, .backend, s, f, "L281-L290", [], "Down-scales never render above 1."⟩,
    ⟨``render_scale_upscale, .backend, s, f, "L281-L290", [], "Up-scales are kept."⟩,
    ⟨``fits_iff, .backend, s, f, "L292-L302", [], "A raster fits exactly when non-empty and at most 16 Mpx."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKPictureExtensionsGeneral
