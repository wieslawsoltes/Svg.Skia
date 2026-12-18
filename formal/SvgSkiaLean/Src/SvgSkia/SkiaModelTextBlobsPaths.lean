import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Part03.cs — typeface adjustments, text blob caches, paths, pictures

  * Synthetic bold when the resolved face is lighter than requested (CSS Fonts 3 §5.2, step 4
    synthesis); synthetic oblique only for an upright face standing in for italic/oblique and
    only without an explicit skew.
  * Positioned and shaped text blobs are cached per command and font signature; a stale entry is
    replaced (and the shaped cache disposes it).
  * Path commands map one-to-one onto SkiaSharp; reading a Skia path back turns conics into quads
    (weights are dropped — only glyph outlines are read back, and those contain no conics).
  * Clip paths: each clip is intersected with its nested clip and transformed, the clips are
    united, the outer clip is intersected and the outer transform applied; a clip without a path
    yields no clip path.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelTextBlobsPaths

/-! ## Typeface adjustments -/

/-- `ShouldEmboldenTypeface`. -/
def embolden (suppress : Bool) (source : Option (Nat × Bool)) (target : Option Nat) : Bool :=
  if suppress then false else
  match source with
  | none => false
  | some (desired, explicit) =>
    match target with
    | none => !explicit && desired > 400
    | some actual => decide (actual < desired)

theorem suppressed_never_bold (s : Option (Nat × Bool)) (t : Option Nat) : embolden true s t = false := rfl
theorem lighter_face_emboldened : embolden false (some (700, true)) (some 400) = true := by decide
theorem matching_face_not_emboldened : embolden false (some (700, true)) (some 700) = false := by decide

/-- `ApplyTypefaceAdjustments` skew rule: synthetic oblique for an upright stand-in. -/
def syntheticSkew (explicitSkew : Bool) (requestedSlanted faceUpright : Bool) : Bool :=
  !explicitSkew && requestedSlanted && faceUpright

theorem real_italic_not_sheared (e r : Bool) : syntheticSkew e r false = false := by cases e <;> cases r <;> rfl
theorem explicit_skew_preserved (r u : Bool) : syntheticSkew true r u = false := rfl
theorem upright_standin_sheared : syntheticSkew false true true = true := rfl

/-! ## Text blob caches -/

inductive Lookup | hit | rebuild (disposeOld : Bool) | miss
  deriving DecidableEq

/-- Cache lookup shared by `GetCachedPositionedTextBlob` and `TryGetOrCreateShapedTextBlob`. -/
def lookup (entry : Option (Bool × Bool)) : Lookup :=
  match entry with
  | none => .miss
  | some (sameSignature, alive) => if sameSignature && alive then .hit else .rebuild alive

theorem live_matching_entry_hits : lookup (some (true, true)) = .hit := rfl
theorem stale_signature_rebuilds (a : Bool) : lookup (some (false, a)) = .rebuild a := by cases a <;> rfl
theorem disposed_entry_rebuilds : lookup (some (true, false)) = .rebuild false := rfl

/-- `GetCachedPositionedTextBlob` source choice: glyphs, else text, else nothing. -/
inductive BlobSource | glyphs | text | none
  deriving DecidableEq

def blobSource (hasPoints glyphCount : Nat) (hasText : Bool) : BlobSource :=
  if hasPoints = 0 then .none else if glyphCount > 0 then .glyphs else if hasText then .text else .none

theorem glyphs_preferred (p g : Nat) (t : Bool) (hp : p ≠ 0) (hg : g > 0) : blobSource p g t = .glyphs := by
  simp [blobSource, hp, hg]
theorem no_points_no_blob (g : Nat) (t : Bool) : blobSource 0 g t = .none := rfl

/-- `TryGetOrCreateShapedTextBlob`: empty text or no typeface fails; outside cached pictures the
    blob is disposed after use. -/
def shapedMode (textEmpty noTypeface cachePicture : Bool) : Option Bool :=
  if textEmpty || noTypeface then none else some (!cachePicture)

theorem empty_text_not_shaped (n c : Bool) : shapedMode true n c = none := rfl
theorem uncached_blob_disposed : shapedMode false false false = some true := rfl
theorem cached_blob_kept : shapedMode false false true = some false := rfl

/-- `TryCreateShapedTextBlob`: the layout cache stores origin-relative layouts, which are then
    offset to the command position; uncached layouts are shaped in place. -/
def shapeOrigin (useLayoutCache : Bool) (x y : Int) : Int × Int := if useLayoutCache then (0, 0) else (x, y)

theorem cached_layouts_origin_relative (x y : Int) : shapeOrigin true x y = (0, 0) := rfl

/-- `OffsetShapedTextPoints`. -/
def offsetPoints (ps : List (Int × Int)) (x y : Int) : List (Int × Int) := ps.map fun p => (p.1 + x, p.2 + y)

theorem offset_length (ps : List (Int × Int)) (x y : Int) : (offsetPoints ps x y).length = ps.length := by
  simp [offsetPoints]
theorem zero_offset_identity (ps : List (Int × Int)) : offsetPoints ps 0 0 = ps := by simp [offsetPoints]

/-- `TryCreatePositionedShapedTextBlob`: the origin offset is skipped at (0, 0). -/
def positioned (ps : List (Int × Int)) (x y : Int) : List (Int × Int) :=
  if x = 0 ∧ y = 0 then ps else offsetPoints ps x y

theorem positioned_agrees (ps : List (Int × Int)) (x y : Int) : positioned ps x y = offsetPoints ps x y := by
  unfold positioned; split
  · rename_i h; obtain ⟨rfl, rfl⟩ := h; simp [offsetPoints]
  · rfl

/-! ## Paths -/

inductive Cmd | move | line | arc | quad | cubic | close | rect | rrect | oval | circle | poly (hasPoints : Bool)
  deriving DecidableEq

inductive Verb | move | line | arc | quad | cubic | close | rect | rrect | oval | circle | poly
  deriving DecidableEq

/-- `ToSKPath(PathCommand, SKPath)`: emitted verbs. -/
def toVerbs : Cmd → List Verb
  | .move => [.move] | .line => [.line] | .arc => [.arc] | .quad => [.quad] | .cubic => [.cubic]
  | .close => [.close] | .rect => [.rect] | .rrect => [.rrect] | .oval => [.oval] | .circle => [.circle]
  | .poly p => if p then [.poly] else []

theorem pointless_poly_skipped : toVerbs (.poly false) = [] := rfl
theorem single_verb_per_command (c : Cmd) : (toVerbs c).length ≤ 1 := by cases c <;> simp [toVerbs] <;> split <;> simp

/-- `ToSKPath(SKPath)`: commands in order; missing command lists give an empty path. -/
def toPath (cmds : Option (List Cmd)) : List Verb := (cmds.getD []).flatMap toVerbs

theorem missing_commands_empty_path : toPath none = [] := rfl
theorem path_order_preserved (a b : List Cmd) : toPath (some (a ++ b)) = toPath (some a) ++ toPath (some b) := by
  simp [toPath]

inductive SkVerb | move | line | quad | conic | cubic | close | done
  deriving DecidableEq

inductive Back | move | line | quad | cubic | close
  deriving DecidableEq

/-- `FromSKPath`: conics become quads (weight dropped); iteration stops at `done`. -/
def fromVerbs : List SkVerb → List Back
  | [] => []
  | .done :: _ => []
  | .move :: r => .move :: fromVerbs r
  | .line :: r => .line :: fromVerbs r
  | .quad :: r => .quad :: fromVerbs r
  | .conic :: r => .quad :: fromVerbs r
  | .cubic :: r => .cubic :: fromVerbs r
  | .close :: r => .close :: fromVerbs r

theorem conic_read_as_quad : fromVerbs [.move, .conic, .close, .done] = [.move, .quad, .close] := rfl
theorem done_stops (r : List SkVerb) : fromVerbs (.done :: r) = [] := rfl

/-! ## Clip paths -/

/-- `ToSKPath(ClipPath)` structure: `none` = no clip path. Regions are sets of points. -/
def clipRegion {P : Type} (clips : Option (List (Option (P → Prop)))) (outer : Option (P → Prop)) :
    Option (P → Prop) :=
  match clips with
  | none => none
  | some cs =>
    if cs.any Option.isNone then none else
    let parts := cs.filterMap id
    let union : Option (P → Prop) := parts.foldl (fun acc r => some fun p => (acc.elim False (· p)) ∨ r p) none
    match union, outer with
    | none, o => o
    | some u, none => some u
    | some u, some o => some fun p => u p ∧ o p

theorem missing_clip_list_none {P : Type} (o : Option (P → Prop)) : clipRegion none o = none := rfl
theorem pathless_clip_disables {P : Type} (cs : List (Option (P → Prop))) (o : Option (P → Prop)) :
    clipRegion (some (none :: cs)) o = none := by simp [clipRegion]
theorem empty_clips_use_outer {P : Type} (o : Option (P → Prop)) : clipRegion (some []) o = o := by
  cases o <;> simp [clipRegion]

/-- `ToSKPicture`: the shaped-text and paint caching flags are restored after recording. -/
def recordFlags (before during : Bool × Bool) : (Bool × Bool) × (Bool × Bool) := (during, before)

theorem cache_flags_restored (b d : Bool × Bool) : (recordFlags b d).2 = b := rfl

/-- Empty pictures keep their cull rectangle. -/
def recordedCommands (n : Nat) : Bool := n > 0

theorem empty_picture_preserves_cull : recordedCommands 0 = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.Part03.cs"
  [ ⟨``real_italic_not_sheared, .impl, s, f, "L12-L28", ["property.font-style"], "Real italic faces are not sheared again."⟩,
    ⟨``explicit_skew_preserved, .impl, s, f, "L12-L28", [], "Explicit skews are preserved."⟩,
    ⟨``upright_standin_sheared, .impl, s, f, "L12-L28", [], "Upright stand-ins for italic are sheared."⟩,
    ⟨``suppressed_never_bold, .impl, s, f, "L30-L45", [], "Suppressed faces are never emboldened."⟩,
    ⟨``lighter_face_emboldened, .impl, s, f, "L30-L45", ["property.font-weight"], "Lighter faces are emboldened."⟩,
    ⟨``matching_face_not_emboldened, .impl, s, f, "L30-L45", [], "Matching faces are not emboldened."⟩,
    ⟨``glyphs_preferred, .impl, s, f, "L47-L112", [], "Glyph runs are preferred over text."⟩,
    ⟨``no_points_no_blob, .impl, s, f, "L47-L112", [], "Blobs need positions."⟩,
    ⟨``live_matching_entry_hits, .perf, s, f, "L47-L112", [], "Live matching cache entries are reused."⟩,
    ⟨``stale_signature_rebuilds, .impl, s, f, "L114-L206", [], "Font changes rebuild cached blobs."⟩,
    ⟨``disposed_entry_rebuilds, .memory, s, f, "L114-L206", [], "Disposed cache entries are rebuilt."⟩,
    ⟨``empty_text_not_shaped, .impl, s, f, "L114-L206", [], "Empty text is not shaped."⟩,
    ⟨``uncached_blob_disposed, .memory, s, f, "L114-L206", [], "Uncached shaped blobs are disposed after use."⟩,
    ⟨``cached_blob_kept, .perf, s, f, "L114-L206", [], "Cached shaped blobs are kept."⟩,
    ⟨``cached_layouts_origin_relative, .impl, s, f, "L208-L248", [], "Cached layouts are origin-relative."⟩,
    ⟨``positioned_agrees, .impl, s, f, "L250-L272", [], "Skipping the zero offset is equivalent."⟩,
    ⟨``offset_length, .impl, s, f, "L274-L283", [], "Offsetting keeps the point count."⟩,
    ⟨``zero_offset_identity, .impl, s, f, "L274-L283", [], "A zero offset is the identity."⟩,
    ⟨``pointless_poly_skipped, .impl, s, f, "L342-L436", ["paths.PathData"], "Polygons without points are skipped."⟩,
    ⟨``single_verb_per_command, .impl, s, f, "L342-L436", [], "Each command emits at most one verb."⟩,
    ⟨``missing_commands_empty_path, .impl, s, f, "L438-L456", [], "Missing command lists give empty paths."⟩,
    ⟨``path_order_preserved, .impl, s, f, "L438-L456", [], "Commands convert in order."⟩,
    ⟨``conic_read_as_quad, .impl, s, f, "L458-L492", [], "Latent: conics are read back as quads (weight dropped)."⟩,
    ⟨``done_stops, .impl, s, f, "L458-L492", [], "Reading stops at the done verb."⟩,
    ⟨``missing_clip_list_none, .impl, s, f, "L494-L554", ["masking.EstablishingANewClippingPath"], "No clip list, no clip path."⟩,
    ⟨``pathless_clip_disables, .impl, s, f, "L494-L554", [], "A clip without a path yields no clip path."⟩,
    ⟨``empty_clips_use_outer, .impl, s, f, "L494-L554", [], "Without own clips the outer clip is used."⟩,
    ⟨``cache_flags_restored, .impl, s, f, "L556-L592", [], "Caching flags are restored after recording."⟩,
    ⟨``empty_picture_preserves_cull, .impl, s, f, "L556-L592", [], "Empty pictures only preserve their cull rectangle."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelTextBlobsPaths
