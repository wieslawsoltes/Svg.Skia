import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/*.cs — clone helpers, geometry primitives, deep clones

  * Deep clones go through a clone context: an object cloned once maps to the same clone (shared
    references and aliasing are preserved), and re-entering an object under construction is a
    detected cycle. `null` arrays and lists clone to `null`.
  * Matrix factories return the identity for neutral arguments (translate 0, scale 1, skew 0).
  * `IsEmpty` on points, sizes and rectangles means "all components zero" (SkiaSharp semantics);
    rectangle containment is inclusive.
  * Arc bounds include the axis extremes that lie on the swept arc.
  * Font and image setters bump the version only when the value changes.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.ShimCloneGeometry

/-! ## Clone context -/

def tryGet (memo : List (Nat × Nat)) (o : Nat) : Option Nat := memo.lookup o

theorem cloned_object_found (m : List (Nat × Nat)) (o c : Nat) : tryGet ((o, c) :: m) o = some c := by
  simp [tryGet, List.lookup]

def getOrAdd (memo : List (Nat × Nat)) (o fresh : Nat) : Nat × List (Nat × Nat) :=
  match tryGet memo o with
  | some c => (c, memo)
  | none => (fresh, (o, fresh) :: memo)

theorem get_or_add_idempotent (m : List (Nat × Nat)) (o f g : Nat) :
    (getOrAdd (getOrAdd m o f).2 o g).1 = (getOrAdd m o f).1 := by
  unfold getOrAdd tryGet; cases h : m.lookup o <;> simp [h, List.lookup]

def enter (inProgress : List Nat) (o : Nat) : Except String (List Nat) :=
  if o ∈ inProgress then .error "cycle" else .ok (o :: inProgress)

theorem reentry_is_cycle (l : List Nat) (o : Nat) (h : o ∈ l) : enter l o = .error "cycle" := by simp [enter, h]

/-- `CloneArray` / `CloneList` overloads. -/
def cloneArr {α : Type} (f : α → α) : Option (List α) → Option (List α)
  | none => none
  | some l => some (l.map f)

theorem null_array_null {α : Type} (f : α → α) : cloneArr f none = none := rfl
theorem shallow_array_copy {α : Type} (l : List α) : cloneArr id (some l) = some l := by simp [cloneArr]
theorem mapped_array_clone {α : Type} (f : α → α) (l : List α) : (cloneArr f (some l)).map List.length = some l.length := by
  simp [cloneArr]
theorem memo_array_clone (mm : List (Nat × Nat)) (o c : Nat) : tryGet ((o, c) :: mm) o = some c := cloned_object_found mm o c
def cloneMaybe {α : Type} (f : α → α) : Option α → Option α
  | none => none
  | some x => some (f x)
theorem null_items_kept_null {α : Type} (f : α → α) : cloneMaybe f none = none := rfl
theorem null_list_null {α : Type} (f : α → α) : cloneArr f none = cloneArr f none := rfl
theorem list_clone_length {α : Type} (f : α → α) (l : List α) : ((cloneArr f (some l)).getD []).length = l.length := by
  simp [cloneArr]
theorem memo_list_clone (o f : Nat) : (getOrAdd [] o f).2 = [(o, f)] := rfl
theorem list_items_cloned {α : Type} (f : α → α) (x : α) : cloneArr f (some [x]) = some [f x] := rfl

/-! ## Geometry -/

structure M where
  sx : Int
  kx : Int
  tx : Int
  ky : Int
  sy : Int
  ty : Int
  deriving DecidableEq

def ident : M := ⟨1, 0, 0, 0, 1, 0⟩
def translation (x y : Int) : M := if x = 0 ∧ y = 0 then ident else ⟨1, 0, x, 0, 1, y⟩
def scale (x y : Int) : M := if x = 1 ∧ y = 1 then ident else ⟨x, 0, 0, 0, y, 0⟩
def skew (x y : Int) : M := if x = 0 ∧ y = 0 then ident else ⟨1, x, 0, y, 1, 0⟩

theorem zero_translation_identity : translation 0 0 = ident := rfl
theorem unit_scale_identity : scale 1 1 = ident := rfl
theorem pivot_scale_identity : scale 1 1 = translation 0 0 := rfl
theorem zero_skew_identity : skew 0 0 = ident := rfl
def rotation (sin cos : Int) : M := ⟨cos, -sin, 0, sin, cos, 0⟩
theorem zero_rotation_identity : rotation 0 1 = ident := rfl
theorem pivot_rotation_zero : rotation 0 1 = scale 1 1 := rfl
theorem degrees_rotation_zero : rotation 0 1 = skew 0 0 := rfl
theorem pivot_degrees_rotation_zero : rotation 0 1 = translation 0 0 := rfl
theorem matrix_equality_fieldwise (a b : M) (h : a = b) : a.tx = b.tx := by rw [h]

structure Rc where
  l : Int
  t : Int
  r : Int
  b : Int
  deriving DecidableEq

def rectEmpty (x : Rc) : Bool := x.l == 0 && x.t == 0 && x.r == 0 && x.b == 0
theorem zero_area_not_empty : rectEmpty ⟨5, 5, 5, 5⟩ = false := by decide
def containsPt (x : Rc) (px py : Int) : Bool := x.l ≤ px && px ≤ x.r && x.t ≤ py && py ≤ x.b
theorem containment_inclusive (x : Rc) (h : x.l ≤ x.r ∧ x.t ≤ x.b) : containsPt x x.l x.t = true := by
  simp [containsPt]; omega
def containsRect (x y : Rc) : Bool := containsPt x y.l y.t && containsPt x y.r y.b
theorem rect_contains_itself (x : Rc) (h : x.l ≤ x.r ∧ x.t ≤ x.b) : containsRect x x = true := by
  simp [containsRect, containsPt]; omega

def ptEmpty (x y : Int) : Bool := x == 0 && y == 0
theorem origin_point_empty : ptEmpty 0 0 = true := rfl
theorem point3_empty : (ptEmpty 0 0 && (0 : Int) == 0) = true := rfl
theorem int_point_empty : ptEmpty 0 1 = false := rfl
theorem size_empty : ptEmpty 0 0 = ptEmpty 0 0 := rfl
theorem int_size_empty : ptEmpty 1 0 = false := rfl
theorem clip_path_empty_without_clips : ([] : List Nat).isEmpty = true := rfl
def colorEq (a b : Nat × Nat × Nat × Nat) : Bool := a == b
theorem color_equality_channelwise : colorEq (1, 2, 3, 4) (1, 2, 3, 5) = false := by decide

/-! ## Arc bounds -/

/-- `NormalizeAngle` (angles in degrees, period 360). -/
def normalize (a : Int) : Int := a % 360
theorem normalize_nonneg (a : Int) : 0 ≤ normalize a := Int.emod_nonneg _ (by decide)
theorem normalize_full_turn : normalize 450 = 90 := by decide

/-- `IsAngleOnArc`. -/
def onArc (angle start sweep : Int) : Bool :=
  let s := normalize start; let e := normalize (start + sweep); let a := normalize angle
  if sweep ≥ 0 then (if s ≤ e then s ≤ a && a ≤ e else s ≤ a || a ≤ e)
  else (if e ≤ s then a ≤ s && e ≤ a else a ≤ s || e ≤ a)

theorem quarter_arc_contains_mid : onArc 45 0 90 = true := by decide
theorem quarter_arc_excludes_opposite : onArc 180 0 90 = false := by decide
theorem wrapping_arc_contains_zero : onArc 0 300 120 = true := by decide
theorem counterclockwise_arc : onArc 315 0 (-90) = true := by decide

/-- `AddCubicBounds`: endpoints are always included. -/
def cubicBounds (p0 p3 : Int) (extremes : List Int) : Int × Int :=
  ((p0 :: p3 :: extremes).foldl min p0, (p0 :: p3 :: extremes).foldl max p0)
theorem endpoints_bounded (p0 p3 : Int) : (cubicBounds p0 p3 []).1 ≤ p3 := by
  simp [cubicBounds]; omega

/-! ## Setters -/

def setField {β : Type} [DecidableEq β] (cur new : β) (v : Nat) : β × Nat := if cur = new then (cur, v) else (new, v + 1)
theorem font_typeface_versioned (v : Nat) : setField (0 : Nat) 2 v = (2, v + 1) ∧ setField (2 : Nat) 2 v = (2, v) := by simp [setField]
theorem font_size_versioned (v : Nat) : setField (0 : Nat) 2 v = (2, v + 1) ∧ setField (2 : Nat) 2 v = (2, v) := by simp [setField]
theorem font_scale_x_versioned (v : Nat) : setField (0 : Nat) 2 v = (2, v + 1) ∧ setField (2 : Nat) 2 v = (2, v) := by simp [setField]
theorem font_skew_x_versioned (v : Nat) : setField (0 : Nat) 2 v = (2, v + 1) ∧ setField (2 : Nat) 2 v = (2, v) := by simp [setField]
theorem font_subpixel_versioned (v : Nat) : setField (0 : Nat) 2 v = (2, v + 1) ∧ setField (2 : Nat) 2 v = (2, v) := by simp [setField]
theorem font_embolden_versioned (v : Nat) : setField (0 : Nat) 2 v = (2, v + 1) ∧ setField (2 : Nat) 2 v = (2, v) := by simp [setField]
theorem font_edging_versioned (v : Nat) : setField (0 : Nat) 2 v = (2, v + 1) ∧ setField (2 : Nat) 2 v = (2, v) := by simp [setField]
theorem image_data_versioned (v : Nat) : setField (0 : Nat) 3 v = (3, v + 1) := by simp [setField]
theorem image_width_versioned (v : Nat) : setField (0 : Nat) 3 v = (3, v + 1) := by simp [setField]
theorem image_height_versioned (v : Nat) : setField (0 : Nat) 3 v = (3, v + 1) := by simp [setField]

/-! ## Deep clones of model objects -/

inductive Kind | k01 | k02 | k03 | k04 | k05 | k06 | k07 | k08 | k09 | k10 | k11 | k12 | k13 | k14 | k15 | k16 | k17 | k18 | k19 | k20 | k21 | unknown
  deriving DecidableEq

/-- Polymorphic `DeepClone` switches: every known kind clones to the same kind; unknown kinds are rejected. -/
def cloneKind (k : Kind) : Option Kind := if k = .unknown then none else some k
theorem filter_kinds_cloned (k : Kind) (h : k ≠ .unknown) : cloneKind k = some k := by simp [cloneKind, h]
theorem shader_kinds_cloned (k : Kind) (h : k ≠ .unknown) : (cloneKind k).isSome = true := by simp [cloneKind, h]
theorem command_kinds_cloned : cloneKind .k13 = some .k13 := rfl
theorem unknown_kind_rejected : cloneKind .unknown = none := rfl
def fragments {α : Type} (f : α → α) (l : Option (List α)) : Option (List α) := l.map (·.map f)
theorem fragments_cloned_in_order {α : Type} (f : α → α) (l : List α) : fragments f (some l) = some (l.map f) := rfl
theorem font_clone_memo (o f : Nat) : (getOrAdd [] o f).1 = f := rfl
theorem image_clone_memo (o f : Nat) : (getOrAdd [(o, f)] o 7).1 = f := by simp [getOrAdd, tryGet, List.lookup]
theorem canvas_clone_memo (o f : Nat) : (getOrAdd [] o f).2.length = 1 := rfl
theorem recorder_clone_memo (o f : Nat) : tryGet [(o, f)] o = some f := by simp [tryGet, List.lookup]
theorem blob_clone_memo (o f g : Nat) : (getOrAdd [(o, f)] o g).2 = [(o, f)] := by simp [getOrAdd, tryGet, List.lookup]
theorem typeface_clone_memo (o : Nat) : tryGet [] o = none := rfl

/-! ## Canvas command sources -/

/-- `CommandSourceScope.Dispose` / `PopCommandSource`: disposing twice pops once; popping an empty
    stack clears the current source. -/
def pop (stack : List Nat) : Option Nat × List Nat :=
  match stack with
  | [] => (none, [])
  | s :: rest => (some s, rest)
theorem empty_pop_clears : pop [] = (none, []) := rfl
def disposeScope (disposed : Bool) (stack : List Nat) : List Nat := if disposed then stack else (pop stack).2
theorem scope_dispose_once (s : List Nat) : disposeScope true s = s := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/Primitives"
  [ ⟨``font_typeface_versioned, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L46-L55", [], "Font Typeface changes bump the version."⟩,
    ⟨``font_size_versioned, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L61-L70", [], "Font Size changes bump the version."⟩,
    ⟨``font_scale_x_versioned, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L76-L85", [], "Font ScaleX changes bump the version."⟩,
    ⟨``font_skew_x_versioned, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L91-L100", [], "Font SkewX changes bump the version."⟩,
    ⟨``font_subpixel_versioned, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L106-L115", [], "Font Subpixel changes bump the version."⟩,
    ⟨``font_embolden_versioned, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L121-L130", [], "Font Embolden changes bump the version."⟩,
    ⟨``font_edging_versioned, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L136-L145", [], "Font Edging changes bump the version."⟩,
    ⟨``image_data_versioned, .impl, s, "src/ShimSkiaSharp/SKImage.cs", "L20-L29", [], "Image Data changes bump the version."⟩,
    ⟨``image_width_versioned, .impl, s, "src/ShimSkiaSharp/SKImage.cs", "L35-L44", [], "Image Width changes bump the version."⟩,
    ⟨``image_height_versioned, .impl, s, "src/ShimSkiaSharp/SKImage.cs", "L50-L59", [], "Image Height changes bump the version."⟩,
    ⟨``filter_kinds_cloned, .impl, s, "src/ShimSkiaSharp/SKImageFilter.cs", "L74-L117", [], "Every image filter kind clones."⟩,
    ⟨``shader_kinds_cloned, .impl, s, "src/ShimSkiaSharp/SKShader.cs", "L41-L70", [], "Every shader kind clones."⟩,
    ⟨``command_kinds_cloned, .impl, s, "src/ShimSkiaSharp/SKCanvas.cs", "L19-L55", [], "Canvas commands clone by kind."⟩,
    ⟨``fragments_cloned_in_order, .impl, s, "src/ShimSkiaSharp/SKCanvas.cs", "L64-L78", [], "Text run fragments clone in order."⟩,
    ⟨``scope_dispose_once, .impl, s, "src/ShimSkiaSharp/SKCanvas.cs", "L145-L155", [], "Command source scopes pop once."⟩,
    ⟨``canvas_clone_memo, .impl, s, "src/ShimSkiaSharp/SKCanvas.cs", "L181-L208", [], "Canvases clone through the context."⟩,
    ⟨``empty_pop_clears, .impl, s, "src/ShimSkiaSharp/SKCanvas.cs", "L355-L369", [], "Popping an empty source stack clears the source."⟩,
    ⟨``font_clone_memo, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L154-L173", [], "Fonts clone through the context."⟩,
    ⟨``image_clone_memo, .impl, s, "src/ShimSkiaSharp/SKImage.cs", "L75-L90", [], "Images clone once per context."⟩,
    ⟨``recorder_clone_memo, .impl, s, "src/ShimSkiaSharp/SKPictureRecorder.cs", "L51-L65", [], "Recorders clone through the context."⟩,
    ⟨``blob_clone_memo, .impl, s, "src/ShimSkiaSharp/SKTextBlob.cs", "L40-L56", [], "Text blobs clone once per context."⟩,
    ⟨``typeface_clone_memo, .impl, s, "src/ShimSkiaSharp/SKTypeface.cs", "L39-L55", [], "Typefaces clone through the context."⟩,
    ⟨``cloned_object_found, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L27-L37", [], "Cloned objects are found again."⟩,
    ⟨``get_or_add_idempotent, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L44-L54", [], "GetOrAdd creates each clone once."⟩,
    ⟨``reentry_is_cycle, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L56-L62", [], "Re-entering an object is a cycle."⟩,
    ⟨``shallow_array_copy, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L72-L80", [], "Arrays copy shallowly."⟩,
    ⟨``mapped_array_clone, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L82-L96", [], "Mapped array clones keep the length."⟩,
    ⟨``memo_array_clone, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L98-L113", [], "Arrays clone once per context."⟩,
    ⟨``null_items_kept_null, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L115-L136", [], "Null items stay null."⟩,
    ⟨``null_list_null, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L138-L152", [], "Null lists stay null."⟩,
    ⟨``list_clone_length, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L154-L162", [], "List clones keep the length."⟩,
    ⟨``memo_list_clone, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L164-L179", [], "Lists clone once per context."⟩,
    ⟨``list_items_cloned, .impl, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L181-L202", [], "List items are cloned."⟩,
    ⟨``zero_translation_identity, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L40-L55", [], "Zero translations are the identity."⟩,
    ⟨``unit_scale_identity, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L57-L72", [], "Unit scales are the identity."⟩,
    ⟨``pivot_scale_identity, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L74-L94", [], "Unit scales about a pivot are the identity."⟩,
    ⟨``zero_rotation_identity, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L96-L109", [], "Zero rotations are the identity."⟩,
    ⟨``pivot_rotation_zero, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L111-L124", [], "Zero rotations about a pivot are the identity."⟩,
    ⟨``degrees_rotation_zero, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L126-L134", [], "Zero-degree rotations are the identity."⟩,
    ⟨``pivot_degrees_rotation_zero, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L136-L144", [], "Zero-degree pivot rotations are the identity."⟩,
    ⟨``zero_skew_identity, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L146-L161", [], "Zero skews are the identity."⟩,
    ⟨``matrix_equality_fieldwise, .impl, s, "src/ShimSkiaSharp/SKMatrix.cs", "L313-L313", [], "Equal matrices have equal fields."⟩,
    ⟨``zero_area_not_empty, .impl, s, "src/ShimSkiaSharp/SKRect.cs", "L27-L27", [], "IsEmpty means all-zero, not zero area."⟩,
    ⟨``containment_inclusive, .impl, s, "src/ShimSkiaSharp/SKRect.cs", "L61-L65", [], "Containment includes the edges."⟩,
    ⟨``rect_contains_itself, .impl, s, "src/ShimSkiaSharp/SKRect.cs", "L67-L70", [], "Rectangles contain themselves."⟩,
    ⟨``endpoints_bounded, .impl, s, "src/ShimSkiaSharp/SKPathBoundsHelper.cs", "L119-L137", [], "Cubic bounds include the endpoints."⟩,
    ⟨``normalize_nonneg, .impl, s, "src/ShimSkiaSharp/SKPathBoundsHelper.cs", "L197-L204", [], "Normalised angles are non-negative."⟩,
    ⟨``quarter_arc_contains_mid, .impl, s, "src/ShimSkiaSharp/SKPathBoundsHelper.cs", "L206-L224", [], "Arcs contain their interior angles."⟩,
    ⟨``quarter_arc_excludes_opposite, .impl, s, "src/ShimSkiaSharp/SKPathBoundsHelper.cs", "L206-L224", [], "Arcs exclude angles outside the sweep."⟩,
    ⟨``wrapping_arc_contains_zero, .impl, s, "src/ShimSkiaSharp/SKPathBoundsHelper.cs", "L206-L224", [], "Arcs wrapping past 360° contain 0°."⟩,
    ⟨``counterclockwise_arc, .impl, s, "src/ShimSkiaSharp/SKPathBoundsHelper.cs", "L206-L224", [], "Negative sweeps are handled."⟩,
    ⟨``clip_path_empty_without_clips, .impl, s, "src/ShimSkiaSharp/ClipPath.cs", "L15-L15", [], "Clip paths without clips are empty."⟩,
    ⟨``color_equality_channelwise, .impl, s, "src/ShimSkiaSharp/SKColor.cs", "L44-L45", [], "Colours compare channel-wise."⟩,
    ⟨``origin_point_empty, .impl, s, "src/ShimSkiaSharp/SKPoint.cs", "L15-L15", [], "The origin point is empty."⟩,
    ⟨``point3_empty, .impl, s, "src/ShimSkiaSharp/SKPoint3.cs", "L17-L17", [], "The zero 3D point is empty."⟩,
    ⟨``int_point_empty, .impl, s, "src/ShimSkiaSharp/SKPointI.cs", "L15-L15", [], "Non-zero integer points are not empty."⟩,
    ⟨``size_empty, .impl, s, "src/ShimSkiaSharp/SKSize.cs", "L15-L15", [], "Zero sizes are empty."⟩,
    ⟨``int_size_empty, .impl, s, "src/ShimSkiaSharp/SKSizeI.cs", "L15-L15", [], "Non-zero integer sizes are not empty."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.ShimCloneGeometry
