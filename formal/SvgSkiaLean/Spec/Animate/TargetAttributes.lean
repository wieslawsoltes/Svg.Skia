import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.6 Attributes to identify the target attribute: namespace prefixes

  A prefixed `attributeName` (`xlink:href`) is resolved with the namespace declarations in
  scope of the *target* element: the chain of `xmlns:*` declaration maps from the target up to
  the root, the innermost binding winning. An unprefixed attribute name is in no namespace, and
  an unbound prefix cannot be resolved.
-/

namespace SvgSkiaLean.Spec.Animate.TargetAttributes

/-- `xmlns:prefix="iri"` declarations of one element. -/
abbrev Decls := List (String × String)

/-- In-scope namespace chain: declarations of an element, then of its ancestors. -/
def lookupNs : List Decls → String → Option String
  | [], _ => none
  | d :: rest, p => (d.lookup p).orElse fun _ => lookupNs rest p

structure AttrName where
  pfx : Option String
  localName : String
  deriving DecidableEq, Repr

/-- Expanded name `(namespace?, local)` of `attributeName` in the given scope chain. -/
def resolveAttr (chain : List Decls) (n : AttrName) : Option (Option String × String) :=
  match n.pfx with
  | none => some (none, n.localName)
  | some p => (lookupNs chain p).map fun ns => (some ns, n.localName)

/-- A document assigns each element its in-scope chain; the animation resolves against the
  target's chain, whatever element carries the animation. -/
def animatedAttr {E : Type} (scopeOf : E → List Decls) (target : E) (n : AttrName) :
    Option (Option String × String) :=
  resolveAttr (scopeOf target) n

theorem lookup_sound : ∀ (chain : List Decls) (p ns : String),
    lookupNs chain p = some ns → ∃ d ∈ chain, d.lookup p = some ns
  | [], _, _, h => by simp [lookupNs] at h
  | d :: rest, p, ns, h => by
    unfold lookupNs at h
    cases hd : d.lookup p with
    | some v => rw [hd] at h; cases h; exact ⟨d, by simp, hd⟩
    | none =>
      rw [hd] at h
      obtain ⟨d', hm, hl⟩ := lookup_sound rest p ns h
      exact ⟨d', by simp [hm], hl⟩

theorem target_scope_resolution {E : Type} (scopeOf : E → List Decls) (target : E)
    (d : Decls) (rest : List Decls) (p l ns : String) (hs : scopeOf target = d :: rest) :
    (d.lookup p = some ns → animatedAttr scopeOf target ⟨some p, l⟩ = some (some ns, l)) ∧
    (d.lookup p = none →
      animatedAttr scopeOf target ⟨some p, l⟩ = resolveAttr rest ⟨some p, l⟩) ∧
    animatedAttr scopeOf target ⟨none, l⟩ = some (none, l) := by
  refine ⟨fun h => ?_, fun h => ?_, rfl⟩ <;>
    simp [animatedAttr, resolveAttr, hs, lookupNs, h]

theorem resolved_namespace_declared {E : Type} (scopeOf : E → List Decls) (target : E)
    (p l ns : String) (h : animatedAttr scopeOf target ⟨some p, l⟩ = some (some ns, l)) :
    ∃ d ∈ scopeOf target, d.lookup p = some ns := by
  simp only [animatedAttr, resolveAttr, Option.map_eq_some_iff, Prod.mk.injEq,
    Option.some.injEq] at h
  obtain ⟨v, hv, rfl, -⟩ := h
  exact lookup_sound _ p v hv

/-- Example: the animation's own scope binds `x` differently from the target's scope. -/
theorem target_scope_example :
    let scopeOf : Bool → List Decls := fun b =>
      if b then [[("x", "http://www.w3.org/1999/xlink")]] else [[("x", "urn:other")]]
    animatedAttr scopeOf true ⟨some "x", "href"⟩ = some (some "http://www.w3.org/1999/xlink", "href") ∧
    animatedAttr scopeOf true ⟨some "y", "href"⟩ = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#TargetAttributes"
  [ ⟨``target_scope_resolution, .spec, s, a, "-", ["animate.TargetAttributes#1", "attribute.attributeName"],
      "A prefixed attributeName resolves with the innermost binding in the target element's scope."⟩,
    ⟨``resolved_namespace_declared, .spec, s, a, "-", ["animate.TargetAttributes#1"],
      "A resolved namespace is one declared in scope of the target element."⟩,
    ⟨``target_scope_example, .spec, s, a, "-", ["animate.TargetAttributes#1"],
      "The target's scope, not the animation's, decides the namespace; unbound prefixes fail."⟩ ]

end SvgSkiaLean.Spec.Animate.TargetAttributes
