import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §14.3.5 Establishing a new clipping path: `use` children and invalid references

  * a `use` child of `clipPath` contributes only if it *directly* references a `path`, `text`
    or basic shape element;
  * an invalid `clip-path` reference (missing, or not a `clipPath`) is treated as if the
    property had not been specified: the element is painted unclipped.
-/

namespace SvgSkiaLean.Spec.Masking.EstablishingANewClippingPath

inductive Kind | path | text | rect | circle | ellipse | line | polyline | polygon | group | use
  deriving DecidableEq, Repr

def directClipTarget : Kind → Bool
  | .group | .use => false
  | _ => true

/-- Clip region contributed by a `use` child of a `clipPath`. -/
def useClipContribution {R : Type} (target : Kind) (geometry : R) : Option R :=
  if directClipTarget target then some geometry else none

/-- Effective clip: an invalid reference behaves like `clip-path: none`. -/
def effectiveClip {R : Type} (reference : Option (Option R)) : Option R :=
  match reference with
  | some (some r) => some r
  | _ => none

theorem clip_path_reference_rules {R : Type} (g : R) :
    useClipContribution .rect g = some g ∧ useClipContribution .text g = some g ∧
    useClipContribution .group g = none ∧ useClipContribution .use g = none ∧
    effectiveClip (some (some g)) = some g ∧ effectiveClip (some (none : Option R)) = none ∧
    effectiveClip (none : Option (Option R)) = none := by
  simp [useClipContribution, directClipTarget, effectiveClip]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``clip_path_reference_rules, .spec, "Spec/Masking",
      "spec:masking.html#EstablishingANewClippingPath", "-",
      ["masking.EstablishingANewClippingPath#1", "masking.EstablishingANewClippingPath#2",
       "property.clip-path"],
      "use in clipPath must reference shapes/text/path directly; invalid clip-path is ignored."⟩ ]

end SvgSkiaLean.Spec.Masking.EstablishingANewClippingPath
