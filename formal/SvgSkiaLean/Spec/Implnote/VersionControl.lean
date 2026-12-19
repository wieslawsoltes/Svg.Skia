import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §F.3 Version control

  The user agent verifies the DOCTYPE public identifier or the `xmlns` namespace of the `svg`
  element. Documents with missing or unsupported (e.g. future) version information need not be
  rendered; where the environment allows, the user is alerted and offered an alternative.
  Working-draft identifiers trigger an alert, and working-draft content should be upgraded to
  the Recommendation identifiers.
-/

namespace SvgSkiaLean.Spec.Implnote.VersionControl

inductive Version | svg10 | svg11 | workingDraft | future
  deriving DecidableEq, Repr

def svgNs : String := "http://www.w3.org/2000/svg"

/-- Version identified by a DOCTYPE public identifier. -/
def ofPublicId : String → Option Version
  | "-//W3C//DTD SVG 1.0//EN" => some .svg10
  | "-//W3C//DTD SVG 1.1//EN" => some .svg11
  | "-//W3C//DTD SVG 20001102//EN" => some .workingDraft
  | "-//W3C//DTD SVG 2.0//EN" => some .future
  | _ => none

/-- Version identified by the `svg` element's namespace. -/
def ofNamespace : String → Option Version
  | "http://www.w3.org/2000/svg" => some .svg11
  | "http://www.w3.org/2000/svg-20000303-stylable" => some .workingDraft
  | _ => none

structure DocInfo where
  publicId : Option String
  xmlns : Option String
  deriving DecidableEq, Repr

def identify (d : DocInfo) : Option Version :=
  (d.publicId.bind ofPublicId).orElse fun _ => d.xmlns.bind ofNamespace

def supported (v : Version) : Bool := v == .svg10 || v == .svg11

/-- Whether the agent is obliged to render the document. -/
def mustRender (d : DocInfo) : Bool :=
  match identify d with
  | some v => supported v
  | none => false

inductive Notice | none | unsupportedVersion (suggestUpgrade : Bool) | workingDraftContent
  deriving DecidableEq, Repr

def notice (canAlert upgradeAvailable : Bool) (d : DocInfo) : Notice :=
  if !canAlert then .none else
  match identify d with
  | some .workingDraft => .workingDraftContent
  | some v => if supported v then .none else .unsupportedVersion upgradeAvailable
  | none => .unsupportedVersion upgradeAvailable

theorem version_verified (d : DocInfo) :
    (mustRender d = true → ∃ v, identify d = some v ∧ supported v = true) ∧
    identify ⟨some "-//W3C//DTD SVG 1.1//EN", none⟩ = some .svg11 ∧
    identify ⟨none, some svgNs⟩ = some .svg11 := by
  refine ⟨fun h => ?_, rfl, rfl⟩
  unfold mustRender at h
  split at h
  · rename_i v hv; exact ⟨v, hv, h⟩
  · cases h

theorem unsupported_need_not_render :
    mustRender ⟨none, none⟩ = false ∧ mustRender ⟨some "-//W3C//DTD SVG 2.0//EN", none⟩ = false ∧
    mustRender ⟨none, some "urn:unknown"⟩ = false := by decide

theorem unsupported_alert (d : DocInfo) (up : Bool) (h : mustRender d = false)
    (hw : identify d ≠ some .workingDraft) :
    notice true up d = .unsupportedVersion up ∧ notice false up d = .none := by
  refine ⟨?_, rfl⟩
  unfold mustRender at h
  unfold notice
  cases hi : identify d with
  | none => rfl
  | some v =>
    rw [hi] at h hw
    cases v <;> simp_all [supported]

theorem working_draft_alert (d : DocInfo) (up : Bool) (h : identify d = some .workingDraft) :
    notice true up d = .workingDraftContent := by
  simp [notice, h]

/-- Authoring upgrade of working-draft content to the Recommendation identifiers. -/
def upgrade (d : DocInfo) : DocInfo :=
  if identify d = some .workingDraft then ⟨some "-//W3C//DTD SVG 1.1//EN", some svgNs⟩ else d

theorem upgraded_content_supported (d : DocInfo) (h : identify d = some .workingDraft) :
    identify (upgrade d) = some .svg11 ∧ mustRender (upgrade d) = true := by
  unfold upgrade; rw [h]; exact ⟨rfl, rfl⟩

/-- Rendering is only obligatory for an identified, supported version. -/
theorem need_not_render_iff (d : DocInfo) :
    mustRender d = false ↔ (identify d = none ∨ ∃ v, identify d = some v ∧ supported v = false) := by
  unfold mustRender
  cases h : identify d with
  | none => simp
  | some v => cases hv : supported v <;> simp [hv]

/-- Missing version information: not required to render. -/
theorem missing_version_need_not_render (d : DocInfo) (hp : d.publicId = none)
    (hx : d.xmlns = none) : mustRender d = false := by
  simp [mustRender, identify, hp, hx]

/-- Future (or other unsupported) versions: not required to render. -/
theorem future_version_need_not_render (d : DocInfo) (h : identify d = some .future) :
    mustRender d = false := by
  simp [mustRender, h, supported]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Implnote"
  let a := "spec:implnote.html#VersionControl"
  [ ⟨``version_verified, .spec, s, a, "-", ["implnote.VersionControl#1"],
      "Rendering obligations follow a verified DOCTYPE public id or svg namespace."⟩,
    ⟨``unsupported_need_not_render, .spec, s, a, "-",
      ["implnote.VersionControl#2", "implnote.VersionControl#3"],
      "Missing, unknown or future versions need not be rendered."⟩,
    ⟨``need_not_render_iff, .spec, s, a, "-",
      ["implnote.VersionControl#2"],
      "For every document: rendering is optional iff the version is missing or unsupported."⟩,
    ⟨``missing_version_need_not_render, .spec, s, a, "-",
      ["implnote.VersionControl#2"],
      "A document without version information need not be rendered."⟩,
    ⟨``future_version_need_not_render, .spec, s, a, "-",
      ["implnote.VersionControl#3"],
      "Documents of future SVG versions need not be rendered."⟩,
    ⟨``unsupported_alert, .spec, s, a, "-", ["implnote.VersionControl#4"],
      "Where alerts are possible, unsupported versions are reported with the upgrade suggestion."⟩,
    ⟨``working_draft_alert, .spec, s, a, "-", ["implnote.VersionControl#5"],
      "Working-draft identifiers trigger a notification."⟩,
    ⟨``upgraded_content_supported, .spec, s, a, "-", ["implnote.VersionControl#6"],
      "Upgrading working-draft content to the Recommendation makes it supported."⟩ ]

end SvgSkiaLean.Spec.Implnote.VersionControl
