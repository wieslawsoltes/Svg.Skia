import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §20.8.4 The `font-face-uri` element: references to SVG fonts

  A `font-face-uri` that references an SVG font must point at an SVG `font` element, which
  requires a fragment identifier: a reference without a fragment designates a whole document,
  not an element, and is rejected.
-/

namespace SvgSkiaLean.Spec.Fonts.FontFaceURIElement

structure Iri where
  doc : String
  fragment : Option String
  deriving DecidableEq, Repr

/-- Element names by id in each document. -/
abbrev Docs := String → String → Option String

def resolveSvgFont (docs : Docs) (r : Iri) : Option String :=
  match r.fragment with
  | none => none
  | some id => match docs r.doc id with
    | some "font" => some id
    | _ => none

theorem svg_font_reference (docs : Docs) (r : Iri) (id : String)
    (h : resolveSvgFont docs r = some id) :
    r.fragment = some id ∧ docs r.doc id = some "font" := by
  unfold resolveSvgFont at h
  split at h
  · cases h
  · rename_i fid hf
    split at h
    · rename_i hd; cases h; exact ⟨hf, hd⟩
    · cases h

theorem fragment_required (docs : Docs) (d : String) : resolveSvgFont docs ⟨d, none⟩ = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:fonts.html#FontFaceURIElement"
  [ ⟨``svg_font_reference, .spec, "Spec/Fonts", a, "-", ["fonts.FontFaceURIElement#1", "element.font-face-uri"],
      "A resolved SVG-font reference names, by fragment, a font element."⟩,
    ⟨``fragment_required, .spec, "Spec/Fonts", a, "-", ["fonts.FontFaceURIElement#1"],
      "A reference without a fragment identifier cannot designate an SVG font."⟩ ]

end SvgSkiaLean.Spec.Fonts.FontFaceURIElement
