import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.1.2 The `svg` element: `version` and `baseProfile`

  * For SVG 1.1 content `version` should be `1.1` (SVG 1.0 fixed it to `1.0`): the version
    attribute identifies the language version the fragment conforms to.
  * Each SVG profile defines its own `baseProfile` text; distinct profiles have distinct
    texts, so the attribute identifies the minimum profile (default `none`). It is metadata
    only: it imposes no processing restrictions.
-/

namespace SvgSkiaLean.Spec.Struct.SVGElement

inductive LangVersion | svg10 | svg11
  deriving DecidableEq, Repr

def versionText : LangVersion → String | .svg10 => "1.0" | .svg11 => "1.1"

def versionOf (s : String) : Option LangVersion :=
  if s = "1.0" then some .svg10 else if s = "1.1" then some .svg11 else none

theorem version_attribute (v : LangVersion) :
    versionOf (versionText v) = some v ∧ versionText .svg11 = "1.1" ∧ versionOf "2" = none := by
  cases v <;> decide

inductive Profile | full | basic | tiny
  deriving DecidableEq, Repr

def baseProfileText : Profile → String | .full => "full" | .basic => "basic" | .tiny => "tiny"

def profileOf (s : Option String) : Option Profile :=
  match s with
  | some "full" => some .full
  | some "basic" => some .basic
  | some "tiny" => some .tiny
  | _ => none

/-- Rendering does not depend on `baseProfile` (metadata only). -/
def render {D R : Type} (r : D → R) (doc : D) (_baseProfile : Option String) : R := r doc

theorem profile_texts (p q : Profile) {D R : Type} (r : D → R) (d : D) (s t : Option String) :
    (baseProfileText p = baseProfileText q → p = q) ∧ profileOf (some (baseProfileText p)) = some p ∧
    profileOf none = none ∧ render r d s = render r d t := by
  refine ⟨?_, by cases p <;> rfl, rfl, rfl⟩
  cases p <;> cases q <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:struct.html#SVGElement"
  [ ⟨``version_attribute, .spec, "Spec/Struct", a, "-", ["struct.SVGElement#1", "attribute.version"],
      "version=\"1.1\" identifies SVG 1.1 content; other values do not."⟩,
    ⟨``profile_texts, .spec, "Spec/Struct", a, "-", ["struct.SVGElement#2", "attribute.baseProfile"],
      "Each profile defines a distinct baseProfile text; the attribute does not affect rendering."⟩ ]

end SvgSkiaLean.Spec.Struct.SVGElement
