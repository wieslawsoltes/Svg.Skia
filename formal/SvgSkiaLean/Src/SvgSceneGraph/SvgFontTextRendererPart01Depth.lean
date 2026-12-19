import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs — quantified laws

  SVG-font reference resolution and `@font-face` extraction from CSS, over all inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart01Depth

/-- `string.IsNullOrWhiteSpace` over a character list. -/
def isBlank (s : List Char) : Bool := s.all Char.isWhitespace

/-- The parts of a `Uri` the registry looks at. -/
structure UriModel where
  absolute : Bool
  fragment : List Char
  original : List Char

/-- `CanResolveSvgFontReference`. -/
def canResolveSvgFontReference : Option UriModel → Bool
  | none => false
  | some u => if u.absolute then !isBlank u.fragment else u.original.contains '#'

/-- A reference resolves only when a fragment names the font: an absolute URI needs a fragment
    with a non-blank character, a relative one needs a `#` in its text. -/
theorem can_resolve_requires_fragment (u : Option UriModel) :
    canResolveSvgFontReference u = true ↔
      ∃ v, u = some v ∧
        ((v.absolute = true ∧ ∃ c ∈ v.fragment, c.isWhitespace = false) ∨
         (v.absolute = false ∧ '#' ∈ v.original)) := by
  cases u with
  | none => simp [canResolveSvgFontReference]
  | some v =>
    cases hv : v.absolute <;> simp [canResolveSvgFontReference, hv, isBlank]

/-- The declarations of one `@font-face` block that matter to the registry. -/
structure FaceBlock where
  family : Option (List Char)
  src : Option (List Char)

/-- `ParseCssFontFaces`: one descriptor (family, uri text) per usable block, in order. -/
def parseFaces (urlOf : List Char → Option (List Char)) (trim : List Char → List Char)
    (uriOk : List Char → Bool) : List FaceBlock → List (List Char × List Char)
  | [] => []
  | b :: bs =>
    let rest := parseFaces urlOf trim uriOk bs
    match b.family, b.src with
    | some fam, some src =>
      if isBlank fam then rest else
      match urlOf src with
      | none => rest
      | some url =>
        let f := trim fam
        let u := trim url
        if !uriOk u || isBlank f then rest else (f, u) :: rest
    | _, _ => rest

/-- Every extracted face has a non-blank family and a creatable URI, and no block yields more
    than one face. -/
theorem parse_faces_valid (urlOf : List Char → Option (List Char)) (trim : List Char → List Char)
    (uriOk : List Char → Bool) (blocks : List FaceBlock) :
    (parseFaces urlOf trim uriOk blocks).length ≤ blocks.length ∧
    ∀ p ∈ parseFaces urlOf trim uriOk blocks, isBlank p.1 = false ∧ uriOk p.2 = true := by
  induction blocks with
  | nil => simp [parseFaces]
  | cons b bs ih =>
    obtain ⟨ihl, ihv⟩ := ih
    obtain ⟨fam, src⟩ := b
    cases fam with
    | none => exact ⟨by simp [parseFaces]; omega, by simpa [parseFaces] using ihv⟩
    | some fam =>
      cases src with
      | none => exact ⟨by simp [parseFaces]; omega, by simpa [parseFaces] using ihv⟩
      | some src =>
        simp only [parseFaces]
        split
        · exact ⟨by simp only [List.length_cons]; omega, ihv⟩
        · split
          · exact ⟨by simp only [List.length_cons]; omega, ihv⟩
          · split
            · exact ⟨by simp only [List.length_cons]; omega, ihv⟩
            · rename_i h
              simp only [Bool.or_eq_true, Bool.not_eq_true', not_or, Bool.not_eq_false] at h
              refine ⟨by simp; omega, ?_⟩
              intro p hp
              rcases List.mem_cons.mp hp with rfl | hp
              · exact ⟨by simpa using h.2, h.1⟩
              · exact ihv p hp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer.Part01"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs"
  [ ⟨``can_resolve_requires_fragment, .impl, s, f, "L167-L180", [], "An SVG font reference resolves only when a fragment names the font."⟩,
    ⟨``parse_faces_valid, .impl, s, f, "L201-L239", [], "Extracted @font-face entries have a non-blank family and a valid URI, at most one per block."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart01Depth
