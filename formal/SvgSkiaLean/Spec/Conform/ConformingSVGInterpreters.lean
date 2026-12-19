import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §G.7 Conforming SVG interpreters

  * The XML parser handles every XML 1.0 and Namespaces-in-XML construct.
  * Static interpreters process the `SVG-static` features; dynamic interpreters additionally
    process `SVG-dynamic` and the required SVG DOM.
  * An interpreter must parse every SVG document correctly, but need not interpret the
    semantics of every feature correctly: conformance constrains parsing, not processing.
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGInterpreters

inductive XmlConstruct | element | attribute | entityRef | charRef | cdata | comment | pi
  | doctype | nsDecl | prefixedName
  deriving DecidableEq, Repr

def allXmlConstructs : List XmlConstruct :=
  [.element, .attribute, .entityRef, .charRef, .cdata, .comment, .pi, .doctype, .nsDecl, .prefixedName]

inductive Feature | svgStatic | svgDynamic | svgDom
  deriving DecidableEq, Repr

inductive Cls | static | dynamic
  deriving DecidableEq, Repr

def requiredFeatures : Cls → List Feature
  | .static => [.svgStatic]
  | .dynamic => [.svgStatic, .svgDynamic, .svgDom]

structure Interp (D T R : Type) where
  xml : List XmlConstruct
  features : List Feature
  parse : D → T
  process : T → R

def conforms {D T R : Type} (refParse : D → T) (c : Cls) (i : Interp D T R) : Prop :=
  (∀ x ∈ allXmlConstructs, x ∈ i.xml) ∧ (∀ f ∈ requiredFeatures c, f ∈ i.features) ∧
  ∀ d, i.parse d = refParse d

theorem xml_constructs_required {D T R : Type} (rp : D → T) (c : Cls) (i : Interp D T R)
    (h : conforms rp c i) : XmlConstruct.cdata ∈ i.xml ∧ XmlConstruct.nsDecl ∈ i.xml ∧
    XmlConstruct.entityRef ∈ i.xml :=
  ⟨h.1 _ (by decide), h.1 _ (by decide), h.1 _ (by decide)⟩

theorem static_and_dynamic_features {D T R : Type} (rp : D → T) (i : Interp D T R) :
    (conforms rp .static i → Feature.svgStatic ∈ i.features) ∧
    (conforms rp .dynamic i → conforms rp .static i ∧ Feature.svgDynamic ∈ i.features ∧
      Feature.svgDom ∈ i.features) := by
  refine ⟨fun h => h.2.1 _ (by decide), fun h => ⟨⟨h.1, ?_, h.2.2⟩, h.2.1 _ (by decide),
    h.2.1 _ (by decide)⟩⟩
  intro f hf
  simp [requiredFeatures] at hf
  subst hf; exact h.2.1 _ (by decide)

theorem parse_correct_semantics_free {D T R : Type} (rp : D → T) (c : Cls) (i : Interp D T R)
    (p' : T → R) :
    (conforms rp c i → ∀ d, i.parse d = rp d) ∧
    (conforms rp c i ↔ conforms rp c { i with process := p' }) := by
  exact ⟨fun h => h.2.2, Iff.rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Conform"
  let a := "spec:conform.html#ConformingSVGInterpreters"
  [ ⟨``xml_constructs_required, .spec, s, a, "-", ["conform.ConformingSVGInterpreters#1"],
      "A conforming interpreter's parser handles all XML 1.0 and XML-NS constructs."⟩,
    ⟨``static_and_dynamic_features, .spec, s, a, "-",
      ["conform.ConformingSVGInterpreters#2", "conform.ConformingSVGInterpreters#3"],
      "Static interpreters process SVG-static; dynamic ones add SVG-dynamic and the DOM."⟩,
    ⟨``parse_correct_semantics_free, .spec, s, a, "-",
      ["conform.ConformingSVGInterpreters#4", "conform.ConformingSVGInterpreters#5"],
      "Conformance requires correct parsing of every document but not correct semantics."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGInterpreters
