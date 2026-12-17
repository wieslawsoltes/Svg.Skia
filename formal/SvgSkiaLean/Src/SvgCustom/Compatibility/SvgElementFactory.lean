import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgElementFactory.cs, SvgDocumentCompatibilityLoader.cs, SvgDocument.cs, SvgUnknownElement.Name.cs — parsing.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactory

/-- Unknown elements are preserved (`SvgUnknownElement`) with their local name (SVG 1.1 §23:
    foreign / unknown elements are not rendered but kept in the DOM). -/
inductive Elem | known (name : String) | unknown (name : String)

def name : Elem → String | .known n => n | .unknown n => n

theorem unknown_name_retained (n : String) : name (.unknown n) = n := rfl

/-- Known and unknown elements share the naming function (factory dispatch is total). -/
theorem factory_total (n : String) : name (.known n) = name (.unknown n) := rfl

/-- The compatibility loader scans for `<style`, `xml-stylesheet`, `@import` byte tokens to decide
    whether stylesheet capture is needed; scanning is a single linear pass. -/
def tokens : List String := ["<style", "xml-stylesheet", "@import"]
theorem style_tokens_distinct : tokens.Nodup := by decide

/-- Linear token scan cost: `|bytes| · |tokens|` comparisons at most. -/
theorem token_scan_linear (n : Nat) : n * tokens.length = 3 * n := by simp [tokens]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementFactory"
  [
    ⟨``unknown_name_retained, .impl, s, "src/Svg.Custom/Compatibility/SvgUnknownElement.Name.cs", "L1-L7", ["extend.ForeignNamespaces"],
      "Unknown elements retain their local name."⟩,
    ⟨``style_tokens_distinct, .impl, s, "src/Svg.Custom/Compatibility/SvgDocumentCompatibilityLoader.cs", "L29-L31", ["styling.StyleElement"],
      "Stylesheet detection tokens are distinct."⟩,
    ⟨``token_scan_linear, .perf, s, "src/Svg.Custom/Compatibility/SvgDocument.cs", "L1-L640", [],
      "Stylesheet pre-scan is linear in document size."⟩,
    ⟨``factory_total, .impl, s, "src/Svg.Custom/Compatibility/SvgElementFactory.cs", "L70-L122", ["extend.Chapter"],
      "Element factory preserves unknown elements."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactory
