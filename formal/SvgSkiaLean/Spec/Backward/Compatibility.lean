import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 Chapter 22 Backwards compatibility

  Parent grammars embed SVG with an alternate representation: the first alternative whose media
  type the user agent supports is shown (a `switch`-like selection keyed on the MIME type).
  SVG 1.0 content (`version="1.0"`) is accepted by SVG 1.1 user agents.
-/

namespace SvgSkiaLean.Spec.Backward.Compatibility

def chooseAlternative (supported : String → Bool) (alts : List String) : Option String :=
  alts.find? supported

theorem alternate_representation :
    chooseAlternative (fun t => t == "image/png") ["image/svg+xml", "image/png"] = some "image/png" ∧
    chooseAlternative (fun _ => true) ["image/svg+xml", "image/png"] = some "image/svg+xml" ∧
    chooseAlternative (fun _ => false) ["image/svg+xml"] = none := by decide

def versionAccepted (v : String) : Bool := v == "1.0" || v == "1.1"

theorem versions : versionAccepted "1.0" = true ∧ versionAccepted "1.1" = true ∧
    versionAccepted "2.0" = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Backward"
  [ ⟨``alternate_representation, .spec, s, "spec:backward.html#BackwardsCompatibility", "-",
      ["backward.Chapter"],
      "Embedding grammars show the first supported alternative representation."⟩,
    ⟨``versions, .spec, s, "spec:backward.html#BackwardsCompatibility", "-",
      ["backward.Chapter", "attribute.version"],
      "SVG 1.1 user agents accept version 1.0 and 1.1 content."⟩ ]

end SvgSkiaLean.Spec.Backward.Compatibility
