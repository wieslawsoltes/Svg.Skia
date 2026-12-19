import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs — `TryApplyPaintServer` (deferred `url()` paint)

  SVG 1.1 §11.2: if a `<funciri>` paint reference is not valid (missing target, or a target that
  is not a paint server), the fallback paint after it is used; without a fallback the paint is in
  error.

  * `SvgDeferredPaintServer.TryGet<SvgPaintServer>` (src/Svg.Custom/Painting/
    SvgDeferredPaintServer.cs) returns `(_concreteServer ?? _fallbackServer) as T`: the resolved
    paint server, or else the fallback paint.
  * `TryApplyPaintServer` then uses `server ?? fallbackServer ?? SvgPaintServer.NotSet`; `None`
    and `NotSet` paint nothing (`return false`, the `default:` arm). The erroneous paint is thus
    handled locally: that fill/stroke is not painted (see `implnote.ErrorProcessing#2` for the
    missing document-level error state).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintFallback

/-- Paint values after parsing: a concrete server, `none`, or the internal `NotSet`. -/
inductive Server (S : Type) | concrete (s : S) | none | notSet

/-- `SvgDeferredPaintServer.TryGet<SvgPaintServer>`. -/
def tryGet {S : Type} (target : Option S) (fallback : Option (Server S)) : Option (Server S) :=
  match target with
  | some s => some (.concrete s)
  | none => fallback

/-- The server `TryApplyPaintServer` paints with: `TryGet(...) ?? fallback ?? NotSet`. -/
def effective {S : Type} (target : Option S) (fallback : Option (Server S)) : Server S :=
  match tryGet target fallback with
  | some s => s
  | none => (fallback.getD .notSet)

/-- Whether anything is painted (`None`/`NotSet` → `return false`). -/
def paints {S : Type} : Server S → Bool
  | .concrete _ => true
  | .none => false
  | .notSet => false

/-- A valid reference paints with the referenced server, fallback or not. -/
theorem valid_reference_used {S : Type} (s : S) (fb : Option (Server S)) :
    effective (some s) fb = .concrete s := rfl

/-- An invalid reference (missing, or not a paint server) uses the fallback paint. -/
theorem invalid_reference_uses_fallback {S : Type} (fb : Server S) :
    effective (none : Option S) (some fb) = fb := rfl

/-- An invalid reference without fallback paints nothing for that fill/stroke. -/
theorem invalid_reference_without_fallback_not_painted {S : Type} :
    paints (effective (none : Option S) none) = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  [ ⟨``valid_reference_used, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L376-L386", ["painting.SpecifyingPaint"],
      "A valid url() paint reference paints with the referenced server."⟩,
    ⟨``invalid_reference_uses_fallback, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L376-L386",
      ["painting.SpecifyingPaint#1", "linking.processingIRI#1"],
      "An invalid url() paint reference uses the fallback paint."⟩,
    ⟨``invalid_reference_without_fallback_not_painted, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L376-L391",
      ["painting.SpecifyingPaint#1"],
      "An invalid url() paint reference without fallback is not painted."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintFallback
