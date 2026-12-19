import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.Transforms
import SvgSkiaLean.Spec.Styling.PropertyIndex

/-!
  # SVG 1.1 §19.2.4–19.2.14 Animation composition and the five animation elements

  * `additive="sum"` adds to the underlying value, `replace` overrides it; `accumulate="sum"`
    adds `iteration × last value`; animations compose in priority order (the "sandwich");
  * `set` jumps to `to` (never additive); `animateColor` interpolates per channel;
  * `animateTransform`: `additive="sum"` *post-multiplies* the animated transform onto the
    underlying transform list; `replace` substitutes it;
  * `animateMotion`: a supplemental translation (then rotation for `rotate`) on top of the
    `transform` attribute; `rotate="auto"` follows the tangent, `auto-reverse` adds 180°;
    motion path precedence `mpath > path > values > from/to`;
  * targets: `xlink:href` else the parent; `attributeType="auto"` prefers a CSS property;
    non-animatable properties cannot be animated.
-/

namespace SvgSkiaLean.Spec.Animate.Composition
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Spec.Coords.Transforms

/-- One animation layer of the sandwich. -/
structure Layer where
  additive : Bool
  value : Rat

/-- Compose layers in increasing priority over the base value. -/
def sandwich (base : Rat) (ls : List Layer) : Rat :=
  ls.foldl (fun acc l => if l.additive then acc + l.value else l.value) base

theorem sandwich_rules (b v w : Rat) (ls : List Layer) :
    sandwich b [] = b ∧ sandwich b [⟨true, v⟩] = b + v ∧ sandwich b [⟨false, v⟩] = v ∧
    sandwich b (ls ++ [⟨false, w⟩]) = w ∧ sandwich b [⟨true, v⟩, ⟨true, w⟩] = b + v + w := by
  simp [sandwich, List.foldl_append]

/-- Cumulative animation value in iteration `i`. -/
def accumulateValue (accumulate : Bool) (i : Nat) (lastValue simple : Rat) : Rat :=
  if accumulate then i * lastValue + simple else simple

theorem accumulate_rules (i : Nat) (l v : Rat) :
    accumulateValue false i l v = v ∧ accumulateValue true 0 l v = v ∧
    accumulateValue true (i + 1) l v = accumulateValue true i l v + l := by
  simp only [accumulateValue, ite_true, Bool.false_eq_true, ite_false]
  refine ⟨trivial, ?_, ?_⟩ <;> push_cast <;> grind

/-- `set`: the `to` value for the whole active duration, never additive. -/
def setValue {α : Type} (to : α) (_t : Rat) : α := to

/-- A `set` layer (non-additive) hides every lower-priority layer and the base value, at every
    time of its active duration. -/
theorem set_overrides (b v t u : Rat) (ls : List Layer) :
    sandwich b (ls ++ [⟨false, setValue v t⟩]) = v ∧ setValue v t = setValue v u := by
  simp [sandwich, setValue, List.foldl_append]

/-- `animateColor`: per-channel linear interpolation between byte colors (as rationals). -/
def lerp (a b t : Rat) : Rat := a + (b - a) * t
def colorLerp (c d : Rat × Rat × Rat) (t : Rat) : Rat × Rat × Rat :=
  (lerp c.1 d.1 t, lerp c.2.1 d.2.1 t, lerp c.2.2 d.2.2 t)

theorem animate_color_endpoints (c d : Rat × Rat × Rat) :
    colorLerp c d 0 = c ∧ colorLerp c d 1 = d := by
  obtain ⟨a, b, e⟩ := c; obtain ⟨x, y, z⟩ := d
  simp only [colorLerp, lerp, Prod.mk.injEq]; refine ⟨⟨?_, ?_, ?_⟩, ⟨?_, ?_, ?_⟩⟩ <;> grind

/-- `animateTransform` result over the underlying transform list. -/
def animateTransform (additive : Bool) (base : List TransformFn) (anim : TransformFn) :
    List TransformFn :=
  if additive then base ++ [anim] else [anim]

/-- `additive="sum"` post-multiplies (the animated transform applies to content first). -/
theorem animate_transform_post_multiplies (base : List TransformFn) (anim : TransformFn) (p : Point) :
    (transformListMat (animateTransform true base anim)).map p =
      (transformListMat base).map (anim.toMat.map p) ∧
    animateTransform false base anim = [anim] := by
  refine ⟨?_, rfl⟩
  simp only [animateTransform, ite_true, nested_equals_concatenated, map_concat, transformListMat,
    concat_id_right]

/-- `animateMotion` contribution: `T(motion) · R(rotate)` placed above the `transform`
    attribute: `CTM = parent · motion · rotation · transform`. -/
def motionCTM (parent : Mat) (pos : Point) (c s : Rat) (transform : Mat) : Mat :=
  ((parent.concat (Mat.translate pos.x pos.y)).concat (Mat.rotCS c s)).concat transform

theorem motion_order (parent tf : Mat) (pos q : Point) (c s : Rat) :
    (motionCTM parent pos c s tf).map q =
      parent.map ((Mat.translate pos.x pos.y).map ((Mat.rotCS c s).map (tf.map q))) := by
  simp only [motionCTM, map_concat]

/-- `rotate`: `auto` uses the unit tangent `(c, s)`, `auto-reverse` its opposite (+180°). -/
inductive MotionRotate | auto | autoReverse | fixed (c s : Rat)

def motionRotation (r : MotionRotate) (tc ts : Rat) : Rat × Rat :=
  match r with
  | .auto => (tc, ts)
  | .autoReverse => (-tc, -ts)
  | .fixed c s => (c, s)

theorem auto_reverse_is_half_turn (tc ts : Rat) :
    let r := motionRotation .autoReverse tc ts
    Mat.rotCS r.1 r.2 = (Mat.rotCS (-1) 0).concat (Mat.rotCS tc ts) := by
  ext <;> simp only [motionRotation, Mat.rotCS, Mat.concat] <;> grind

/-- Motion path source precedence. -/
def motionSource (mpath path values fromTo : Bool) : Option String :=
  if mpath then some "mpath" else if path then some "path"
  else if values then some "values" else if fromTo then some "from/to" else none

theorem motion_precedence :
    motionSource true true true true = some "mpath" ∧ motionSource false true true false = some "path" ∧
    motionSource false false true true = some "values" := by decide

/-- `attributeType="auto"`: a CSS property if one exists with this name, else an XML attribute;
    a property marked non-animatable in the index cannot be animated. -/
def animTarget (name : String) : String :=
  match SvgSkiaLean.Spec.Styling.PropertyIndex.lookup name with
  | some r => if r.animatable then "CSS" else "not-animatable"
  | none => "XML"

set_option maxRecDepth 100000 in
theorem animation_targets :
    animTarget "fill" = "CSS" ∧ animTarget "x" = "XML" ∧ animTarget "direction" = "not-animatable" := by
  decide

/-- Default animation target: `xlink:href` if present, else the parent element. -/
def targetElement (href : Option Nat) (parent : Nat) : Nat := href.getD parent

theorem target_rules (h p : Nat) : targetElement none p = p ∧ targetElement (some h) p = h := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  [ ⟨``sandwich_rules, .spec, s, "spec:animate.html#AdditionAttributes", "-",
      ["animate.AdditionAttributes", "attribute.additive", "animate.AnimationElements",
       "animate.AnimationElementsIntro", "animate.Introduction", "animate.Chapter",
       "concepts.Animation"],
      "additive=sum adds to the underlying value, replace overrides it (sandwich model)."⟩,
    ⟨``accumulate_rules, .spec, s, "spec:animate.html#AdditionAttributes", "-",
      ["animate.AdditionAttributes", "attribute.accumulate"],
      "accumulate=sum adds the final value once per completed iteration."⟩,
    ⟨``set_overrides, .spec, s, "spec:animate.html#SetElement", "-",
      ["animate.SetElement", "element.set", "animate.InterfaceSVGSetElement", "attribute.to"],
      "set holds its to value and overrides all lower-priority layers."⟩,
    ⟨``animate_color_endpoints, .spec, s, "spec:animate.html#AnimateColorElement", "-",
      ["animate.AnimateColorElement", "element.animateColor", "animate.InterfaceSVGAnimateColorElement",
       "animate.AnimateElement", "element.animate", "animate.InterfaceSVGAnimateElement"],
      "animateColor interpolates per channel from the from color to the to color."⟩,
    ⟨``animate_transform_post_multiplies, .spec, s, "spec:animate.html#AnimateTransformElement", "-",
      ["animate.AnimateTransformElement", "element.animateTransform", "attribute.type",
       "animate.InterfaceSVGAnimateTransformElement"],
      "additive animateTransform post-multiplies onto the underlying transform list."⟩,
    ⟨``motion_order, .spec, s, "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement", "element.animateMotion", "attribute.path",
       "attribute.origin", "animate.InterfaceSVGAnimateMotionElement"],
      "animateMotion adds translation then rotation above the transform attribute."⟩,
    ⟨``auto_reverse_is_half_turn, .spec, s, "spec:animate.html#AnimateMotionElement", "-",
      ["attribute.rotate", "attribute.keyPoints", "animate.AnimateMotionElement"],
      "rotate=auto-reverse is the auto rotation followed by a half turn."⟩,
    ⟨``motion_precedence, .spec, s, "spec:animate.html#AnimateMotionElement", "-",
      ["element.mpath", "animate.InterfaceSVGMPathElement", "attribute.path"],
      "Motion path precedence: mpath > path > values > from/to."⟩,
    ⟨``animation_targets, .spec, s, "spec:animate.html#TargetAttributes", "-",
      ["animate.TargetAttributes#2", "animate.TargetAttributes#3", "animate.TargetAttributes#4", "animate.TargetAttributes", "attribute.attributeName", "attribute.attributeType",
       "animate.AnimationAttributesAndProperties", "animate.Inheritance"],
      "attributeType=auto prefers CSS properties; non-animatable properties are rejected."⟩,
    ⟨``target_rules, .spec, s, "spec:animate.html#TargetElement", "-",
      ["animate.TargetElement", "animate.Animation.nsexample", "animate.AnimationElementsExample"],
      "The animation target is xlink:href or else the parent element."⟩ ]

end SvgSkiaLean.Spec.Animate.Composition
