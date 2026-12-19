import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.9 Specifying whether external resources are required for proper rendering

  `externalResourcesRequired="true"` on an element (applying to everything inside a container)
  makes the external resources it references — and, since any style sheet may affect it, all
  style sheets — *required*. Until every required resource is available, parsed and ready,
  progressive rendering is suspended, `SVGLoad` is not fired and the animation timeline does
  not begin. A timeout on a required resource puts the document in an error state, which lasts
  until all required resources are available. With the default `false`, external resources are
  optional and rendering proceeds without them.
-/

namespace SvgSkiaLean.Spec.Struct.ExternalResourcesRequired

inductive Status | pending | ready | timedOut
  deriving DecidableEq, Repr

structure Res where
  external : Bool
  styleSheet : Bool
  /-- referenced by an element whose effective `externalResourcesRequired` is true -/
  referencedByRequired : Bool
  status : Status
  deriving DecidableEq, Repr

/-- Effective value for an element: set on itself or on any ancestor container. -/
def effectiveERR (selfAndAncestors : List Bool) : Bool := selfAndAncestors.any id

/-- `anyERR`: some element of the document has effective `externalResourcesRequired="true"`. -/
def required (anyERR : Bool) (r : Res) : Bool :=
  r.external && (r.referencedByRequired || (anyERR && r.styleSheet))

def allRequiredReady (anyERR : Bool) (rs : List Res) : Bool :=
  rs.all fun r => !required anyERR r || r.status == .ready

def svgLoadFires (anyERR : Bool) (rs : List Res) : Bool := allRequiredReady anyERR rs
def timelineBegins (anyERR : Bool) (rs : List Res) : Bool := allRequiredReady anyERR rs
def progressiveRendering (anyERR : Bool) (rs : List Res) : Bool := allRequiredReady anyERR rs

def inError (anyERR : Bool) (rs : List Res) : Bool :=
  rs.any fun r => required anyERR r && r.status == .timedOut

theorem required_resources (anyERR : Bool) (r : Res) :
    (required anyERR r = true ↔ r.external = true ∧
      (r.referencedByRequired = true ∨ (anyERR = true ∧ r.styleSheet = true))) ∧
    effectiveERR [false, true, false] = true ∧ effectiveERR [false, false] = false := by
  refine ⟨?_, rfl, rfl⟩
  simp [required]

theorem optional_by_default (rs : List Res) (h : ∀ r ∈ rs, r.referencedByRequired = false) :
    allRequiredReady false rs = true ∧ inError false rs = false := by
  constructor
  · simp only [allRequiredReady, List.all_eq_true]
    intro r hr; simp [required, h r hr]
  · simp only [inError, List.any_eq_false]
    intro r hr; simp [required, h r hr]

theorem missing_required_suspends (anyERR : Bool) (rs : List Res) (r : Res) (hr : r ∈ rs)
    (hreq : required anyERR r = true) (hs : r.status ≠ .ready) :
    svgLoadFires anyERR rs = false ∧ timelineBegins anyERR rs = false ∧
    progressiveRendering anyERR rs = false := by
  have : allRequiredReady anyERR rs = false := by
    simp only [allRequiredReady, List.all_eq_false]
    exact ⟨r, hr, by simp [hreq, hs]⟩
  exact ⟨this, this, this⟩

theorem timeout_error_state (anyERR : Bool) (rs : List Res) :
    (∀ r ∈ rs, required anyERR r = true → r.status = .timedOut → inError anyERR rs = true) ∧
    (inError anyERR rs = true → allRequiredReady anyERR rs = false) := by
  constructor
  · intro r hr hreq ht
    simp only [inError, List.any_eq_true]
    exact ⟨r, hr, by simp [hreq, ht]⟩
  · intro h
    simp only [inError, List.any_eq_true, Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨r, hr, hreq, ht⟩ := h
    simp only [allRequiredReady, List.all_eq_false]
    exact ⟨r, hr, by simp [hreq, ht]⟩

theorem style_sheets_required (r : Res) (he : r.external = true) (hs : r.styleSheet = true) :
    required true r = true := by simp [required, he, hs]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  let a := "spec:struct.html#ExternalResourcesRequired"
  [ ⟨``required_resources, .spec, s, a, "-",
      ["struct.ExternalResourcesRequired#1", "struct.ExternalResourcesRequired#2",
       "struct.ExternalResourcesRequired#3", "struct.ExternalResourcesRequired#4",
       "attribute.externalResourcesRequired"],
      "externalResourcesRequired=true (on the element or a container) makes external refs required."⟩,
    ⟨``optional_by_default, .spec, s, a, "-",
      ["struct.ExternalResourcesRequired#1", "struct.ExternalResourcesRequired#3"],
      "By default external resources are optional: loading and rendering never wait for them."⟩,
    ⟨``missing_required_suspends, .spec, s, a, "-", ["struct.ExternalResourcesRequired#5"],
      "A missing required resource suspends progressive rendering, SVGLoad and the timeline."⟩,
    ⟨``timeout_error_state, .spec, s, a, "-",
      ["struct.ExternalResourcesRequired#6", "struct.ExternalResourcesRequired#7"],
      "A required-resource timeout is an error state lasting until all required resources load."⟩,
    ⟨``style_sheets_required, .spec, s, a, "-", ["struct.ExternalResourcesRequired#8"],
      "With externalResourcesRequired=true every external style sheet is required."⟩ ]

end SvgSkiaLean.Spec.Struct.ExternalResourcesRequired
