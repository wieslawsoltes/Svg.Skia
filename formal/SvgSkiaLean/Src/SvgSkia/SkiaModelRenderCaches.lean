import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Caching.Part02.cs / Part03.cs / Caching.cs — composite revisions and render caches

  * Paint, image-filter, picture and canvas-command revisions combine their own fields with the
    revisions of every nested resource; any uncacheable child makes the parent uncacheable, and
    unknown command kinds are uncacheable.
  * `GetRender*` caches return the stored native object only when the stored revision equals the
    current one and the native handle is alive; otherwise a fresh object replaces the entry.
    Uncacheable objects are converted fresh each time.
  * Simple paints are cached by version; complex paints only while the current picture is being
    converted repeatedly.
  * Shaped-text signatures compare the font signature and the three CSS font feature strings.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelRenderCaches

/-! ## Composite revisions -/

/-- Combine own fields with child revisions (`none` = uncacheable child). -/
def combine (h : List Int → Int) (own : List Int) (children : List (Option Int)) : Option Int :=
  (children.mapM id).map fun rs => h (own ++ rs)

theorem uncacheable_child_propagates (h : List Int → Int) (o : List Int) (cs : List (Option Int)) :
    combine h o (none :: cs) = none := by simp [combine]
theorem childless_combines (h : List Int → Int) (o : List Int) : combine h o [] = some (h o) := by simp [combine]
theorem map_some_map_m (rs : List Int) : (rs.map some).mapM id = some rs := by
  induction rs with
  | nil => rfl
  | cons r rs ih => simp [List.mapM_cons, ih]

theorem all_children_cacheable (h : List Int → Int) (o : List Int) (rs : List Int) :
    combine h o (rs.map some) = some (h (o ++ rs)) := by
  simp only [combine, map_some_map_m, Option.map_some]

/-- `TryAddPaintRevision`: a missing paint adds 0. -/
def paintToken (paint : Option (Option Int)) : Option Int :=
  match paint with
  | none => some 0
  | some r => r

theorem missing_paint_zero : paintToken none = some 0 := rfl
theorem uncacheable_paint_fails : paintToken (some none) = none := rfl

inductive CmdKind | clipPath | clipRect | image | picture | path | positionedText | textBlob | text
  | textOnPath | restore | save | saveLayer | setMatrix | unknown
  deriving DecidableEq

/-- `TryGetCanvasCommandRevision`: unknown commands are uncacheable. -/
def commandRevision (h : List Int → Int) (k : CmdKind) (own : List Int) (children : List (Option Int)) : Option Int :=
  if k = .unknown then none else combine h own children

theorem unknown_command_uncacheable (h : List Int → Int) (o : List Int) (cs : List (Option Int)) :
    commandRevision h .unknown o cs = none := rfl
theorem restore_command_cacheable (h : List Int → Int) (o : List Int) :
    commandRevision h .restore o [] = some (h o) := by simp [commandRevision, combine]

/-- `TryGetPictureRevision`: cull rect, command count, then every command revision. -/
def pictureRevision (h : List Int → Int) (cull : List Int) (cmds : Option (List (Option Int))) : Option Int :=
  match cmds with
  | none => some (h (cull ++ [0]))
  | some cs => combine h (cull ++ [(cs.length : Int)]) cs

theorem empty_picture_cacheable (h : List Int → Int) (c : List Int) : pictureRevision h c none = some (h (c ++ [0])) := rfl
theorem bad_command_poisons_picture (h : List Int → Int) (c : List Int) (cs : List (Option Int)) :
    pictureRevision h c (some (none :: cs)) = none := by simp [pictureRevision, combine]

inductive FilterKind | arithmetic | blend | blur | colorFilter | dilate | displacement | lighting | erode
  | image | convolution | merge | offset | paint | shader | picture | tile | unknown
  deriving DecidableEq

/-- `TryGetImageFilterRevision`. -/
def imageFilterRevision (h : List Int → Int) (k : FilterKind) (own : List Int) (inputs : List (Option Int)) : Option Int :=
  if k = .unknown then none else combine h own inputs

theorem unknown_filter_uncacheable (h : List Int → Int) (o : List Int) (i : List (Option Int)) :
    imageFilterRevision h .unknown o i = none := rfl
