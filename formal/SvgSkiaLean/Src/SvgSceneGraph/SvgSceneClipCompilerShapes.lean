import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneClipCompiler.cs — clipPath compilation and CSS basic shapes

  `CompileClipPath`, `CompileBasicShapeClipPath`, `PopulateClipPath` (objectBoundingBox units
  scale then translate into the target bounds), `PopulateClipPathReference` (a referenced
  clipPath is visited once, so reference cycles stop), `GetReferenceUri` (`none`/`inherit`,
  `url(...)` and quotes), the basic-shape value checks (`TryGetBasicShapeClipPathValue`,
  `TryGetRawClipPathValue`, `TryGetTrimmedRange`, `StartsWithBasicShapeFunction`, `EqualsRange`,
  `StartsWithRange`), `TryCreateBasicShapePath`, `TrySplitBasicShape`, `FindMatchingParen`,
  `ResolveBasicShapeReferenceBox`, and the circle, ellipse and inset builders with their radius
  keywords.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerShapes

/-- `CompileClipPath`: conditional processing and some clip geometry are required. -/
def compile (passes hasGeometry : Bool) : Bool := passes && hasGeometry

theorem compile_conditional (g : Bool) : compile false g = false := rfl

/-- `CompileBasicShapeClipPath`: a basic-shape value that builds a path. -/
def compileBasic (value : Option String) (built : Bool) : Bool := value.isSome && built

theorem compile_basic_no_value (b : Bool) : compileBasic none b = false := rfl

/-- `PopulateClipPath`: objectBoundingBox maps the unit square onto the target bounds. -/
def bboxMap (left top width height : Rat) (p : Rat × Rat) : Rat × Rat := (p.1 * width + left, p.2 * height + top)

theorem bbox_unit_corner (l t w h : Rat) : bboxMap l t w h (1, 1) = (l + w, t + h) := by
  simp [bboxMap]; constructor <;> grind

theorem bbox_origin (l t w h : Rat) : bboxMap l t w h (0, 0) = (l, t) := by simp [bboxMap]; constructor <;> grind

/-- `PopulateClipPathReference`: references are followed once (cycle guard). -/
def follow (refs : Nat → Option Nat) : Nat → List Nat → Nat → List Nat
  | 0, visited, _ => visited
  | fuel + 1, visited, n =>
    match refs n with
    | none => visited
    | some r => if r ∈ visited then visited else follow refs fuel (r :: visited) r

theorem follow_cycle : follow (fun n => some (1 - n)) 10 [0] 0 = [1, 0] := by decide

theorem follow_no_reference (refs : Nat → Option Nat) (f : Nat) (v : List Nat) (n : Nat) (h : refs n = none) :
    follow refs (f + 1) v n = v := by simp [follow, h]

/-- `GetReferenceUri`: CSS keywords give no reference; `url()` and quotes are stripped. -/
def stripUrl (s : List Char) : List Char :=
  if s.take 4 = "url(".toList && s.getLast? = some ')' then (s.drop 4).dropLast else s

def stripQuotes (s : List Char) : List Char :=
  match s with
  | q :: rest => if (q = '\'' ∨ q = '"') ∧ rest.getLast? = some q then rest.dropLast else s
  | [] => []

def referenceUri (v : List Char) : Option (List Char) :=
  if v = "none".toList || v = "inherit".toList then none
  else let r := stripQuotes (stripUrl v); if r.isEmpty then none else some r

theorem reference_uri_vectors : referenceUri "url(#c)".toList = some "#c".toList ∧ referenceUri "none".toList = none ∧
    referenceUri "url('#c')".toList = some "#c".toList ∧ referenceUri "url()".toList = none := by decide

/-- `TryGetTrimmedRange`: blank values have no range. -/
def trimmed (s : List Char) : List Char := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

theorem trimmed_blank : trimmed "  ".toList = [] := by decide

/-- `TryGetRawClipPathValue`: present and non-empty. -/
def rawValue (v : Option String) : Option String := v.filter (!·.isEmpty)

theorem raw_value_empty : rawValue (some "") = none := rfl

/-- `EqualsRange` / `StartsWithRange` (ASCII case-insensitive). -/
def lower (s : List Char) : List Char := s.map Char.toLower

def equalsRange (s e : List Char) : Bool := s.length == e.length && lower s == lower e

def startsWithRange (s e : List Char) : Bool := e.length ≤ s.length && lower (s.take e.length) == lower e

theorem equals_range_case : equalsRange "NONE".toList "none".toList = true := by decide

theorem starts_with_range_short : startsWithRange "cir".toList "circle(".toList = false := by decide

/-- `StartsWithBasicShapeFunction`. -/
def basicShapeStart (s : List Char) : Bool :=
  ["circle(", "ellipse(", "inset(", "polygon(", "path("].any fun f => startsWithRange s f.toList

theorem basic_shape_start_vectors : basicShapeStart "Circle(5px)".toList = true ∧ basicShapeStart "url(#a)".toList = false := by
  decide

/-- `TryGetBasicShapeClipPathValue`: CSS-wide keywords and url references are not basic shapes. -/
def basicShapeValue (s : List Char) : Bool :=
  let t := trimmed s
  !t.isEmpty && !(["none", "inherit", "initial", "unset"].any fun k => equalsRange t k.toList) &&
    !startsWithRange t "url(".toList && t.head? != some '#' && basicShapeStart t

theorem basic_shape_value_vectors : basicShapeValue " inset(1px) ".toList = true ∧ basicShapeValue "unset".toList = false ∧
    basicShapeValue "#clip".toList = false := by decide

/-- `FindMatchingParen`: depth counting, ignoring quoted text. -/
def matchParen : List Char → Nat → Option Char → Nat → Option Nat
  | [], _, _, _ => none
  | c :: cs, depth, some q, i => if c = q then matchParen cs depth none (i + 1) else matchParen cs depth (some q) (i + 1)
  | c :: cs, depth, none, i =>
    if c = '\'' ∨ c = '"' then matchParen cs depth (some c) (i + 1)
    else if c = '(' then matchParen cs (depth + 1) none (i + 1)
    else if c = ')' then (if depth = 1 then some i else matchParen cs (depth - 1) none (i + 1))
    else matchParen cs depth none (i + 1)

theorem match_paren_vectors : matchParen "(a(b)c)".toList 0 none 0 = some 6 ∧ matchParen "(')')".toList 0 none 0 = some 4 ∧
    matchParen "(a".toList 0 none 0 = none := by decide

/-- `TrySplitBasicShape`: a name before `(`. -/
def splitOk (openParen : Option Nat) (close : Option Nat) : Bool :=
  match openParen, close with
  | some o, some c => decide (0 < o) && decide (o < c)
  | _, _ => false

theorem split_needs_name (c : Option Nat) : splitOk (some 0) c = false := by cases c <;> rfl

/-- `TryCreateBasicShapePath`: the reference box must have positive size. -/
def createOk (split : Bool) (w h : Rat) (built : Bool) : Bool := split && decide (0 < w) && decide (0 < h) && built

theorem create_flat_box (s b : Bool) (w : Rat) : createOk s w 0 b = false := by simp [createOk]

/-- `ResolveBasicShapeReferenceBox`: `view-box` uses a usable viewport; `stroke-box` inflates by half
    the stroke width (never shrinking). -/
inductive GeometryBox where
  | viewBox
  | strokeBox
  | other

def referenceBox (g : GeometryBox) (target viewport : Rat × Rat) (viewportOk strokeOk : Bool) (strokeWidth : Rat) : Rat × Rat :=
  match g with
  | .viewBox => if viewportOk then viewport else target
  | .strokeBox => if strokeOk then (target.1 - max 0 (strokeWidth / 2), target.2 + max 0 (strokeWidth / 2)) else target
  | .other => target

theorem reference_box_stroke_contains (t v : Rat × Rat) (o : Bool) (w : Rat) :
    (referenceBox .strokeBox t v o true w).1 ≤ t.1 ∧ t.2 ≤ (referenceBox .strokeBox t v o true w).2 := by
  simp only [referenceBox, ite_true]
  have : 0 ≤ max 0 (w / 2) := by rw [Rat.max_def]; split <;> grind
  constructor <;> grind

theorem reference_box_bad_viewport (t v : Rat × Rat) (s : Bool) (w : Rat) : referenceBox .viewBox t v false s w = t := rfl

