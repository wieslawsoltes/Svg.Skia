import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvgSettings.cs, SKSvgDrawEventArgs.cs — settings copy semantics.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgSettings

/-- Settings record (subset): flags, provider list, and per-document providers. -/
structure Settings where
  flags : List Bool
  providers : Option (List Nat)
  documentProviders : Option (List Nat)
  deriving DecidableEq

/-- `CopyTo`: copies flags and a fresh copy of the provider list, resets document providers. -/
def copyTo (src : Settings) : Settings := ⟨src.flags, src.providers.map id, none⟩

theorem copy_preserves_configuration (s : Settings) :
    (copyTo s).flags = s.flags ∧ (copyTo s).providers = s.providers := by
  simp [copyTo]

/-- Document-scoped typeface providers never leak into clones. -/
theorem copy_resets_document_providers (s : Settings) : (copyTo s).documentProviders = none := rfl

theorem copy_idempotent (s : Settings) : copyTo (copyTo s) = copyTo s := by simp [copyTo]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgSettings"
  [
    ⟨``copy_preserves_configuration, .impl, s, "src/Svg.Skia/SKSvgSettings.cs", "L54-L100", [],
      "Clone/CopyTo preserve all configuration."⟩,
    ⟨``copy_resets_document_providers, .impl, s, "src/Svg.Skia/SKSvgSettings.cs", "L61-L76", [],
      "Clones never inherit document-scoped typeface providers."⟩,
    ⟨``copy_idempotent, .impl, s, "src/Svg.Skia/SKSvgDrawEventArgs.cs", "L1-L15", [],
      "Copying settings twice equals copying once."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgSettings
