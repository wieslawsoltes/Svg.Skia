import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneResource.cs — shared filter payload keys.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneResource

/-- Recogniser for a single `url(...)` filter declaration (whitespace, quotes handled). Modelled on
    the token level: only `[url(X)]` with non-empty `X` is a shareable single-url declaration. -/
inductive Tok | url (inner : String) | other (s : String)

def isSingleUrl : List Tok → Bool
  | [.url inner] => !inner.isEmpty
  | _ => false

theorem single_url_accepted : isSingleUrl [.url "#f"] = true := by decide
theorem filter_list_rejected : isSingleUrl [.url "#a", .url "#b"] = false := rfl
theorem empty_url_rejected : isSingleUrl [.url ""] = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneResource"
  [
    ⟨``single_url_accepted, .impl, s, "src/Svg.SceneGraph/SvgSceneResource.cs", "L260-L318", ["filters.FilterProperty", "property.filter"],
      "A single url(#id) filter declaration is shareable."⟩,
    ⟨``filter_list_rejected, .impl, s, "src/Svg.SceneGraph/SvgSceneResource.cs", "L260-L318", ["filters.FilterProperty"],
      "Filter lists are not treated as a single shared filter."⟩,
    ⟨``empty_url_rejected, .impl, s, "src/Svg.SceneGraph/SvgSceneResource.cs", "L260-L318", [],
      "Empty url() is rejected."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneResource
