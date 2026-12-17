/-!
  # SvgSkiaLean.Core.LawEntry

  Shared verified-law registry record. Every proof module ends with a co-located
  `def laws : List LawEntry` whose `theoremName` fields are written with double-backtick
  name literals (``` ``foo ```), so a renamed/removed theorem is a *compile error*, not a
  stale registry row. `Registry.lean` aggregates every module's `laws`.
-/

namespace SvgSkiaLean.Core.LawEntry

/-- What kind of guarantee a law provides. -/
inductive LawKind
  /-- Formalisation of normative W3C SVG 1.1 text (`Spec/`). -/
  | spec
  /-- Model of a concrete Svg.Skia source file (`Src/`). -/
  | impl
  /-- Backend-agnostic rendering contract reusable by any renderer (`Backend/`). -/
  | backend
  /-- Time-complexity / work bound (`Performance/`). -/
  | perf
  /-- Memory / allocation bound (`Performance/`). -/
  | memory
  /-- Cross-layer soundness: spec ↔ model ↔ scene ↔ commands ↔ backend (`Interconnected/`). -/
  | interconnected
  /-- Machine-checked catalog invariant (`Catalogs/`). -/
  | catalog
  deriving Repr, DecidableEq, Inhabited

def LawKind.tag : LawKind → String
  | .spec => "spec" | .impl => "impl" | .backend => "backend" | .perf => "perf"
  | .memory => "memory" | .interconnected => "interconnected" | .catalog => "catalog"

structure LawEntry where
  /-- Fully qualified theorem name (checked at elaboration via ``` ``name ```). -/
  theoremName : Lean.Name
  kind        : LawKind
  /-- Short subsystem label, e.g. `ShimSkiaSharp/SKMatrix`. -/
  subsystem   : String
  /-- Repo-relative anchor: a source file (`src/...cs`) or a spec page (`spec:coords.html#...`). -/
  sourceFile  : String
  /-- Line range in `sourceFile` (`L10-L42`) or `-` for spec anchors. -/
  sourceLines : String
  /-- W3C spec catalog ids this law discharges (see `Catalogs/SpecCatalog*.lean`). -/
  specRefs    : List String
  summary     : String
  deriving Repr, Inhabited

end SvgSkiaLean.Core.LawEntry
