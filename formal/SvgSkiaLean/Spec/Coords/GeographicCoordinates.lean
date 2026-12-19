import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §7.13 Geographic coordinate systems

  A map document describes its Coordinate Reference System with an RDF description placed in
  the `metadata` element of the topmost `svg` element; the CRS definition must follow the GML
  3.2.1 grammar and be a `ProjectedCRS` or `Geographic2dCRS`. The metadata never affects
  rendering, and ordinary user agents need not recognise it or reproject.
-/

namespace SvgSkiaLean.Spec.Coords.GeographicCoordinates

inductive CrsKind | projected | geographic2d | geographic3d | vertical | compound
  deriving DecidableEq, Repr

structure CrsDef where
  rdf : Bool
  gmlValid : Bool
  kind : CrsKind
  deriving DecidableEq, Repr

/-- Where a CRS description was found: in the topmost svg's metadata, or elsewhere. -/
inductive Placement | topmostMetadata | nestedMetadata | outsideMetadata
  deriving DecidableEq, Repr

structure MapDoc where
  crs : Option (Placement × CrsDef)
  shapes : List Nat
  deriving DecidableEq, Repr

def mapsTo2d : CrsKind → Bool | .projected | .geographic2d => true | _ => false

def geoValid (d : MapDoc) : Bool :=
  match d.crs with
  | some (p, c) => p == .topmostMetadata && c.rdf && c.gmlValid && mapsTo2d c.kind
  | none => false

/-- Rendering of a typical user agent: the CRS metadata is not consulted. -/
def render (d : MapDoc) : List Nat := d.shapes

theorem geo_metadata_requirements (d : MapDoc) (h : geoValid d = true) :
    ∃ c, d.crs = some (.topmostMetadata, c) ∧ c.rdf = true ∧ c.gmlValid = true ∧
      (c.kind = .projected ∨ c.kind = .geographic2d) := by
  unfold geoValid at h
  match hc : d.crs with
  | none => simp [hc] at h
  | some (p, c) =>
    rw [hc] at h
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨⟨⟨hp, hr⟩, hg⟩, hk⟩ := h
    subst hp
    refine ⟨c, rfl, hr, hg, ?_⟩
    cases hck : c.kind <;> simp_all [mapsTo2d]

theorem three_d_crs_rejected (c : CrsDef) (shapes : List Nat) (h : c.kind = .geographic3d) :
    geoValid ⟨some (.topmostMetadata, c), shapes⟩ = false := by
  simp [geoValid, mapsTo2d, h]

theorem metadata_not_required_for_rendering (d : MapDoc) (m : Option (Placement × CrsDef)) :
    render { d with crs := m } = render d := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Coords"
  let a := "spec:coords.html#GeographicCoordinates"
  [ ⟨``geo_metadata_requirements, .spec, s, a, "-",
      ["coords.GeographicCoordinates#1", "coords.GeographicCoordinates#2",
       "coords.GeographicCoordinates#3"],
      "Valid map metadata is RDF in the topmost svg's metadata, GML-valid, Projected/Geographic2d."⟩,
    ⟨``three_d_crs_rejected, .spec, s, a, "-", ["coords.GeographicCoordinates#3"],
      "A CRS that is not 2-dimensional cannot describe an SVG map."⟩,
    ⟨``metadata_not_required_for_rendering, .spec, s, a, "-", ["coords.GeographicCoordinates#4"],
      "Typical user agents need not recognise the metadata: rendering ignores it."⟩ ]

end SvgSkiaLean.Spec.Coords.GeographicCoordinates
