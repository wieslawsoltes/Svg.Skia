import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PathingService.cs — non-positive arc radii (Chrome-aligned)

  SVG 1.1 F.5 (implnote.PathElementImplementationNotes#6) calls a non-positive arc radius an
  error. F.6.2, which browsers follow, says instead: a zero radius makes the arc a straight line,
  and a negative radius uses its absolute value. Chrome, checked over HTTP, draws `A0 0` as a line
  and `A-25 -25` exactly like `A25 25`. Svg.Skia does the same: the parser keeps absolute radii
  and `ToPath` draws a `LineTo` when a radius is (near) zero.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PathingArcRadius

inductive Seg | line | arc (rx ry : Nat)
  deriving DecidableEq

/-- Parser (absolute radii) followed by `ToPath`'s zero-radius check. -/
def segment (rx ry : Int) : Seg :=
  if rx.natAbs = 0 ∨ ry.natAbs = 0 then .line else .arc rx.natAbs ry.natAbs

theorem zero_radius_is_line (ry : Int) : segment 0 ry = .line := by simp [segment]

theorem negative_radius_uses_absolute (rx ry : Int) : segment (-rx) (-ry) = segment rx ry := by
  simp [segment, Int.natAbs_neg]

theorem chrome_probe : segment (-25) (-25) = .arc 25 25 ∧ segment 0 0 = .line := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PathingService"
  let f := "src/Svg.Model/Services/PathingService.cs"
  let r := ["implnote.PathElementImplementationNotes#6"]
  [ ⟨``zero_radius_is_line, .impl, s, f, "L386-L411", r, "A zero arc radius draws a line (F.6.2, Chrome; Chrome-aligned, #635)."⟩,
    ⟨``negative_radius_uses_absolute, .impl, s, f, "L386-L411", r, "Negative radii use their absolute value (F.6.2, Chrome)."⟩,
    ⟨``chrome_probe, .impl, s, f, "L386-L411", r, "Matches the Chrome probe."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PathingArcRadius
