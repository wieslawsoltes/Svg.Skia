import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §7.1 Coordinate systems: information given to the user agent

  After viewport negotiation the user agent receives the viewport size in pixels and —
  highly desirable but not required — the real-world size of one `px`. When it is supplied,
  absolute units render at their true physical size; when it is not, the user agent falls back
  to the CSS reference of 96 px per inch (0.26458… mm per px).
-/

namespace SvgSkiaLean.Spec.Coords.Introduction

/-- Default real-world size of a px in millimetres (25.4 mm / 96). -/
def defaultPxMm : Rat := 254 / 960

def pxSize (supplied : Option Rat) : Rat := supplied.getD defaultPxMm

/-- Pixels used for a length given in millimetres. -/
def mmToPx (supplied : Option Rat) (mm : Rat) : Rat := mm / pxSize supplied

theorem px_size_information (p mm : Rat) (hp : p ≠ 0) :
    mmToPx (some p) mm * p = mm ∧ mmToPx none (254 / 10) = 96 ∧ pxSize none ≠ 0 := by
  refine ⟨?_, by decide +kernel, by decide +kernel⟩
  simp only [mmToPx, pxSize, Option.getD_some]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``px_size_information, .spec, "Spec/Coords", "spec:coords.html#Introduction", "-",
      ["coords.Introduction#1"],
      "A supplied px size makes absolute lengths physically exact; otherwise 96 px/in is used."⟩ ]

end SvgSkiaLean.Spec.Coords.Introduction
