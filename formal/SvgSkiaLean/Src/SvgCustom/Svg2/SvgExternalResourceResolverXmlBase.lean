import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs — `ResolveResourceUri`, `TryGetBaseUri`

  SVG 1.1 §17.1.3 (`xlink:href`) / XML Base: a relative IRI reference is made absolute against the base URI given by
  `xml:base` (outermost first, each relative `xml:base` resolved against the base in effect)
  and the document URI.

  `ResolveResourceUri(owner, uri)` returns absolute URIs and same-document fragments unchanged and
  otherwise resolves the reference against `TryGetBaseUri(owner)`. `TryGetBaseUri` collects the
  `xml:base` values from the element up to the root, starts from the document `BaseUri`, and
  applies them outermost first: an absolute value replaces the base, a relative one is resolved
  against it (failing when there is no base yet).
-/

namespace SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolverXmlBase

/-- `xml:base` values / references: absolute or relative (abstract URI algebra). -/
inductive Ref (U : Type) | abs (u : U) | rel (r : String)

/-- The base-application loop of `TryGetBaseUri` (values outermost first). -/
def applyBases {U : Type} (resolve : U → String → U) : Option U → List (Ref U) → Option U
  | b, [] => b
  | _, .abs u :: rest => applyBases resolve (some u) rest
  | some b, .rel r :: rest => applyBases resolve (some (resolve b r)) rest
  | none, .rel _ :: _ => none

/-- `ResolveResourceUri`: absolute → itself; otherwise against the computed base. -/
def resolveResource {U : Type} (resolve : U → String → U) (doc : Option U) (bases : List (Ref U)) :
    Ref U → Option U
  | .abs u => some u
  | .rel r => (applyBases resolve doc bases).map (fun b => resolve b r)

/-- Without `xml:base`, relative references resolve against the document URI. -/
theorem document_base_default {U : Type} (resolve : U → String → U) (doc : U) (r : String) :
    resolveResource resolve (some doc) [] (.rel r) = some (resolve doc r) := rfl

/-- The innermost absolute `xml:base` determines the base, whatever is outside it (for a
    document with a base URI). -/
theorem innermost_absolute_base_wins {U : Type} (resolve : U → String → U) (doc : U)
    (outer : List (Ref U)) (u : U) (r : String) :
    resolveResource resolve (some doc) (outer ++ [.abs u]) (.rel r) = some (resolve u r) := by
  suffices h : ∀ b : U, applyBases resolve (some b) (outer ++ [.abs u]) = some u by
    simp [resolveResource, h doc]
  induction outer with
  | nil => intro b; rfl
  | cons x xs ih =>
    intro b
    cases x with
    | abs v => exact ih v
    | rel s => exact ih (resolve b s)

/-- Relative `xml:base` values compose: each is resolved against the base in effect. -/
theorem relative_bases_compose {U : Type} (resolve : U → String → U) (doc : U) (a r : String) :
    resolveResource resolve (some doc) [.rel a] (.rel r) = some (resolve (resolve doc a) r) := rfl

/-- Absolute references are used as they are. -/
theorem absolute_reference_unchanged {U : Type} (resolve : U → String → U) (doc : Option U)
    (bases : List (Ref U)) (u : U) : resolveResource resolve doc bases (.abs u) = some u := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgExternalResourceResolver"
  let file := "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs"
  [ ⟨``document_base_default, .impl, s, file, "L45-L61", ["linking.xlinkRefAttrs#2"],
      "Relative references resolve against the document URI without xml:base."⟩,
    ⟨``innermost_absolute_base_wins, .impl, s, file, "L226-L267", ["linking.xlinkRefAttrs#2"],
      "The innermost absolute xml:base sets the base for relative references."⟩,
    ⟨``relative_bases_compose, .impl, s, file, "L226-L267", ["linking.xlinkRefAttrs#2"],
      "Relative xml:base values are resolved against the enclosing base (XML Base)."⟩,
    ⟨``absolute_reference_unchanged, .impl, s, file, "L45-L50", ["linking.xlinkRefAttrs"],
      "Absolute IRI references are used unchanged."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolverXmlBase
