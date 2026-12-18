import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §17.1.4 Processing of IRI references: appropriate targets

  A reference is valid only if it resolves to an existing node of an appropriate kind for the
  referencing site; references to missing nodes and to inappropriate targets are both invalid.
  The table below is the specification's list of appropriate targets.
-/

namespace SvgSkiaLean.Spec.Linking.ProcessingIRI

inductive Site
  | altGlyph | clipPathProp | colorProfileElem | colorProfileProp | colorProfileSrc
  | cursorElem | cursorProp | feImage | filterElem | filterProp | image | linearGradient
  | markerProps | maskProp | pattern | radialGradient | script | textPath
  deriving DecidableEq, Repr

inductive Target
  | altGlyphDef | glyph | clipPath | iccProfile | colorProfile | cursorImage | rasterOrSvg
  | filter | linearGradient | radialGradient | marker | mask | pattern | path | scriptResource
  | rect
  deriving DecidableEq, Repr

def appropriate : Site → Target → Bool
  | .altGlyph, t => t == .altGlyphDef || t == .glyph
  | .clipPathProp, t => t == .clipPath
  | .colorProfileElem, t => t == .iccProfile
  | .colorProfileProp, t | .colorProfileSrc, t => t == .iccProfile || t == .colorProfile
  | .cursorElem, t | .cursorProp, t => t == .cursorImage || t == .rasterOrSvg
  | .feImage, _ | .image, _ => true
  | .filterElem, t | .filterProp, t => t == .filter
  | .linearGradient, t | .radialGradient, t => t == .linearGradient || t == .radialGradient
  | .markerProps, t => t == .marker
  | .maskProp, t => t == .mask
  | .pattern, t => t == .pattern
  | .script, t => t == .scriptResource
  | .textPath, t => t == .path

/-- A reference is valid iff it resolves (`some`) to an appropriate target. -/
def validReference (site : Site) : Option Target → Bool
  | none => false
  | some t => appropriate site t

theorem missing_reference_invalid (s : Site) : validReference s none = false := rfl

theorem appropriate_target_table :
    validReference .altGlyph (some .glyph) ∧ validReference .altGlyph (some .altGlyphDef) ∧
    !validReference .altGlyph (some .path) ∧
    validReference .clipPathProp (some .clipPath) ∧ !validReference .clipPathProp (some .mask) ∧
    validReference .colorProfileElem (some .iccProfile) ∧
    !validReference .colorProfileElem (some .colorProfile) ∧
    validReference .colorProfileProp (some .colorProfile) ∧
    validReference .colorProfileSrc (some .iccProfile) ∧
    validReference .cursorElem (some .cursorImage) ∧ validReference .cursorProp (some .cursorImage) ∧
    validReference .feImage (some .rect) ∧ validReference .image (some .rasterOrSvg) ∧
    validReference .filterElem (some .filter) ∧ !validReference .filterProp (some .mask) ∧
    validReference .linearGradient (some .radialGradient) ∧
    !validReference .linearGradient (some .pattern) ∧
    validReference .markerProps (some .marker) ∧ !validReference .markerProps (some .path) ∧
    validReference .maskProp (some .mask) ∧ !validReference .maskProp (some .clipPath) ∧
    validReference .pattern (some .pattern) ∧ !validReference .pattern (some .linearGradient) ∧
    validReference .radialGradient (some .linearGradient) ∧
    validReference .script (some .scriptResource) ∧
    validReference .textPath (some .path) ∧ !validReference .textPath (some .rect) := by
  decide

/-- Targets that can provide an image for a cursor graphic. -/
def providesImage (t : Target) : Bool := t == .cursorImage || t == .rasterOrSvg

theorem cursor_and_script_targets (t : Option Target) :
    (validReference .cursorElem t = true ↔ ∃ x, t = some x ∧ providesImage x = true) ∧
    (validReference .cursorProp t = true ↔ ∃ x, t = some x ∧ providesImage x = true) ∧
    (validReference .script t = true ↔ t = some .scriptResource) := by
  cases t with
  | none => simp [validReference]
  | some x => cases x <;> simp [validReference, appropriate, providesImage]

/-! ### The target table, quantified over every possible target -/

/-- An inappropriate target is treated exactly like a missing node: invalid. -/
theorem inappropriate_treated_invalid (site : Site) (t : Target) (h : appropriate site t = false) :
    validReference site (some t) = false ∧ validReference site (some t) = validReference site none := by
  simp [validReference, h]

theorem alt_glyph_targets (t : Option Target) :
    validReference .altGlyph t = true ↔ t = some .altGlyphDef ∨ t = some .glyph := by
  cases t with
  | none => simp [validReference]
  | some x => cases x <;> simp [validReference, appropriate]

theorem clip_path_targets (t : Option Target) :
    validReference .clipPathProp t = true ↔ t = some .clipPath := by
  cases t with
  | none => simp [validReference]
  | some x => cases x <;> simp [validReference, appropriate]

theorem color_profile_targets (t : Option Target) :
    (validReference .colorProfileElem t = true ↔ t = some .iccProfile) ∧
    (validReference .colorProfileProp t = true ↔ t = some .iccProfile ∨ t = some .colorProfile) ∧
    (validReference .colorProfileSrc t = true ↔ t = some .iccProfile ∨ t = some .colorProfile) := by
  cases t with
  | none => simp [validReference]
  | some x => cases x <;> simp [validReference, appropriate]

theorem any_resource_targets (t : Option Target) :
    (validReference .feImage t = true ↔ t.isSome) ∧ (validReference .image t = true ↔ t.isSome) := by
  cases t <;> simp [validReference, appropriate]

theorem filter_targets (t : Option Target) :
    (validReference .filterElem t = true ↔ t = some .filter) ∧
    (validReference .filterProp t = true ↔ t = some .filter) := by
  cases t with
  | none => simp [validReference]
  | some x => cases x <;> simp [validReference, appropriate]

theorem gradient_targets (t : Option Target) :
    (validReference .linearGradient t = true ↔ t = some .linearGradient ∨ t = some .radialGradient) ∧
    (validReference .radialGradient t = true ↔ t = some .linearGradient ∨ t = some .radialGradient) := by
  cases t with
  | none => simp [validReference]
  | some x => cases x <;> simp [validReference, appropriate]

theorem single_kind_targets (t : Option Target) :
    (validReference .markerProps t = true ↔ t = some .marker) ∧
    (validReference .maskProp t = true ↔ t = some .mask) ∧
    (validReference .pattern t = true ↔ t = some .pattern) ∧
    (validReference .textPath t = true ↔ t = some .path) := by
  cases t with
  | none => simp [validReference]
  | some x => cases x <;> simp [validReference, appropriate]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Linking"
  let a := "spec:linking.html#processingIRI"
  [ ⟨``missing_reference_invalid, .spec, s, a, "-", ["masking.Masking#1", "linking.processingIRI#1"],
      "References to nodes that do not exist are invalid."⟩,
    ⟨``appropriate_target_table, .spec, s, a, "-",
      ["masking.Masking#1", "linking.processingIRI#2", "linking.processingIRI#3", "linking.processingIRI#4",
       "linking.processingIRI#5", "linking.processingIRI#6", "linking.processingIRI#7",
       "linking.processingIRI#10",
       "linking.processingIRI#11", "linking.processingIRI#12", "linking.processingIRI#13",
       "linking.processingIRI#14", "linking.processingIRI#15", "linking.processingIRI#16",
       "linking.processingIRI#17", "linking.processingIRI#18", "linking.processingIRI#20"],
      "Each reference site accepts only its appropriate target kinds; others are invalid."⟩,
    ⟨``inappropriate_treated_invalid, .spec, s, a, "-", ["linking.processingIRI#2"],
      "For every site and target: an inappropriate target is invalid, like a missing one."⟩,
    ⟨``alt_glyph_targets, .spec, s, a, "-", ["linking.processingIRI#3"],
      "altGlyph references are valid iff they resolve to altGlyphDef or glyph."⟩,
    ⟨``clip_path_targets, .spec, s, a, "-", ["linking.processingIRI#4"],
      "clip-path references are valid iff they resolve to a clipPath element."⟩,
    ⟨``color_profile_targets, .spec, s, a, "-",
      ["linking.processingIRI#5", "linking.processingIRI#6", "linking.processingIRI#7"],
      "color-profile element/property/src references resolve to ICC profiles (or color-profile)."⟩,
    ⟨``any_resource_targets, .spec, s, a, "-", ["linking.processingIRI#10", "linking.processingIRI#13"],
      "feImage and image references are valid iff they resolve to any resource."⟩,
    ⟨``filter_targets, .spec, s, a, "-", ["linking.processingIRI#11", "linking.processingIRI#12"],
      "filter element/property references are valid iff they resolve to a filter element."⟩,
    ⟨``gradient_targets, .spec, s, a, "-", ["linking.processingIRI#14", "linking.processingIRI#18"],
      "Gradient xlink:href is valid iff it resolves to a linearGradient or radialGradient."⟩,
    ⟨``single_kind_targets, .spec, s, a, "-",
      ["linking.processingIRI#15", "linking.processingIRI#16", "linking.processingIRI#17",
       "linking.processingIRI#20"],
      "marker, mask, pattern and textPath references are valid iff they hit that element kind."⟩,
    ⟨``cursor_and_script_targets, .spec, s, a, "-",
      ["linking.processingIRI#8", "linking.processingIRI#9", "linking.processingIRI#19"],
      "cursor references must resolve to an image provider; script references to script content."⟩ ]

end SvgSkiaLean.Spec.Linking.ProcessingIRI
