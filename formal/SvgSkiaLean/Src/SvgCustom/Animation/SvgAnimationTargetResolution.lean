import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Animation/SvgAnimationElement.cs, src/Svg.Animation/Animation/SvgAnimationController.Part02.cs — animation targets

  SVG 1.1 19.2.6 (animate.TargetElement#1–#3): the target must be one element in the current
  document fragment and must be able to take the animation; otherwise the document is in error.
  `TargetElement` now resolves only same-document `#id` references. It used to load other
  documents through `IdManager`, and a missing file threw and aborted the whole load. With an
  external IRI there is now no target, and `DiscoverBindings` skips an animation without a target
  (`target is null → continue`). Chrome likewise ignores animations whose target is missing,
  external or unsuitable, and renders the rest (SpecBatch8Tests, Chrome-aligned for #2/#3).
-/

namespace SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationTargetResolution

inductive Href | none | fragment (id : String) | external (url : String)
  deriving DecidableEq

/-- `TargetElement`: parent without href, same-document lookup for `#id`, nothing otherwise. -/
def target (ids : List String) (parent : String) : Href → Option String
  | .none => some parent
  | .fragment id => if ids.contains id then some id else none
  | .external _ => none

/-- External IRIs never resolve (and are never loaded). -/
theorem external_has_no_target (ids : List String) (p u : String) : target ids p (.external u) = none := rfl

/-- A same-document reference resolves exactly when the id exists in this document. -/
theorem fragment_resolves_iff (ids : List String) (p id : String) :
    target ids p (.fragment id) = some id ↔ ids.contains id = true := by
  unfold target; split <;> simp_all

/-- `DiscoverBindings`: an animation without a target yields no binding (the rest still runs). -/
def bindings (targets : List (Option String)) : List String := targets.filterMap id

theorem missing_target_skipped (ts : List (Option String)) : bindings (none :: ts) = bindings ts := rfl

theorem present_targets_kept (ts : List (Option String)) (t : String) : bindings (some t :: ts) = t :: bindings ts := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Animation"
  let f := "src/Svg.Custom/Animation/SvgAnimationElement.cs"
  [ ⟨``external_has_no_target, .impl, s, f, "L21-L39", ["animate.TargetElement#1", "animate.TargetElement#3"],
      "Only targets in the current document fragment are used; external IRIs are not loaded."⟩,
    ⟨``fragment_resolves_iff, .impl, s, f, "L21-L39", ["animate.TargetElement#1", "animate.TargetElement#2"],
      "#id resolves exactly to the element with that id in this document."⟩,
    ⟨``missing_target_skipped, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L189-L200",
      ["animate.TargetElement#2", "animate.TargetElement#3"], "An animation without a usable target is ignored; others run (Chrome-aligned, #636)."⟩,
    ⟨``present_targets_kept, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L189-L200",
      ["animate.TargetElement#2"], "Animations with a target are bound in document order."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationTargetResolution
