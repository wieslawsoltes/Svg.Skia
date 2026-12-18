import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs — `use` inside `clipPath` must reference a shape directly

  SVG 1.1 14.3.5 (masking.EstablishingANewClippingPath#1): a `use` that is a child of `clipPath`
  must directly reference a `path`, `text` or basic shape. Chrome, checked over HTTP, takes a `use`
  of another `use` (or of a `g`) as contributing nothing, so the clip is empty. `PopulateUseClip`
  now skips referenced `use` elements, as it already skipped `symbol` (groups contribute no clip
  geometry).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipUseDirectReference

inductive Ref | shape | text | use | group | symbol | missing
  deriving DecidableEq

/-- Whether a `use` child contributes clip geometry. -/
def contributes : Ref → Bool
  | .shape | .text => true
  | _ => false

theorem direct_shape_contributes : contributes .shape = true ∧ contributes .text = true := ⟨rfl, rfl⟩

theorem use_of_use_contributes_nothing : contributes .use = false := rfl

theorem indirect_or_missing_contribute_nothing : contributes .group = false ∧ contributes .symbol = false ∧ contributes .missing = false :=
  ⟨rfl, rfl, rfl⟩

/-- The clip region is the union of contributing children; an empty union clips everything. -/
def clipRegion (children : List Ref) : Nat := (children.filter contributes).length

theorem only_use_of_use_clips_all (n : Nat) : clipRegion (List.replicate n .use) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp_all [clipRegion, List.replicate_succ, contributes]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneClipCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs"
  let r := ["masking.EstablishingANewClippingPath#1"]
  [ ⟨``direct_shape_contributes, .impl, s, f, "L487-L540", r, "A use of a shape or text contributes clip geometry."⟩,
    ⟨``use_of_use_contributes_nothing, .impl, s, f, "L487-L540", r, "A use of a use contributes nothing (spec and Chrome)."⟩,
    ⟨``indirect_or_missing_contribute_nothing, .impl, s, f, "L487-L540", r, "Groups, symbols and missing targets contribute nothing."⟩,
    ⟨``only_use_of_use_clips_all, .impl, s, f, "L487-L540", r, "A clipPath holding only uses of uses clips everything away (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipUseDirectReference
