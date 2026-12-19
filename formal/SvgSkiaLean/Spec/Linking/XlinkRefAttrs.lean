import SvgSkiaLean.Spec.Linking.IRIandURI

/-!
  # SVG 1.1 §17.1.5 IRI reference attributes (`xlink:*`)

  * `xlink:href` holds an IRI; a relative reference is made absolute against the base IRI
    (XML Base) and converted to a URI by escaping before use with URI-only protocols.
  * `xlink:role`/`xlink:arcrole` hold IRI references whose IRI part must be absolute; with no
    value, no role is inferred.
  * `xlink:title`, if supplied, is the human-readable description of the link or resource.
  * Using any XLink attribute requires an explicit XLink namespace declaration.
-/

namespace SvgSkiaLean.Spec.Linking.XlinkRefAttrs

open SvgSkiaLean.Spec.Linking.IRIandURI

structure Iri where
  scheme : Option String
  rest : List Nat
  deriving DecidableEq, Repr

/-- XML Base resolution (path merging abstracted to concatenation with the base). -/
def resolve (base rel : Iri) : Iri :=
  match rel.scheme with
  | some _ => rel
  | none => ⟨base.scheme, base.rest ++ rel.rest⟩

/-- The URI actually dereferenced for `xlink:href`. -/
def hrefUri (base rel : Iri) : Iri := let r := resolve base rel; ⟨r.scheme, escape r.rest⟩

theorem href_resolved_to_uri (base rel : Iri) (hb : base.scheme.isSome) :
    (hrefUri base rel).scheme.isSome ∧ ∀ b ∈ (hrefUri base rel).rest, uriChar b = true := by
  refine ⟨?_, escape_yields_uri _⟩
  simp only [hrefUri, resolve]
  cases h : rel.scheme <;> simp_all

def roleValid (v : Iri) : Bool := v.scheme.isSome

/-- Role inferred for a link from an optional `xlink:role` value. -/
def inferredRole (v : Option Iri) : Option Iri := v.filter roleValid

theorem role_must_be_absolute (v : Iri) :
    (inferredRole (some v) = some v ↔ v.scheme.isSome) ∧ inferredRole none = none ∧
    inferredRole (some ⟨none, [97]⟩) = none := by
  refine ⟨?_, rfl, rfl⟩
  simp only [inferredRole, roleValid, Option.filter]
  by_cases h : v.scheme.isSome = true <;> simp [h]

structure Link where
  href : String
  role : Option Iri
  title : Option String
  deriving DecidableEq, Repr

/-- Label shown for a link (e.g. in a table of links or a hover tooltip): the `xlink:title`
  description when supplied, otherwise the raw reference. -/
def linkLabel (l : Link) : String := l.title.getD l.href

/-- The title is optional; when supplied it describes the resource whatever the reference or
  role, and when absent nothing is inferred from the role. -/
theorem title_describes_resource (h1 h2 t : String) (r1 r2 : Option Iri) :
    linkLabel ⟨h1, r1, some t⟩ = t ∧ linkLabel ⟨h1, r1, some t⟩ = linkLabel ⟨h2, r2, some t⟩ ∧
    linkLabel ⟨h1, r1, none⟩ = linkLabel ⟨h1, r2, none⟩ := ⟨rfl, rfl, rfl⟩

def xlinkNs : String := "http://www.w3.org/1999/xlink"

/-- Namespace well-formedness: every prefix used for an XLink attribute is declared to the
  XLink namespace in scope. -/
def xlinkDeclared (decls : List (String × String)) (usedPrefixes : List String) : Bool :=
  usedPrefixes.all fun p => decls.lookup p == some xlinkNs

theorem xlink_declaration_required (decls : List (String × String)) (used : List String)
    (h : xlinkDeclared decls used = true) : ∀ p ∈ used, decls.lookup p = some xlinkNs := by
  intro p hp
  simp only [xlinkDeclared, List.all_eq_true, beq_iff_eq] at h
  exact h p hp

theorem undeclared_prefix_rejected :
    xlinkDeclared [] ["xlink"] = false ∧ xlinkDeclared [("xlink", xlinkNs)] ["xlink"] = true := by
  decide

/-- XML Base: a relative reference gets the base's scheme and merged path; an absolute one is
  kept; and the absolute version is what is used (resolving it again changes nothing). -/
theorem relative_resolved_by_xml_base (base rel : Iri) (hb : base.scheme.isSome) :
    (resolve base rel).scheme.isSome ∧
    (rel.scheme.isSome → resolve base rel = rel) ∧
    (rel.scheme = none → resolve base rel = ⟨base.scheme, base.rest ++ rel.rest⟩) ∧
    hrefUri base (resolve base rel) = hrefUri base rel := by
  have habs : (resolve base rel).scheme.isSome := by
    unfold resolve; cases h : rel.scheme <;> simp_all
  have keep : ∀ x : Iri, x.scheme.isSome → resolve base x = x := by
    intro x hx; unfold resolve; cases h' : x.scheme <;> simp_all
  refine ⟨habs, keep rel, fun h => by simp [resolve, h], ?_⟩
  simp only [hrefUri, keep _ habs]

/-- Role of a link: only a supplied (absolute) `xlink:role` value; nothing is inferred when the
  attribute is absent. -/
def linkRole (l : Link) : Option Iri := inferredRole l.role

theorem no_role_inferred (l : Link) :
    (l.role = none → linkRole l = none) ∧
    (∀ r, linkRole l = some r → l.role = some r) := by
  refine ⟨fun h => by simp [linkRole, inferredRole, h], fun r h => ?_⟩
  simp only [linkRole, inferredRole] at h
  cases hr : l.role with
  | none => simp [hr] at h
  | some v => rw [hr] at h; exact (Option.filter_eq_some_iff.mp h).1 ▸ rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Linking"
  let a := "spec:linking.html#xlinkRefAttrs"
  [ ⟨``href_resolved_to_uri, .spec, s, a, "-", ["linking.xlinkRefAttrs#1", "attribute.xlink:href"],
      "xlink:href is resolved to an absolute IRI and converted to a URI before use."⟩,
    ⟨``relative_resolved_by_xml_base, .spec, s, a, "-", ["linking.xlinkRefAttrs#2", "attribute.xml:base"],
      "Relative IRIs are made absolute by XML Base before use; absolute ones are kept."⟩,
    ⟨``no_role_inferred, .spec, s, a, "-", ["linking.xlinkRefAttrs#4", "attribute.xlink:role"],
      "Without an xlink:role value no role is inferred; any role is the supplied value."⟩,
    ⟨``role_must_be_absolute, .spec, s, a, "-", ["linking.xlinkRefAttrs#3"],
      "Role IRIs must be absolute; a missing or relative role infers no role."⟩,
    ⟨``title_describes_resource, .spec, s, a, "-",
      ["linking.xlinkRefAttrs#5", "linking.xlinkRefAttrs#6"],
      "xlink:title is optional; when supplied it is the resource's human-readable description."⟩,
    ⟨``xlink_declaration_required, .spec, s, a, "-", ["linking.xlinkRefAttrs#7"],
      "XLink attributes require their prefix to be declared to the XLink namespace."⟩,
    ⟨``undeclared_prefix_rejected, .spec, s, a, "-", ["linking.xlinkRefAttrs#7"],
      "An xlink: attribute without an XLink namespace declaration is not namespace-compliant."⟩ ]

end SvgSkiaLean.Spec.Linking.XlinkRefAttrs
