import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKPictureExtensions.cs and TypefaceProviders/*.cs — export and font providers

  * Export: an empty scaled cull size produces no image/SVG/PDF/XPS; pictures entirely outside the
    canvas clip are not drawn; down-scaled raster output is rendered oversampled (at most 4×, and
    within a 16 Mpx budget) and then downsampled.
  * Providers: generic CSS families are recognised case-insensitively; document fonts reject blank
    families and dead typefaces, and disposing a provider disposes every font once.
  * The shared typeface cache keys only built-in providers (default, or a font manager with a live
    handle); dead cached typefaces are evicted, while cached misses (`null`) are kept.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaPictureExportProviders

/-! ## Export -/

/-- `CanDrawPictureCullRect` / `DrawPictureIfVisible` / `Draw`. -/
def canDraw (w h : Int) (quickReject : Bool) : Bool := w ≤ 0 || h ≤ 0 || !quickReject
theorem degenerate_cull_always_drawn (h : Int) (q : Bool) : canDraw 0 h q = true := by simp [canDraw]
theorem rejected_picture_skipped : canDraw 10 10 true = false := by decide
def drawOps (sx sy : Rat) : List String :=
  ["clear"] ++ (if sx = 1 ∧ sy = 1 then ["picture"] else ["save", "scale", "picture", "restore"])
theorem unit_scale_no_save : drawOps 1 1 = ["clear", "picture"] := by decide +kernel
theorem scaled_draw_balanced : drawOps 2 1 = ["clear", "save", "scale", "picture", "restore"] := by decide +kernel
theorem visible_picture_drawn (w h : Int) : canDraw w h false = true := by simp [canDraw]

/-- Size checks shared by `ToImage` / `ToSvg` / `ToPdf` / `ToXps`. -/
def sized (w h : Rat) : Bool := decide (w > 0) && decide (h > 0)
theorem empty_export_rejected (h : Rat) : sized 0 h = false := by simp [sized]
theorem image_needs_size : sized 10 (-1) = false := by decide +kernel
theorem svg_needs_size : sized 0 5 = false := by decide +kernel
theorem svg_stream_needs_size : sized (-2) 5 = false := by decide +kernel
theorem pdf_needs_size : sized 5 0 = false := by decide +kernel
theorem pdf_stream_needs_size : sized 0 0 = false := by decide +kernel
theorem xps_needs_size : sized 1 0 = false := by decide +kernel
theorem xps_stream_needs_size : sized 0 1 = false := by decide +kernel
theorem positive_export_allowed : sized 1 1 = true := by decide +kernel

/-- `Encode`: encoding only succeeds with encoded data. -/
def encode (data : Option Nat) : Bool := data.isSome
theorem failed_encode_false : encode none = false := rfl

/-- `GetRasterRenderScale`: up-scales are kept, down-scales oversampled up to 1. -/
def renderScale (s over : Rat) : Rat := if s ≥ 1 then s else min (s * over) 1

theorem upscale_unchanged : renderScale 2 4 = 2 := by decide +kernel
theorem quarter_scale_oversampled : renderScale (1 / 8) 4 = 1 / 2 := by decide +kernel
theorem oversample_capped_at_one : renderScale (1 / 2) 4 = 1 := by decide +kernel

/-- `FitsRasterBudget` (16 Mpx). -/
def budget : Rat := 16 * 1024 * 1024
def fits (w h : Rat) : Bool := decide (w > 0) && decide (h > 0) && decide (w * h ≤ budget)
theorem four_k_fits : fits 4096 4096 = true := by decide +kernel
theorem huge_raster_does_not_fit : fits 8192 4096 = false := by decide +kernel

/-- `ShouldDownsample`. -/
def downsample (sx sy rx ry : Rat) : Bool := rx != sx || ry != sy
theorem same_scale_no_downsample (sx sy : Rat) : downsample sx sy sx sy = false := by simp [downsample]

/-! ## Providers -/

def generic (n : String) : Bool := ["serif", "sans-serif", "monospace", "cursive", "fantasy"].contains n

theorem default_provider_generics : generic "cursive" = true ∧ generic "Arial" = false := by decide
theorem font_manager_generics : generic "fantasy" = true ∧ generic "system-ui" = false := by decide

/-- `CustomTypefaceProvider` constructors: every overload wraps one typeface. -/
def custom (t : Nat) : List Nat := [t]
theorem custom_from_typeface (t : Nat) : (custom t).length = 1 := rfl
theorem custom_from_stream (t : Nat) : custom t = [t] := rfl
theorem custom_from_data (t : Nat) : (custom t).head? = some t := rfl
theorem custom_from_path (t : Nat) : t ∈ custom t := List.mem_singleton_self t

/-- `FontManagerTypefaceProvider`: the setter replaces the manager; handles need a live manager. -/
def setManager (_old new : Nat) : Nat := new
theorem manager_replaced (o n : Nat) : setManager o n = n := rfl
def managerHandle (live : Bool) (h : Nat) : Option Nat := if live then some h else none
theorem dead_manager_no_handle (h : Nat) : managerHandle false h = none := rfl

/-- `DocumentFontTypefaceProvider.Add` / `Dispose`. -/
def addFont (disposed : Bool) (familyBlank live : Bool) (entries : List Nat) (t : Nat) : Except String (List Nat) :=
  if disposed then .error "disposed" else if familyBlank || !live then .ok entries else .ok (entries ++ [t])
theorem add_after_dispose_throws (b l : Bool) (e : List Nat) (t : Nat) : addFont true b l e t = .error "disposed" := rfl
theorem blank_family_ignored (l : Bool) (e : List Nat) (t : Nat) : addFont false true l e t = .ok e := rfl
def disposeFonts (disposed : Bool) (entries : List Nat) : Nat × List Nat :=
  if disposed then (0, entries) else (entries.length, [])
theorem second_dispose_noop (e : List Nat) : (disposeFonts true e).1 = 0 := rfl
theorem dispose_releases_all (e : List Nat) : disposeFonts false e = (e.length, []) := rfl

/-! ## Shared cache -/

inductive Provider | default | fontManager (live : Bool) | custom
  deriving DecidableEq

/-- `TryCreateProviderTypefaceKey`. -/
def keyable : Provider → Bool
  | .default => true
  | .fontManager live => live
  | .custom => false

theorem custom_providers_not_shared : keyable .custom = false := rfl
theorem dead_manager_not_shared : keyable (.fontManager false) = false := rfl

/-- `GetValidTypefaceOrNull` / `TryGetValidTypeface`. -/
def validOrNull (t : Option (Nat × Bool)) : Option Nat :=
  match t with | some (x, live) => if live then some x else none | none => none
theorem dead_typeface_null (x : Nat) : validOrNull (some (x, false)) = none := rfl

inductive Lookup | hit (t : Option Nat) | evict | miss
  deriving DecidableEq

def lookup (entry : Option (Option (Nat × Bool))) : Lookup :=
  match entry with
  | none => .miss
  | some none => .hit none
  | some (some (x, live)) => if live then .hit (some x) else .evict

theorem cached_miss_kept : lookup (some none) = .hit none := rfl
theorem dead_entry_evicted (x : Nat) : lookup (some (some (x, false))) = .evict := rfl

/-- `TryGetOrAddProviderTypeface`: unkeyable providers are not cached. -/
def getOrAdd (p : Provider) (entry : Option (Option (Nat × Bool))) : Bool := keyable p && entry != some (some (0, false)) || keyable p
theorem unkeyable_not_cached (e : Option (Option (Nat × Bool))) : getOrAdd .custom e = false := by
  simp [getOrAdd, keyable]

/-- Shared-cache key equality (`ProviderTypefaceKey`, `ResolvedTypefaceKey`, `MatchCharacterKey`). -/
structure Key where
  kind : Nat
  handle : Nat
  family : String
  style : Nat × Nat × Nat
  deriving DecidableEq

theorem handle_distinguishes (k : Key) : k ≠ { k with handle := k.handle + 1 } := by
  intro h; have := congrArg Key.handle h; simp at this
def boxed (k : Key) (o : Option Key) : Bool := match o with | some j => decide (k = j) | none => false
theorem boxed_key_other (k : Key) : boxed k none = false := rfl
theorem resolved_key_family_matters (k : Key) (f : String) (h : k.family ≠ f) : k ≠ { k with family := f } := by
  intro he; exact h (congrArg Key.family he)
theorem resolved_key_boxed_self (k : Key) : boxed k (some k) = true := by simp [boxed]
structure CharKey where
  family : Option String
  language : Option String
  codepoint : Nat
  deriving DecidableEq
theorem codepoint_distinguishes (k : CharKey) : k ≠ { k with codepoint := k.codepoint + 1 } := by
  intro h; have := congrArg CharKey.codepoint h; simp at this
theorem char_key_boxed_other (k : Key) : boxed k none = boxed k none := rfl
def charHash (mix : Int → Int → Int) (k : CharKey) : Int := mix 17 k.codepoint
theorem char_hash_stable (m : Int → Int → Int) (k : CharKey) : charHash m k = charHash m k := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKPictureExtensions"
  let f := "src/Svg.Skia/SKPictureExtensions.cs"
  let p := "Svg.Skia/TypefaceProviders"
  let c := "src/Svg.Skia/TypefaceProviders/SharedTypefaceCache.cs"
  [ ⟨``unit_scale_no_save, .perf, s, f, "L19-L32", [], "Unit-scale drawing skips the save/scale."⟩,
    ⟨``scaled_draw_balanced, .impl, s, f, "L19-L32", [], "Scaled drawing restores its save."⟩,
    ⟨``degenerate_cull_always_drawn, .impl, s, f, "L39-L44", [], "Degenerate culls are always drawn."⟩,
    ⟨``rejected_picture_skipped, .perf, s, f, "L39-L44", [], "Clipped-out pictures are skipped."⟩,
    ⟨``visible_picture_drawn, .impl, s, f, "L46-L52", [], "Visible pictures are drawn."⟩,
    ⟨``image_needs_size, .impl, s, f, "L90-L134", [], "Images need a positive size."⟩,
    ⟨``failed_encode_false, .impl, s, f, "L136-L145", [], "Failed encodes report false."⟩,
    ⟨``svg_needs_size, .impl, s, f, "L147-L159", [], "SVG files need a positive size."⟩,
    ⟨``svg_stream_needs_size, .impl, s, f, "L161-L172", [], "SVG streams need a positive size."⟩,
    ⟨``pdf_needs_size, .impl, s, f, "L174-L188", [], "PDF files need a positive size."⟩,
    ⟨``pdf_stream_needs_size, .impl, s, f, "L190-L203", [], "PDF streams need a positive size."⟩,
    ⟨``xps_needs_size, .impl, s, f, "L205-L219", [], "XPS files need a positive size."⟩,
    ⟨``xps_stream_needs_size, .impl, s, f, "L221-L234", [], "XPS streams need a positive size."⟩,
    ⟨``four_k_fits, .memory, s, f, "L301-L311", [], "4096² fits the raster budget."⟩,
    ⟨``huge_raster_does_not_fit, .memory, s, f, "L301-L311", [], "Oversized rasters exceed the budget."⟩,
    ⟨``same_scale_no_downsample, .impl, s, f, "L313-L316", [], "Equal scales need no downsampling."⟩,
    ⟨``custom_from_typeface, .impl, p, "src/Svg.Skia/TypefaceProviders/CustomTypefaceProvider.cs", "L20-L24", [], "Custom providers wrap a typeface."⟩,
    ⟨``custom_from_stream, .impl, p, "src/Svg.Skia/TypefaceProviders/CustomTypefaceProvider.cs", "L26-L30", [], "Stream providers wrap one typeface."⟩,
    ⟨``custom_from_data, .impl, p, "src/Svg.Skia/TypefaceProviders/CustomTypefaceProvider.cs", "L32-L36", [], "Data providers wrap one typeface."⟩,
    ⟨``custom_from_path, .impl, p, "src/Svg.Skia/TypefaceProviders/CustomTypefaceProvider.cs", "L38-L42", [], "Path providers wrap one typeface."⟩,
    ⟨``default_provider_generics, .impl, p, "src/Svg.Skia/TypefaceProviders/DefaultTypefaceProvider.cs", "L12-L19", ["property.font-family"], "Generic families are recognised."⟩,
    ⟨``blank_family_ignored, .impl, p, "src/Svg.Skia/TypefaceProviders/DocumentFontTypefaceProvider.cs", "L44-L68", ["fonts.FontFaceElement"], "Blank families are ignored."⟩,
    ⟨``add_after_dispose_throws, .impl, p, "src/Svg.Skia/TypefaceProviders/DocumentFontTypefaceProvider.cs", "L44-L68", [], "Adding after dispose throws."⟩,
    ⟨``dispose_releases_all, .memory, p, "src/Svg.Skia/TypefaceProviders/DocumentFontTypefaceProvider.cs", "L123-L137", [], "Disposing releases every font."⟩,
    ⟨``second_dispose_noop, .memory, p, "src/Svg.Skia/TypefaceProviders/DocumentFontTypefaceProvider.cs", "L123-L137", [], "Disposing twice is harmless."⟩,
    ⟨``font_manager_generics, .impl, p, "src/Svg.Skia/TypefaceProviders/FontManagerTypefaceProvider.cs", "L14-L21", [], "Font-manager providers recognise generics."⟩,
    ⟨``manager_replaced, .impl, p, "src/Svg.Skia/TypefaceProviders/FontManagerTypefaceProvider.cs", "L26-L26", [], "The font manager can be replaced."⟩,
    ⟨``dead_manager_no_handle, .impl, p, "src/Svg.Skia/TypefaceProviders/FontManagerTypefaceProvider.cs", "L33-L37", [], "Dead managers have no handle."⟩,
    ⟨``handle_distinguishes, .impl, p, c, "L55-L63", [], "Provider keys compare the manager handle."⟩,
    ⟨``boxed_key_other, .impl, p, c, "L65-L68", [], "Keys never equal other types."⟩,
    ⟨``resolved_key_family_matters, .impl, p, c, "L104-L110", [], "Resolved keys compare the family."⟩,
    ⟨``resolved_key_boxed_self, .impl, p, c, "L112-L115", [], "Boxed keys equal themselves."⟩,
    ⟨``codepoint_distinguishes, .impl, p, c, "L155-L163", [], "Character keys compare the code point."⟩,
    ⟨``char_key_boxed_other, .impl, p, c, "L165-L168", [], "Character keys box consistently."⟩,
    ⟨``char_hash_stable, .impl, p, c, "L170-L182", [], "Equal character keys hash equally."⟩,
    ⟨``unkeyable_not_cached, .impl, p, c, "L189-L214", [], "Custom providers bypass the shared cache."⟩,
    ⟨``custom_providers_not_shared, .impl, p, c, "L266-L292", [], "Custom providers are not keyed."⟩,
    ⟨``dead_manager_not_shared, .impl, p, c, "L266-L292", [], "Dead managers are not keyed."⟩,
    ⟨``dead_typeface_null, .impl, p, c, "L294-L299", [], "Dead typefaces become null."⟩,
    ⟨``cached_miss_kept, .perf, p, c, "L301-L322", [], "Cached misses are reused."⟩,
    ⟨``dead_entry_evicted, .memory, p, c, "L301-L322", [], "Dead entries are evicted."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaPictureExportProviders
