import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.13 The `set` element: argument type

  The `to` argument of `set` must match the type of the target attribute: it is parsed with
  the attribute's grammar, and a mismatch is an error rather than a silently applied value.
-/

namespace SvgSkiaLean.Spec.Animate.SetElement

inductive AttrType | length | color | keyword (allowed : List String)
  deriving DecidableEq, Repr

inductive Value | len (v : Nat) | rgb (r g b : Nat) | kw (k : String)
  deriving DecidableEq, Repr

def parseNat (cs : List Char) : Option Nat :=
  if cs ≠ [] ∧ cs.all Char.isDigit then some (cs.foldl (fun n c => 10 * n + (c.toNat - 48)) 0)
  else none

/-- Abstract per-type parser (digits for lengths, `#rgb`-style colours, listed keywords). -/
def parse : AttrType → String → Option Value
  | .length, s => (parseNat s.toList).map Value.len
  | .color, s => if s = "red" then some (.rgb 255 0 0) else if s = "black" then some (.rgb 0 0 0) else none
  | .keyword ks, s => if s ∈ ks then some (.kw s) else none

def applySet (ty : AttrType) (arg : String) : Except String Value :=
  match parse ty arg with
  | some v => .ok v
  | none => .error "set: argument does not match the attribute type"

theorem set_argument_matches_type (ty : AttrType) (arg : String) (v : Value) :
    (applySet ty arg = .ok v ↔ parse ty arg = some v) ∧
    (parse ty arg = none → ∃ e, applySet ty arg = .error e) := by
  unfold applySet
  constructor
  · cases h : parse ty arg <;> simp
  · intro h; simp [h]

theorem set_argument_examples :
    (applySet .length "12").toOption = some (.len 12) ∧
    (applySet .length "red").toOption = none ∧
    (applySet (.keyword ["visible", "hidden"]) "hidden").toOption = some (.kw "hidden") ∧
    (applySet (.keyword ["visible", "hidden"]) "12").toOption = none := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``set_argument_matches_type, .spec, "Spec/Animate", "spec:animate.html#SetElement", "-",
      ["animate.SetElement#1", "element.set"],
      "set applies its argument only when it parses with the attribute's type; otherwise error."⟩,
    ⟨``set_argument_examples, .spec, "Spec/Animate", "spec:animate.html#SetElement", "-",
      ["animate.SetElement#1"],
      "Type-mismatched set arguments are rejected (length vs colour, keyword sets)."⟩ ]

end SvgSkiaLean.Spec.Animate.SetElement
