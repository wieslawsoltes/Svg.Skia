import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.cs — reference cache keys.

  `TryCreateReferenceCacheKey(owner, uri)` fails without a URI or an owning document, and
  otherwise keys by (document, absolute URI or original string). `GetDocumentKey` prefers the
  document base URI and falls back to an `instance:` identity key.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerCacheKey

structure Uri where
  absolute : Bool
  absoluteUri : String
  original : String

def uriKey (u : Uri) : String := if u.absolute then u.absoluteUri else u.original

def referenceKey {Doc : Type} (doc : Option Doc) (uri : Option Uri) : Option (Doc × String) :=
  match uri, doc with
  | some u, some d => some (d, uriKey u)
  | _, _ => none

theorem no_uri_no_key {Doc : Type} (doc : Option Doc) : referenceKey doc none = none := by
  cases doc <;> rfl

theorem no_document_no_key {Doc : Type} (uri : Option Uri) : referenceKey (Doc := Doc) none uri = none := by
  cases uri <;> rfl

/-- Equal keys imply the same document and the same reference string: cached compilations are
    never shared across documents. -/
theorem key_separates_documents {Doc : Type} (d1 d2 : Doc) (u1 u2 : Uri)
    (h : referenceKey (some d1) (some u1) = referenceKey (some d2) (some u2)) :
    d1 = d2 ∧ uriKey u1 = uriKey u2 := by
  simp only [referenceKey, Option.some.injEq, Prod.mk.injEq] at h
  exact h

inductive DocKey | none | uri (s : String) | instance (id : Nat)
  deriving DecidableEq, Repr

/-- `GetDocumentKey`. -/
def documentKey (doc : Option (Option String × Nat)) : DocKey :=
  match doc with
  | none => .none
  | some (some base, _) => .uri base
  | some (none, id) => .instance id

/-- Documents without a base URI never collide with URI-keyed documents. -/
theorem instance_key_disjoint_from_uri (id : Nat) (base : String) (id' : Nat) :
    documentKey (some (none, id)) ≠ documentKey (some (some base, id')) := by
  simp [documentKey]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  [
    ⟨``no_uri_no_key, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.cs", "L360-L370", ["linking.IRIReference"],
      "References without a URI are not cached."⟩,
    ⟨``no_document_no_key, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.cs", "L372-L376", ["linking.IRIReference"],
      "Detached elements are not cached."⟩,
    ⟨``key_separates_documents, .perf, s, "src/Svg.SceneGraph/SvgSceneCompiler.cs", "L360-L382", ["linking.IRIReference"],
      "Reference cache entries are never shared across documents."⟩,
    ⟨``instance_key_disjoint_from_uri, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.cs", "L345-L358", [],
      "Instance document keys never collide with URI keys."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerCacheKey
