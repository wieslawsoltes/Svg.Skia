import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §1.5 Terminology: RFC 2119 key words

  The key words are interpreted as in RFC 2119: MUST/REQUIRED/SHALL are absolute requirements,
  MUST NOT/SHALL NOT absolute prohibitions, SHOULD/RECOMMENDED and SHOULD NOT strong but not
  absolute advice, MAY/OPTIONAL truly optional. Conformance is therefore decided by the
  absolute requirements and prohibitions only.
-/

namespace SvgSkiaLean.Spec.Intro.Terminology

inductive Keyword | must | mustNot | required | shall | shallNot | should | shouldNot
  | recommended | may | optional
  deriving DecidableEq, Repr

inductive Level | absolute | prohibition | recommendation | discouraged | optional
  deriving DecidableEq, Repr

def level : Keyword → Level
  | .must | .required | .shall => .absolute
  | .mustNot | .shallNot => .prohibition
  | .should | .recommended => .recommendation
  | .shouldNot => .discouraged
  | .may | .optional => .optional

def binding (l : Level) : Bool := l == .absolute || l == .prohibition

/-- A statement and whether the implementation complies with it. -/
def conforms (stmts : List (Keyword × Bool)) : Bool :=
  stmts.all fun s => !binding (level s.1) || s.2

theorem synonyms :
    level .must = level .required ∧ level .must = level .shall ∧
    level .mustNot = level .shallNot ∧ level .should = level .recommended ∧
    level .may = level .optional := by decide

theorem only_absolute_keywords_bind (stmts : List (Keyword × Bool)) (k : Keyword) (pre : List (Keyword × Bool)) :
    (binding (level k) = false → conforms (pre ++ (k, false) :: stmts) = conforms (pre ++ stmts)) ∧
    (binding (level k) = true → conforms (pre ++ (k, false) :: stmts) = false) := by
  constructor <;> intro h <;> simp [conforms, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:intro.html#Terminology"
  [ ⟨``synonyms, .spec, "Spec/Intro", a, "-", ["intro.Terminology#1"],
      "RFC 2119 synonyms (MUST/REQUIRED/SHALL, SHOULD/RECOMMENDED, MAY/OPTIONAL) agree."⟩,
    ⟨``only_absolute_keywords_bind, .spec, "Spec/Intro", a, "-", ["intro.Terminology#1"],
      "Violating MUST/SHALL breaks conformance; SHOULD/MAY statements do not."⟩ ]

end SvgSkiaLean.Spec.Intro.Terminology
