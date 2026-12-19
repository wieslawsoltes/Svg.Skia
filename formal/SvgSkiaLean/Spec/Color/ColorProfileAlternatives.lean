import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.9.1 Alternative ways of specifying a color profile

  When the same profile name is declared both by `@color-profile` rules and by `color-profile`
  elements, the user agent first locates the profile through the `@color-profile` rules, and
  only falls back to the `color-profile` element when no rule locates it.
-/

namespace SvgSkiaLean.Spec.Color.ColorProfileAlternatives

/-- A declaration: profile name and the location it gives (if it can be located). -/
abbrev Decl := String × Option String

def locateIn (ds : List Decl) (name : String) : Option String :=
  (ds.find? (·.1 == name)).bind (·.2)

/-- Profile lookup: `@color-profile` rules first, then `color-profile` elements. -/
def locateProfile (rules elements : List Decl) (name : String) : Option String :=
  (locateIn rules name).orElse fun _ => locateIn elements name

theorem rules_take_precedence (rules elements : List Decl) (name loc : String) :
    (locateIn rules name = some loc → locateProfile rules elements name = some loc) ∧
    (locateIn rules name = none → locateProfile rules elements name = locateIn elements name) := by
  constructor <;> intro h <;> simp [locateProfile, h]

theorem precedence_example :
    locateProfile [("p", some "css.icc")] [("p", some "elem.icc")] "p" = some "css.icc" ∧
    locateProfile [("p", none)] [("p", some "elem.icc")] "p" = some "elem.icc" ∧
    locateProfile [] [("p", some "elem.icc")] "q" = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:color.html#ColorProfileAlternatives"
  [ ⟨``rules_take_precedence, .spec, "Spec/Color", a, "-", ["color.ColorProfileAlternatives#1"],
      "A profile named by both mechanisms is located via @color-profile rules first."⟩,
    ⟨``precedence_example, .spec, "Spec/Color", a, "-", ["color.ColorProfileAlternatives#1"],
      "Rule location wins; the element is used only when the rules cannot locate the profile."⟩ ]

end SvgSkiaLean.Spec.Color.ColorProfileAlternatives
