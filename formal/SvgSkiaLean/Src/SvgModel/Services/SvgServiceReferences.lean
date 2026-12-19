import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — `GetReference<T>` and its typed call sites

  SVG 1.1 §17.1.4 (`linking.html#processingIRI`): an IRI reference to a node that does not
  exist, or to an element that is not an appropriate target for that reference, is an invalid
  reference. The appropriate targets: `clip-path` → `clipPath`, `mask` → `mask`, `filter`
  (property and `xlink:href` of `filter`) → `filter`, marker properties → `marker`,
  `linearGradient`/`radialGradient` `xlink:href` → `linearGradient` or `radialGradient`,
  `pattern` `xlink:href` → `pattern`.

  `GetReference<T>(owner, uri)` returns `null` for a missing URI, a URI without fragment, a
  resource blocked by the document policy, or an id that does not exist, and otherwise
  `svgElementById as T` — `null` when the element is not a `T`. The call sites ask for
  `GetReference<SvgClipPath>` (SvgSceneCompiler/SvgSceneClipCompiler), `GetReference<SvgMask>`,
  `GetReference<SvgFilter>` (`ResolveFilterReference`), `GetReference<SvgMarker>`, and the paint
  server `href` chains use `SvgDeferredPaintServer.TryGet<SvgGradientServer>` (base class of both
  gradient elements) and `TryGet<SvgPatternServer>`, which apply the same `as T` check.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceReferences

/-- Element kinds that matter for reference targets. -/
inductive Kind | linearGradient | radialGradient | pattern | clipPath | mask | filter | marker
  | rect | other
  deriving DecidableEq, Repr

/-- The requested type `T` of a call site. -/
inductive Target | clipPath | mask | filter | marker | gradient | pattern
  deriving DecidableEq, Repr

/-- `element as T`. -/
def isA : Target → Kind → Bool
  | .clipPath, .clipPath => true
  | .mask, .mask => true
  | .filter, .filter => true
  | .marker, .marker => true
  | .gradient, .linearGradient => true
  | .gradient, .radialGradient => true
  | .pattern, .pattern => true
  | _, _ => false

/-- A parsed reference: `none` (no URI / no fragment / blocked) or the fragment id. -/
def getReference (t : Target) (lookup : String → Option Kind) (ref : Option String) : Option Kind :=
  match ref with
  | none => none
  | some id =>
    match lookup id with
    | some k => if isA t k then some k else none
    | none => none

/-- A reference to a node that does not exist is invalid (resolves to nothing). -/
theorem missing_target_invalid (t : Target) (lookup : String → Option Kind) (id : String)
    (h : lookup id = none) : getReference t lookup (some id) = none := by
  simp [getReference, h]

/-- A reference to an inappropriate element kind is invalid. -/
theorem inappropriate_target_invalid (t : Target) (lookup : String → Option Kind) (id : String)
    (k : Kind) (h : lookup id = some k) (hk : isA t k = false) :
    getReference t lookup (some id) = none := by
  simp [getReference, h, hk]

/-- An appropriate target is resolved. -/
theorem appropriate_target_resolved (t : Target) (lookup : String → Option Kind) (id : String)
    (k : Kind) (h : lookup id = some k) (hk : isA t k = true) :
    getReference t lookup (some id) = some k := by
  simp [getReference, h, hk]

/-- The accepted kinds of each call site are exactly the SVG 1.1 appropriate targets. -/
theorem call_site_targets :
    (∀ k, isA .clipPath k = true ↔ k = .clipPath) ∧
    (∀ k, isA .mask k = true ↔ k = .mask) ∧
    (∀ k, isA .filter k = true ↔ k = .filter) ∧
    (∀ k, isA .marker k = true ↔ k = .marker) ∧
    (∀ k, isA .gradient k = true ↔ k = .linearGradient ∨ k = .radialGradient) ∧
    (∀ k, isA .pattern k = true ↔ k = .pattern) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> intro k <;> cases k <;> simp [isA]

/-- `xlink:href="#r"` from a `pattern` to a `rect`, or from a `linearGradient` to a `pattern`,
    is ignored. -/
theorem wrong_kind_vectors :
    getReference .pattern (fun _ => some .rect) (some "r") = none ∧
    getReference .gradient (fun _ => some .pattern) (some "p") = none ∧
    getReference .gradient (fun _ => some .radialGradient) (some "g") = some .radialGradient := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  [ ⟨``missing_target_invalid, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L175-L217",
      ["linking.processingIRI#1", "linking.IRIReference"],
      "A reference to a missing element resolves to nothing (invalid reference)."⟩,
    ⟨``inappropriate_target_invalid, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L210-L214", ["linking.processingIRI#2", "linking.processingIRI#11", "linking.processingIRI#12"],
      "A reference to an inappropriate element kind resolves to nothing (svgElementById as T)."⟩,
    ⟨``appropriate_target_resolved, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L175-L217", ["linking.IRIReference"],
      "A reference to an appropriate target is resolved."⟩,
    ⟨``call_site_targets, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L175-L217",
      ["linking.processingIRI#4", "linking.processingIRI#11", "linking.processingIRI#12",
       "linking.processingIRI#14", "linking.processingIRI#15", "linking.processingIRI#16",
       "linking.processingIRI#17", "linking.processingIRI#18"],
      "Each typed call site accepts exactly the SVG 1.1 appropriate target kinds."⟩,
    ⟨``wrong_kind_vectors, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L210-L214", ["linking.processingIRI#2", "linking.processingIRI#14", "linking.processingIRI#17", "linking.processingIRI#18"],
      "Concrete wrong-kind references are ignored; linear→radial gradient href is accepted."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceReferences
