import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.Transforms
import SvgSkiaLean.Spec.Painting.Rendering

/-!
  # SVG 1.1 §5.6 The `use` element (and §5.5 `symbol` instancing)

  * the `use` is replaced by a `g` carrying its `transform` with `translate(x, y)` appended on
    the right, so referenced content is first translated, then transformed;
  * a referenced `symbol` becomes an `svg` with `width`/`height` from the `use` (default 100%);
    a referenced `svg` gets its `width`/`height` overridden only when given on the `use`;
  * instances inherit properties from the `use` and its ancestors, never from the referenced
    element's original parents (so `visibility:visible` content shows inside a hidden `use`);
  * circular references are errors.
-/

namespace SvgSkiaLean.Spec.Struct.Use
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Spec.Coords.Transforms
open SvgSkiaLean.Spec.Painting.Rendering

/-- Transform list of the generated `g`. -/
def generatedTransform (useTransform : List TransformFn) (x y : Rat) : List TransformFn :=
  useTransform ++ [.translate x (some y)]

/-- Referenced content is translated by `(x, y)` and then transformed by the `use`'s
    `transform`. -/
theorem use_translation (tf : List TransformFn) (x y : Rat) (p : Point) :
    (transformListMat (generatedTransform tf x y)).map p =
      (transformListMat tf).map ⟨p.x + x, p.y + y⟩ := by
  simp only [generatedTransform, nested_equals_concatenated, map_concat, transformListMat,
    TransformFn.toMat, Option.getD_some, concat_id_right]
  congr 1; simp only [Mat.map, Mat.translate, Point.mk.injEq]; constructor <;> grind

/-- Without `transform` the `use` is a pure translation. -/
theorem use_without_transform (x y : Rat) :
    transformListMat (generatedTransform [] x y) = Mat.translate x y := by
  simp [generatedTransform, transformListMat, TransformFn.toMat, concat_id_right]

/-- Kinds of referenced element. -/
inductive RefKind | symbol | svg | other
  deriving Repr, DecidableEq

/-- `width`/`height` of the generated viewport element (`none` = not a viewport). Percentages
    are kept symbolic: `100%` is `some none`. -/
def generatedSize (k : RefKind) (useSize refSize : Option Rat) : Option (Option Rat) :=
  match k with
  | .symbol => some useSize          -- missing ⇒ 100%
  | .svg => some (useSize.orElse fun _ => refSize)
  | .other => none

theorem generated_size_rules (u r : Rat) :
    generatedSize .symbol none (some r) = some none ∧
    generatedSize .symbol (some u) (some r) = some (some u) ∧
    generatedSize .svg (some u) (some r) = some (some u) ∧
    generatedSize .svg none (some r) = some (some r) ∧
    generatedSize .other (some u) none = none := by
  simp [generatedSize, Option.orElse]

/-- Property inheritance of an instance: the instance's own chain inside the referenced
    subtree, then the `use` element and its ancestors. -/
def instanceChain (insideRef useChain : List NodeStyle) : List NodeStyle := insideRef ++ useChain

theorem instance_visibility (useAnc : List NodeStyle) (h : useAnc.all (fun n => !n.displayNone) = true) :
    isPainted (instanceChain [⟨false, some .visible⟩] (⟨false, some .hidden⟩ :: useAnc)) = true ∧
    isPainted (instanceChain [⟨false, none⟩] (⟨false, some .hidden⟩ :: useAnc)) = false := by
  simp [instanceChain, isPainted, computedVisibility, h]

/-- Follow `xlink:href` of `use` elements (`refs n` = referenced use id); a revisit is an
    error. -/
def followUses (refs : Nat → Option Nat) : Nat → List Nat → Nat → Bool
  | 0, _, _ => false
  | fuel + 1, seen, n =>
    if seen.contains n then false
    else match refs n with
      | none => true
      | some m => followUses refs fuel (n :: seen) m

theorem circular_references :
    followUses (fun n => if n = 1 then some 1 else none) 10 [] 1 = false ∧
    followUses (fun n => if n = 1 then some 2 else if n = 2 then some 1 else none) 10 [] 1 = false ∧
    followUses (fun n => if n = 1 then some 2 else none) 10 [] 1 = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  let a := "spec:struct.html#UseElement"
  let ids := ["struct.UseElement", "element.use", "struct.InterfaceSVGUseElement"]
  [ ⟨``use_translation, .spec, s, a, "-", ids ++ ["attribute.x", "attribute.y", "attribute.transform"],
      "use = g with translate(x,y) appended to the right of its transform."⟩,
    ⟨``use_without_transform, .spec, s, a, "-", ids, "A use without transform is translate(x,y)."⟩,
    ⟨``generated_size_rules, .spec, s, a, "-",
      ids ++ ["struct.SymbolElement", "element.symbol", "struct.InterfaceSVGSymbolElement",
        "attribute.width", "attribute.height"],
      "Referenced symbols become svg with use width/height (default 100%); svg sizes are overridden."⟩,
    ⟨``instance_visibility, .spec, s, a, "-",
      ids ++ ["struct.InterfaceSVGElementInstance", "struct.InterfaceSVGElementInstanceList"],
      "Instances inherit from the use, not the original parents; visible content shows in hidden use."⟩,
    ⟨``circular_references, .spec, s, a, "-", ids ++ ["struct.UseElement#1", "attribute.xlink:href"],
      "Circular use references are errors."⟩ ]

end SvgSkiaLean.Spec.Struct.Use
