import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — `HasRequiredExtensions`

  SVG 1.1 §5.8.4: `requiredExtensions` is a list of extension IRIs separated by white space; the
  test is true only if every listed extension is supported; an empty value is false.

  `HasRequiredExtensions`: absent → true; empty → false; otherwise `Trim().Split(' ', '\t')`
  (empty entries removed) and every token must be in `s_supportedExtensions` (which Svg.Skia
  leaves empty, so any listed extension makes the test fail).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceRequiredExtensions

/-- `HasRequiredExtensions` over the already split tokens (`none` = attribute absent). -/
def hasRequiredExtensions (supported : String → Bool) : Option (List String) → Bool
  | none => true
  | some [] => false
  | some toks => toks.all supported

/-- Every listed extension is required: one unsupported IRI makes the test false. -/
theorem all_extensions_required (supported : String → Bool) (toks : List String) (t : String)
    (ht : t ∈ toks) (hu : supported t = false) : hasRequiredExtensions supported (some toks) = false := by
  cases toks with
  | nil => simp at ht
  | cons x xs =>
    simp only [hasRequiredExtensions, List.all_eq_false]
    exact ⟨t, ht, by simp [hu]⟩

/-- With Svg.Skia's empty extension registry every non-empty list fails, and absence passes. -/
theorem no_registered_extensions (toks : List String) :
    hasRequiredExtensions (fun _ => false) (some toks) = false ∧
    hasRequiredExtensions (fun _ => false) none = true := by
  cases toks <;> simp [hasRequiredExtensions]

/-- The tokens are tested individually: the list order does not matter. -/
theorem order_irrelevant (supported : String → Bool) (a b : String) :
    hasRequiredExtensions supported (some [a, b]) = hasRequiredExtensions supported (some [b, a]) := by
  simp [hasRequiredExtensions, Bool.and_comm]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  [ ⟨``all_extensions_required, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L48-L77",
      ["struct.ConditionalProcessingRequiredExtensionsAttribute#1", "attribute.requiredExtensions"],
      "requiredExtensions lists required extensions: each must be supported."⟩,
    ⟨``no_registered_extensions, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L48-L77",
      ["struct.ConditionalProcessingRequiredExtensionsAttribute#1",
       "struct.ConditionalProcessingRequiredExtensionsAttribute"],
      "Without supported extensions every listed extension fails; absence passes."⟩,
    ⟨``order_irrelevant, .impl, s, "src/Svg.Model/Services/SvgService.Part01.cs", "L60-L75",
      ["struct.ConditionalProcessingRequiredExtensionsAttribute#2"],
      "The whitespace-separated IRIs are tested individually."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceRequiredExtensions
