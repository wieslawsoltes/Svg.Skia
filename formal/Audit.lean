import LeanTesting.Audit
import SvgSkiaLean.Registry

/-!
  # SvgSkiaLean kernel axiom auditor and law catalog generator (`Audit.lean`)

  Runs the shared auditor (`LeanTesting.Audit`, from the LeanTesting Lake package) over
  `SvgSkiaLean.Registry.allLaws`: every registered law must be a theorem, registered once, and use
  only `propext`, `Classical.choice` and `Quot.sound`; every declaration under `SvgSkiaLean` is swept
  for `sorryAx` and custom axioms. `lake env lean --run Audit.lean write` emits
  `build/laws-manifest.json` and `build/LAWS.md`.
-/

def main (args : List String) : IO UInt32 :=
  LeanTesting.Audit.run
    { suite := `SvgSkiaLean, leanFilePrefix := "formal/", label := "svgskia-audit" }
    SvgSkiaLean.Registry.allLaws args