theorem filter_input_poisons (h : List Int → Int) (k : FilterKind) (o : List Int) (i : List (Option Int)) :
    imageFilterRevision h k o (none :: i) = none := by
  unfold imageFilterRevision; split <;> simp [combine]

/-- `TryGetPaintRevision`: version, fields and nested shader/filters/path effect. -/
def paintRevision (h : List Int → Int) (fields : List Int) (nested : List (Option Int)) : Option Int :=
  combine h fields nested

theorem paint_shader_poisons (h : List Int → Int) (f : List Int) (n : List (Option Int)) :
    paintRevision h f (none :: n) = none := by simp [paintRevision, combine]

/-! ## Render caches -/

inductive Outcome | hit | create | fresh
  deriving DecidableEq

/-- `GetRenderShader` / `GetRenderColorFilter` / `GetRenderPathEffect` / `GetRenderImageFilter` /
    `GetRenderPicture`: `fresh` = converted without caching. -/
def renderLookup (revision : Option Int) (entry : Option (Int × Bool)) : Outcome :=
  match revision with
  | none => .fresh
  | some r =>
    match entry with
    | some (r', alive) => if r' = r ∧ alive then .hit else .create
    | none => .create

theorem matching_live_entry_hit (r : Int) : renderLookup (some r) (some (r, true)) = .hit := by simp [renderLookup]
theorem stale_entry_recreated (r r' : Int) (a : Bool) (h : r' ≠ r) : renderLookup (some r) (some (r', a)) = .create := by
  simp [renderLookup, h]
theorem disposed_entry_recreated (r : Int) : renderLookup (some r) (some (r, false)) = .create := by simp [renderLookup]
theorem uncacheable_fresh (e : Option (Int × Bool)) : renderLookup none e = .fresh := rfl

/-- `GetRenderPaint`: simple paints are keyed by version; complex ones only while caching. -/
def paintMode (simple cachingComplex : Bool) (revision : Option Int) : Option Int :=
  if simple then revision else if !cachingComplex then none else revision

theorem complex_paint_fresh_when_not_caching (r : Option Int) : paintMode false false r = none := rfl
theorem simple_paint_always_keyed (c : Bool) (r : Option Int) : paintMode true c r = r := rfl

/-- `GetRenderPath`: object cache, then the small-polygon value cache, then conversion. -/
inductive PathOutcome | objectHit | valueHit | convert
  deriving DecidableEq

def pathLookup (objectHit : Bool) (valueKey : Bool) (valueEntryAlive : Option Bool) : PathOutcome :=
  if objectHit then .objectHit
  else if valueKey then (match valueEntryAlive with | some true => .valueHit | _ => .convert)
  else .convert

theorem object_cache_first (k : Bool) (v : Option Bool) : pathLookup true k v = .objectHit := rfl
theorem shared_polygon_reused : pathLookup false true (some true) = .valueHit := rfl
theorem disposed_value_converted : pathLookup false true (some false) = .convert := rfl

/-- `TryGetReusableRenderPicture`: a registered picture wins; misses create only on request. -/
def reusable (registered : Bool) (revision : Option Int) (hit createIfMissing : Bool) : Bool :=
  registered || (revision.isSome && (hit || createIfMissing))

theorem registered_picture_reused (r : Option Int) (h c : Bool) : reusable true r h c = true := rfl
theorem miss_without_create_fails (r : Option Int) : reusable false r false false = false := by cases r <;> rfl
theorem uncacheable_picture_not_reusable (h c : Bool) : reusable false none h c = false := rfl

/-- `UnregisterCachedPicture`. -/
def unregister (reg : List Nat) (p : Option Nat) : List Nat :=
  match p with
  | none => reg
  | some x => reg.filter (· ≠ x)

theorem unregister_null_noop (r : List Nat) : unregister r none = r := rfl
theorem unregister_removes (r : List Nat) (x : Nat) : x ∉ unregister r (some x) := by simp [unregister]

/-- `CreateRenderPaint`: a missing colour converts to transparent. -/
def renderColor (c : Option Nat) : Nat := c.getD 0

theorem render_paint_missing_colour : renderColor none = 0 := rfl

/-! ## Key types (Caching.cs) -/

structure FontSig where
  handle : Nat
  size : Int
  scaleX : Int
  skewX : Int
  edging : Nat
  subpixel : Bool
  embolden : Bool
  deriving DecidableEq

/-- `ShapedTextSignature.Equals`: font signature plus the three feature strings. -/
def shapedEq (a b : FontSig × Option String × Option String × Option String) : Bool := decide (a = b)

theorem kerning_change_misses (f : FontSig) (s l : Option String) :
    shapedEq (f, s, some "none", l) (f, s, some "auto", l) = false := by simp [shapedEq]
theorem font_size_change_misses (f : FontSig) (rest : Option String × Option String × Option String) (h : f.size ≠ 5) :
    shapedEq (f, rest) ({ f with size := 5 }, rest) = false := by
  simp [shapedEq]; intro he; rw [he] at h; exact h rfl

/-- `SmallPolyPathCacheKey` constructor: absent fourth point is (0, 0). -/
def fourth (ps : List (Int × Int)) : Int × Int := if ps.length > 3 then ps.getD 3 (0, 0) else (0, 0)

theorem triangle_fourth_zero (a b c : Int × Int) : fourth [a, b, c] = (0, 0) := rfl

/-- The `Equals(object)` overloads: only a boxed key of the same type can be equal. -/
def boxedEq {α : Type} [DecidableEq α] (a : α) (o : Option α) : Bool :=
  match o with
  | some b => decide (a = b)
  | none => false

theorem other_type_not_equal {α : Type} [DecidableEq α] (a : α) : boxedEq a none = false := rfl
theorem boxed_self_equal {α : Type} [DecidableEq α] (a : α) : boxedEq a (some a) = true := by simp [boxedEq]
theorem boxed_matches_typed {α : Type} [DecidableEq α] (a b : α) : boxedEq a (some b) = decide (a = b) := rfl

theorem shaped_signature_boxed_other (a : FontSig × Option String) : boxedEq a none = false := rfl

/-- `FontSignature` constructor: captures the typeface handle and every font setting. -/
def signatureOf (handle : Nat) (size scaleX skewX : Int) (edging : Nat) (subpixel embolden : Bool) : FontSig :=
  ⟨handle, size, scaleX, skewX, edging, subpixel, embolden⟩

theorem signature_captures_handle (h : Nat) (a b c : Int) (e : Nat) (s m : Bool) :
    (signatureOf h a b c e s m).handle = h := rfl

/-- `SmallPolyPathCacheKey.Equals`: fill type, closure, count and all coordinates. -/
def polyKeyEq (a b : Nat × Bool × List (Int × Int)) : Bool := decide (a = b)

theorem fill_type_distinguishes_polys (c : Bool) (ps : List (Int × Int)) :
    polyKeyEq (0, c, ps) (1, c, ps) = false := by simp [polyKeyEq]

/-- `ShapedTextLayoutCacheKey.Equals`: text and signature. -/
theorem layout_key_text_matters (t u : String) (s : Nat) (h : t ≠ u) : (t, s) ≠ (u, s) := by
  intro he; exact h (Prod.mk.inj he).1

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.Caching.Part02.cs"
  let g := "src/Svg.Skia/SkiaModel.Caching.Part03.cs"
  let k := "src/Svg.Skia/SkiaModel.Caching.cs"
  let p1 := "src/Svg.Skia/SkiaModel.Caching.Part01.cs"
  [ ⟨``uncacheable_child_propagates, .impl, s, p1, "L545-L596", [], "Uncacheable children make colour filters uncacheable."⟩,
    ⟨``childless_combines, .impl, s, f, "L52-L106", [], "Leaf paints combine their own fields."⟩,
    ⟨``paint_shader_poisons, .impl, s, f, "L52-L106", [], "Uncacheable shaders make the paint uncacheable."⟩,
    ⟨``all_children_cacheable, .impl, s, f, "L108-L405", [], "Cacheable inputs give a combined revision."⟩,
    ⟨``unknown_filter_uncacheable, .impl, s, f, "L108-L405", [], "Unknown filters are uncacheable."⟩,
    ⟨``filter_input_poisons, .impl, s, f, "L108-L405", [], "Uncacheable inputs poison image filters."⟩,
    ⟨``empty_picture_cacheable, .impl, s, f, "L407-L453", [], "Empty pictures are cacheable."⟩,
    ⟨``bad_command_poisons_picture, .impl, s, f, "L407-L453", [], "Uncacheable commands poison pictures."⟩,
    ⟨``unknown_command_uncacheable, .impl, s, f, "L455-L592", [], "Unknown commands are uncacheable."⟩,
    ⟨``restore_command_cacheable, .impl, s, f, "L455-L592", [], "Restore commands are cacheable."⟩,
    ⟨``missing_paint_zero, .impl, s, g, "L13-L28", [], "Missing paints add 0."⟩,
    ⟨``uncacheable_paint_fails, .impl, s, g, "L13-L28", [], "Uncacheable paints fail the parent."⟩,
    ⟨``render_paint_missing_colour, .impl, s, g, "L30-L60", [], "Missing colours are transparent."⟩,
    ⟨``complex_paint_fresh_when_not_caching, .memory, s, g, "L62-L100", [], "Complex paints are not cached outside repeated pictures."⟩,
    ⟨``simple_paint_always_keyed, .perf, s, g, "L62-L100", [], "Simple paints are always cached."⟩,
    ⟨``matching_live_entry_hit, .perf, s, g, "L102-L133", [], "Matching live entries are reused."⟩,
    ⟨``stale_entry_recreated, .impl, s, g, "L135-L166", [], "Stale entries are recreated."⟩,
    ⟨``disposed_entry_recreated, .memory, s, g, "L168-L199", [], "Disposed entries are recreated."⟩,
    ⟨``uncacheable_fresh, .impl, s, g, "L201-L232", [], "Uncacheable objects are converted fresh."⟩,
    ⟨``object_cache_first, .perf, s, g, "L234-L277", [], "The object cache is checked first."⟩,
    ⟨``shared_polygon_reused, .perf, s, g, "L234-L277", [], "Equal small polygons share a native path."⟩,
    ⟨``disposed_value_converted, .memory, s, g, "L234-L277", [], "Disposed shared paths are rebuilt."⟩,
    ⟨``registered_picture_reused, .perf, s, g, "L303-L340", [], "Registered pictures are reused."⟩,
    ⟨``miss_without_create_fails, .impl, s, g, "L342-L388", [], "Misses fail without createIfMissing."⟩,
    ⟨``uncacheable_picture_not_reusable, .impl, s, g, "L342-L388", [], "Uncacheable pictures are not reusable."⟩,
    ⟨``unregister_null_noop, .impl, s, g, "L414-L425", [], "Unregistering null does nothing."⟩,
    ⟨``unregister_removes, .memory, s, g, "L414-L425", [], "Unregistered pictures are dropped."⟩,
    ⟨``triangle_fourth_zero, .impl, s, k, "L195-L208", [], "Triangle keys zero the fourth point."⟩,
    ⟨``font_size_change_misses, .impl, s, k, "L159-L168", [], "Font signatures compare the size."⟩,
    ⟨``other_type_not_equal, .impl, s, k, "L108-L111", [], "Keys never equal other types."⟩,
    ⟨``signature_captures_handle, .impl, s, k, "L140-L149", [], "Font signatures capture the typeface handle."⟩,
    ⟨``boxed_self_equal, .impl, s, k, "L170-L173", [], "Boxed signatures equal themselves."⟩,
    ⟨``fill_type_distinguishes_polys, .impl, s, k, "L222-L235", [], "Polygon keys compare the fill type."⟩,
    ⟨``shaped_signature_boxed_other, .impl, s, k, "L301-L304", [], "Shaped signatures never equal other types."⟩,
    ⟨``boxed_matches_typed, .impl, s, k, "L237-L240", [], "Boxed equality agrees with typed equality."⟩,
    ⟨``kerning_change_misses, .impl, s, k, "L293-L316", ["property.kerning"], "Shaped text signatures compare font-kerning."⟩,
    ⟨``layout_key_text_matters, .impl, s, k, "L344-L353", [], "Layout keys compare the text."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelRenderCaches
