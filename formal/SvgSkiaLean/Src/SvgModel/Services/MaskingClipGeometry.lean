import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/MaskingService.cs — visibility and clip-path geometry

  `CanDraw` requires `visibility` and `display` to allow rendering (SVG 1.1 §11.5, §14.3.5: a
  `display:none` child does not contribute to a clip path). `GetClipPath` turns the children of
  a `clipPath` into path clips: basic shapes and paths contribute their geometry, `text` its
  bounds, `use` the referenced element (not symbols, not recursive references). A `clipPath`
  without any geometry clips everything (an empty path clip is added). `clipPathUnits =
  objectBoundingBox` maps the unit square onto the bounds. The legacy comma form of `clip:
  rect(…)` takes offsets from each side, and `auto` / `px` edges are resolved per edge.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.MaskingClipGeometry

/-! ## CanDraw (L12-L16), IsVisible (L18-L21), IsDisplayRendered (L23-L27) -/

def isVisible (ignoreVisibility visible : Bool) : Bool := ignoreVisibility || visible

def isDisplayRendered (ignoreDisplay displayNone : Bool) : Bool := ignoreDisplay || !displayNone

def canDraw (ignV ignD visible displayNone : Bool) : Bool := isVisible ignV visible && isDisplayRendered ignD displayNone

theorem hidden_not_visible : isVisible false false = false := rfl

theorem display_none_not_rendered : isDisplayRendered false true = false := rfl

theorem can_draw_ignored (v d : Bool) : canDraw true true v d = true := rfl

theorem can_draw_needs_both (v d : Bool) : canDraw false false v d = (v && !d) := by cases v <;> cases d <;> rfl

/-! ## GetClipPath for elements (L56-L295) and collections (L306-L320) -/

/-- Clip children: a shape with its path (null when not renderable), text, `use` of a target
    (`none` when unresolved, recursive or a symbol), anything else. Each carries `drawable`. -/
inductive El where
  | shape (drawable : Bool) (path : Option Nat)
  | text (drawable : Bool)
  | use (drawable : Bool) (target : Option El)
  | other

/-- Path clips contributed by one element; `bounds` stands for the text's bounding rectangle. -/
def clipsOf (bounds : Nat) : El → List Nat
  | .shape d p => if d then p.toList else []
  | .text d => if d then [bounds] else []
  | .use d t =>
    if !d then []
    else match t with
      | none => []
      | some e => clipsOf bounds e
  | .other => []

theorem hidden_shape_no_clip (b : Nat) (p : Option Nat) : clipsOf b (.shape false p) = [] := rfl

theorem null_path_no_clip (b : Nat) : clipsOf b (.shape true none) = [] := rfl

theorem text_clips_bounds (b : Nat) : clipsOf b (.text true) = [b] := rfl

theorem use_forwards_target (b : Nat) (e : El) : clipsOf b (.use true (some e)) = clipsOf b e := rfl

theorem unresolved_use_no_clip (b : Nat) : clipsOf b (.use true none) = [] := rfl

def clipsOfCollection (bounds : Nat) (children : List El) : List Nat := children.flatMap (clipsOf bounds)

theorem collection_skips_hidden (b : Nat) (p : Option Nat) (rest : List El) :
    clipsOfCollection b (.shape false p :: rest) = clipsOfCollection b rest := by
  simp [clipsOfCollection, clipsOf]

theorem collection_concat (b : Nat) (xs ys : List El) :
    clipsOfCollection b (xs ++ ys) = clipsOfCollection b xs ++ clipsOfCollection b ys := by
  simp [clipsOfCollection]

/-! ## HasClipGeometry (L398-L412) and the empty clip path (L355-L396) -/

/-- A clip chain: local path-clip count, then the clip it references. -/
inductive Chain where
  | none
  | node (count : Nat) (next : Chain)

def hasClipGeometry : Chain → Bool
  | .none => false
  | .node n next => decide (0 < n) || hasClipGeometry next

theorem has_geometry_null : hasClipGeometry .none = false := rfl

theorem has_geometry_nested (n : Nat) (next : Chain) (h : hasClipGeometry next = true) :
    hasClipGeometry (.node n next) = true := by simp [hasClipGeometry, h]

/-- After compiling the children: with no clips and no referenced geometry, one empty path is
    added so the clip path removes everything. Result: number of path clips, and whether the
    added one is the empty path. -/
def finishClipPath (clips : Nat) (ref : Chain) : Nat × Bool :=
  if clips = 0 && !hasClipGeometry ref then (1, true) else (clips, false)

theorem empty_clip_path_clips_all : finishClipPath 0 .none = (1, true) := rfl

theorem clip_path_with_geometry_kept (n : Nat) (h : 0 < n) (r : Chain) : finishClipPath n r = (n, false) := by
  have : n ≠ 0 := by omega
  simp [finishClipPath, this]

/-! ## clipPathUnits (L322-L353, L355-L396) -/

/-- `Scale(w, h)` then `Translate(l, t)` then the clip path's own transform `f`. -/
def bboxTransform (f : Rat × Rat → Rat × Rat) (l t w h : Rat) (p : Rat × Rat) : Rat × Rat :=
  f (p.1 * w + l, p.2 * h + t)

theorem bbox_units_unit_square (l t w h : Rat) :
    bboxTransform id l t w h (0, 0) = (l, t) ∧ bboxTransform id l t w h (1, 1) = (l + w, t + h) := by
  simp [bboxTransform, Rat.zero_mul, Rat.one_mul, Rat.add_comm, Rat.add_zero]

/-- `GetClipPathClipPath`: nothing happens without a target (or one without children). -/
def clipPathClipPath {α : Type} (target : Option α) (compile : α → Nat) : Option Nat := target.map compile

theorem clip_path_clip_path_none {α : Type} (c : α → Nat) : clipPathClipPath none c = none := rfl

/-- `GetSvgVisualElementClipPath` (L414-L433). -/
def visualElementClipPath {α : Type} (clipPathRef : Bool) (recursive : Bool) (target : Option α) (compile : α → Nat) :
    Option Nat :=
  if !clipPathRef || recursive then none else target.map compile

theorem visual_clip_without_reference {α : Type} (r : Bool) (t : Option α) (c : α → Nat) :
    visualElementClipPath false r t c = none := rfl

theorem visual_clip_recursive {α : Type} (t : Option α) (c : α → Nat) : visualElementClipPath true true t c = none := rfl

/-! ## Legacy `clip: rect(t, r, b, l)` (L477-L490) and edges (L492-L507) -/

structure Rect where
  l : Rat
  t : Rat
  w : Rat
  h : Rat
  deriving DecidableEq

def legacyClipRect (bounds : Rect) (top right bottom left : Rat) : Rect :=
  ⟨bounds.l + left, bounds.t + top, max 0 (bounds.w - left - right), max 0 (bounds.h - top - bottom)⟩

theorem legacy_zero_offsets (b : Rect) (hw : 0 ≤ b.w) (hh : 0 ≤ b.h) : legacyClipRect b 0 0 0 0 = b := by
  obtain ⟨l, t, w, h⟩ := b
  simp only at hw hh
  have e1 : w - 0 - 0 = w := by grind
  have e2 : h - 0 - 0 = h := by grind
  simp only [legacyClipRect, e1, e2, Rat.add_zero, Rat.max_def, hw, hh, ite_true]

theorem legacy_size_nonneg (b : Rect) (t r bo l : Rat) :
    0 ≤ (legacyClipRect b t r bo l).w ∧ 0 ≤ (legacyClipRect b t r bo l).h := by
  simp only [legacyClipRect]; rw [Rat.max_def, Rat.max_def]; constructor <;> split <;> grind

def lower (s : List Char) : List Char := s.map Char.toLower

/-- `TryResolveClipEdge` on a trimmed value: `auto`, an optional `px` suffix, a number. -/
def resolveEdge (parse : List Char → Option Rat) (autoValue : Rat) (v : List Char) : Option Rat :=
  if lower v == "auto".toList then some autoValue
  else if (lower (v.drop (v.length - 2)) == "px".toList && decide (2 ≤ v.length)) = true then
    parse (v.take (v.length - 2))
  else parse v

theorem edge_auto (p : List Char → Option Rat) (a : Rat) : resolveEdge p a "AUTO".toList = some a := by
  have : (lower "AUTO".toList == "auto".toList) = true := by decide
  simp only [resolveEdge, this, ite_true]

theorem edge_px_stripped (p : List Char → Option Rat) (a : Rat) : resolveEdge p a "12PX".toList = p "12".toList := by
  have h1 : (lower "12PX".toList == "auto".toList) = false := by decide
  have h2 : (lower (("12PX".toList).drop ("12PX".toList.length - 2)) == "px".toList &&
      decide (2 ≤ "12PX".toList.length)) = true := by decide
  have h3 : ("12PX".toList).take ("12PX".toList.length - 2) = "12".toList := by decide
  simp only [resolveEdge, h1, h2, h3, ite_true, Bool.false_eq_true, ite_false]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/MaskingService"
  let f := "src/Svg.Model/Services/MaskingService.cs"
  [ ⟨``can_draw_ignored, .impl, s, f, "L12-L16", ["painting.VisibilityControl"], "Ignored attributes always draw."⟩,
    ⟨``can_draw_needs_both, .impl, s, f, "L12-L16", ["painting.VisibilityControl"], "Drawing needs visibility and display."⟩,
    ⟨``hidden_not_visible, .impl, s, f, "L18-L21", ["property.visibility"], "Hidden elements are invisible."⟩,
    ⟨``display_none_not_rendered, .impl, s, f, "L23-L27", ["property.display"], "display:none is not rendered."⟩,
    ⟨``hidden_shape_no_clip, .impl, s, f, "L56-L295", ["masking.ClippingPaths"], "Undrawable children add no clip."⟩,
    ⟨``null_path_no_clip, .impl, s, f, "L56-L295", ["masking.ClippingPaths"], "Shapes without a path add no clip."⟩,
    ⟨``text_clips_bounds, .impl, s, f, "L56-L295", ["masking.ClippingPaths"], "Text clips by its bounds."⟩,
    ⟨``use_forwards_target, .impl, s, f, "L56-L295", ["masking.ClippingPaths", "struct.UseElement"], "use clips by its target."⟩,
    ⟨``unresolved_use_no_clip, .impl, s, f, "L56-L295", ["struct.UseElement"], "Unresolved use adds no clip."⟩,
    ⟨``collection_skips_hidden, .impl, s, f, "L306-L320", ["masking.ClippingPaths"], "Hidden children are skipped."⟩,
    ⟨``collection_concat, .impl, s, f, "L306-L320", ["masking.ClippingPaths"], "Children contribute in order."⟩,
    ⟨``clip_path_clip_path_none, .impl, s, f, "L322-L353", ["property.clip-path"], "No referenced clipPath, no change."⟩,
    ⟨``bbox_units_unit_square, .impl, s, f, "L322-L353", ["attribute.clipPathUnits"], "objectBoundingBox maps the unit square."⟩,
    ⟨``empty_clip_path_clips_all, .impl, s, f, "L355-L396", ["masking.ClippingPaths"], "An empty clipPath clips everything."⟩,
    ⟨``clip_path_with_geometry_kept, .impl, s, f, "L355-L396", ["masking.ClippingPaths"], "Clip paths with geometry are kept."⟩,
    ⟨``has_geometry_null, .impl, s, f, "L398-L412", ["masking.ClippingPaths"], "A null clip has no geometry."⟩,
    ⟨``has_geometry_nested, .impl, s, f, "L398-L412", ["masking.ClippingPaths"], "Referenced geometry counts."⟩,
    ⟨``visual_clip_without_reference, .impl, s, f, "L414-L433", ["property.clip-path"], "No clip-path, no clip."⟩,
    ⟨``visual_clip_recursive, .impl, s, f, "L414-L433", ["property.clip-path"], "Recursive clip-paths are ignored."⟩,
    ⟨``legacy_zero_offsets, .impl, s, f, "L464-L477", ["property.clip"], "Zero offsets keep the bounds."⟩,
    ⟨``legacy_size_nonneg, .impl, s, f, "L464-L477", ["property.clip"], "Clip sizes are non-negative."⟩,
    ⟨``edge_auto, .impl, s, f, "L479-L494", ["property.clip"], "auto edges use the auto value."⟩,
    ⟨``edge_px_stripped, .impl, s, f, "L479-L494", ["property.clip"], "px suffixes are stripped."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.MaskingClipGeometry
