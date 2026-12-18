import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.9.2 The `color-profile` element: lookup order and rendering intent

  * With both `local` and `xlink:href`, the locally installed profile is searched first; the
    `xlink:href` resource is used only when the local profile is not available.
  * Image content with an embedded profile is rendered with the intent stored in that profile;
    otherwise the current profile is used and the element's `rendering-intent` is forced,
    overriding any intent stored in the profile itself.
-/

namespace SvgSkiaLean.Spec.Color.ColorProfileElement

inductive Intent | auto | perceptual | relativeColorimetric | saturation | absoluteColorimetric
  deriving DecidableEq, Repr

structure Profile where
  name : String
  storedIntent : Intent
  deriving DecidableEq, Repr

/-- `local` lookup in the installed-profile set, then `xlink:href` fetch. -/
def fetchProfile (installed : String → Option Profile) (fetch : String → Option Profile)
    (localName href : Option String) : Option Profile :=
  (localName.bind installed).orElse fun _ => href.bind fetch

theorem local_searched_first (installed fetch : String → Option Profile) (l h : String)
    (p : Profile) :
    (installed l = some p → fetchProfile installed fetch (some l) (some h) = some p) ∧
    (installed l = none → fetchProfile installed fetch (some l) (some h) = fetch h) := by
  constructor <;> intro hp <;> simp [fetchProfile, hp]

structure ImageContent where
  embedded : Option Profile
  deriving DecidableEq, Repr

/-- Profile and intent used to render image content. -/
def renderProfile (img : ImageContent) (current : Profile) (forced : Intent) : Profile × Intent :=
  match img.embedded with
  | some p => (p, p.storedIntent)
  | none => (current, forced)

theorem embedded_intent_respected (img : ImageContent) (current : Profile) (forced : Intent)
    (p : Profile) (h : img.embedded = some p) :
    renderProfile img current forced = (p, p.storedIntent) := by
  simp [renderProfile, h]

theorem forced_intent_overrides (img : ImageContent) (current : Profile) (forced : Intent)
    (h : img.embedded = none) :
    renderProfile img current forced = (current, forced) ∧
    (current.storedIntent ≠ forced → (renderProfile img current forced).2 ≠ current.storedIntent) := by
  simp only [renderProfile, h]
  exact ⟨trivial, fun hne heq => hne heq.symm⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Color"
  let a := "spec:color.html#ColorProfileElement"
  [ ⟨``local_searched_first, .spec, s, a, "-", ["color.ColorProfileElement#1", "element.color-profile"],
      "A local profile is used when available; otherwise the xlink:href resource is fetched."⟩,
    ⟨``embedded_intent_respected, .spec, s, a, "-", ["color.ColorProfileElement#2"],
      "Images with an embedded profile use the intent stored in that profile."⟩,
    ⟨``forced_intent_overrides, .spec, s, a, "-", ["color.ColorProfileElement#3"],
      "Otherwise the current profile is used with the forced intent, overriding the stored one."⟩ ]

end SvgSkiaLean.Spec.Color.ColorProfileElement