/-- Radius keywords: closest-side never exceeds farthest-side. -/
def sideDistances (c lo hi : Rat) : Rat × Rat := (max (c - lo) (lo - c), max (hi - c) (c - hi))

def ellipseKeyword (farthest : Bool) (c lo hi : Rat) : Rat :=
  let d := sideDistances c lo hi
  if farthest then max d.1 d.2 else min d.1 d.2

theorem ellipse_keyword_order (c lo hi : Rat) : ellipseKeyword false c lo hi ≤ ellipseKeyword true c lo hi := by
  simp only [ellipseKeyword, Bool.false_eq_true, ite_false, ite_true]
  rw [Rat.min_def, Rat.max_def]; split <;> grind

def circleKeyword (farthest : Bool) (cx cy l t r b : Rat) : Rat :=
  let x := sideDistances cx l r
  let y := sideDistances cy t b
  if farthest then max (max x.1 x.2) (max y.1 y.2) else min (min x.1 x.2) (min y.1 y.2)

theorem circle_keyword_centered : circleKeyword false 5 5 0 0 10 20 = 5 ∧ circleKeyword true 5 5 0 0 10 20 = 15 := by
  decide +kernel

/-- `TryCreateCircleClipPath` / `TryCreateEllipseClipPath`: positive radii are required. -/
def ovalOk (rx ry : Rat) : Bool := decide (0 < rx) && decide (0 < ry)

theorem circle_zero_radius : ovalOk 0 0 = false := by decide +kernel

/-- `TryResolveEllipseRadius`: keywords defer the radius to the reference box. -/
inductive Radius where
  | closest
  | farthest
  | length (v : Rat)

def ellipseRadius (r : Radius) (c lo hi : Rat) : Rat :=
  match r with
  | .closest => ellipseKeyword false c lo hi
  | .farthest => ellipseKeyword true c lo hi
  | .length v => v

theorem ellipse_one_radius_both_axes (v cx cy l t r b : Rat) :
    (ellipseRadius (.length v) cx l r, ellipseRadius (.length v) cy t b) = (v, v) := rfl

theorem ellipse_negative_radius (cx l r : Rat) : ovalOk (ellipseRadius (.length (-1)) cx l r) 1 = false := by
  have : ¬ (0 : Rat) < -1 := by decide +kernel
  simp [ellipseRadius, ovalOk, this]

/-- `TryCreateInsetClipPath`: one to four offsets, like `margin`. -/
def insetOffsets : List Rat → Option (Rat × Rat × Rat × Rat)
  | [t] => some (t, t, t, t)
  | [t, r] => some (t, r, t, r)
  | [t, r, b] => some (t, r, b, r)
  | [t, r, b, l] => some (t, r, b, l)
  | _ => none

/-- The inset rectangle (empty rectangles give no clip path). -/
def insetPath (offsets : List Rat) (L T R B : Rat) : Option (Rat × Rat × Rat × Rat) :=
  match insetOffsets offsets with
  | some (t, r, b, l) => if L + l < R - r ∧ T + t < B - b then some (L + l, T + t, R - r, B - b) else none
  | none => none

theorem inset_three_values (t r b : Rat) : insetOffsets [t, r, b] = some (t, r, b, r) := rfl

theorem inset_flat_rejected (L T R B : Rat) (h : R ≤ L) : insetPath [0] L T R B = none := by
  simp [insetPath, insetOffsets]; intro; grind

/-- Corner shape emitted by `AddInsetRoundRect` (fixed, was DEFECT: radii were ignored). -/
inductive Corners | square | uniform (rx ry : Rat) | perCorner
  deriving DecidableEq

def cornerShape (radii : List Rat) : Corners :=
  match radii with
  | [a, b, c, d, e, f, g, h] =>
    if c = a ∧ e = a ∧ g = a ∧ d = b ∧ f = b ∧ h = b then
      (if a ≤ 0 ∨ b ≤ 0 then .square else .uniform a b)
    else .perCorner
  | _ => .square

theorem rounded_inset_keeps_radii : cornerShape [8, 8, 8, 8, 8, 8, 8, 8] = .uniform 8 8 := by decide
theorem unrounded_inset_square : cornerShape [0, 0, 0, 0, 0, 0, 0, 0] = .square := by decide
theorem mixed_corners_per_corner : cornerShape [10, 10, 0, 0, 0, 0, 0, 0] = .perCorner := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneClipCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneClipCompiler.cs"
  let cp := ["masking.EstablishingANewClippingPath"]
  [ ⟨``compile_conditional, .impl, s, f, "L20-L36", ["struct.ConditionalProcessing"], "Failing conditional processing gives no clip path."⟩,
    ⟨``compile_basic_no_value, .impl, s, f, "L38-L58", [], "Elements without a basic shape value get no shape clip."⟩,
    ⟨``bbox_unit_corner, .impl, s, f, "L65-L97", ["attribute.clipPathUnits"], "objectBoundingBox maps (1,1) to the far corner."⟩,
    ⟨``bbox_origin, .impl, s, f, "L65-L97", ["attribute.clipPathUnits"], "objectBoundingBox maps (0,0) to the origin."⟩,
    ⟨``follow_cycle, .impl, s, f, "L99-L137", cp, "Clip path reference cycles stop."⟩,
    ⟨``follow_no_reference, .impl, s, f, "L99-L137", cp, "Clip paths without a reference stop."⟩,
    ⟨``reference_uri_vectors, .impl, s, f, "L139-L171", ["property.clip-path"], "clip-path url references are unwrapped."⟩,
    ⟨``basic_shape_value_vectors, .impl, s, f, "L173-L189", ["property.clip-path"], "Only basic shape functions are basic shape values."⟩,
    ⟨``raw_value_empty, .impl, s, f, "L191-L201", ["property.clip-path"], "Empty clip-path values are ignored."⟩,
    ⟨``trimmed_blank, .impl, s, f, "L203-L220", [], "Blank values have no trimmed range."⟩,
    ⟨``basic_shape_start_vectors, .impl, s, f, "L236-L243", [], "Basic shape functions are matched case-insensitively."⟩,
    ⟨``equals_range_case, .impl, s, f, "L245-L249", [], "Keyword comparison ignores case."⟩,
    ⟨``starts_with_range_short, .impl, s, f, "L251-L255", [], "Short values do not start with longer prefixes."⟩,
    ⟨``create_flat_box, .impl, s, f, "L257-L285", [], "Flat reference boxes give no shape."⟩,
    ⟨``split_needs_name, .impl, s, f, "L287-L314", [], "A basic shape needs a function name."⟩,
    ⟨``match_paren_vectors, .impl, s, f, "L316-L351", [], "Parentheses match by depth, ignoring quotes."⟩,
    ⟨``reference_box_stroke_contains, .impl, s, f, "L353-L375", ["painting.StrokeProperties"], "stroke-box contains the fill box."⟩,
    ⟨``reference_box_bad_viewport, .impl, s, f, "L353-L375", [], "Unusable viewports fall back to the target box."⟩,
    ⟨``circle_zero_radius, .impl, s, f, "L377-L430", [], "Zero radius circles give no clip."⟩,
    ⟨``ellipse_negative_radius, .impl, s, f, "L432-L489", [], "Negative ellipse radii give no clip."⟩,
    ⟨``ellipse_one_radius_both_axes, .impl, s, f, "L491-L515", [], "Length radii are used as given."⟩,
    ⟨``circle_keyword_centered, .impl, s, f, "L517-L527", [], "closest-side and farthest-side of a circle."⟩,
    ⟨``ellipse_keyword_order, .impl, s, f, "L529-L537", [], "closest-side never exceeds farthest-side."⟩,
    ⟨``inset_three_values, .impl, s, f, "L539-L586", [], "Three inset values reuse the right offset for the left."⟩,
    ⟨``inset_flat_rejected, .impl, s, f, "L539-L586", [], "Insets that consume the box give no clip."⟩,
    ⟨``rounded_inset_keeps_radii, .impl, s, f, "L651-L691", ["property.clip-path"], "inset(… round r) rounds the corners (fixed)."⟩,
    ⟨``unrounded_inset_square, .impl, s, f, "L651-L691", [], "Zero radii keep square corners."⟩,
    ⟨``mixed_corners_per_corner, .impl, s, f, "L651-L691", [], "Different radii use a per-corner path."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipCompilerShapes
