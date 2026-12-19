import LeanTesting.LawEntry

/-!
  # SvgSkiaLean.Core.LawEntry

  The verified-law registry record now comes from the shared LeanTesting package
  (`externals/LeanTesting/lean`, `LeanTesting.LawEntry`); this module re-exports it under the
  namespace every proof module opens, so `open SvgSkiaLean.Core.LawEntry in def laws : List LawEntry`
  keeps working unchanged. Every proof module ends with a co-located `def laws : List LawEntry`
  whose theorem names are double-backtick literals, so a renamed or removed theorem is a compile
  error; `Registry.lean` aggregates them and `Audit.lean` audits them with `LeanTesting.Audit`.
-/

namespace SvgSkiaLean.Core.LawEntry

export LeanTesting (LawKind LawEntry)

end SvgSkiaLean.Core.LawEntry
