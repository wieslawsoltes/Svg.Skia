import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs — quantified laws

  Referenced `<use>` dimensions, embedded SVG image nodes and implicit document sizes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart04Depth

/-- The element a `<use>` references: a symbol with optional width/height (already resolved to
    device units; `none`/`empty` ↦ `none`), a nested fragment with its size, or anything else. -/
inductive UseRef | symbol (w h : Option Int) | fragment (w h : Int) | other

/-- `TryGetReferencedUseDimension`. -/
def referencedUseDimension (horizontal : Bool) : Option UseRef → Option Int
  | some (.symbol w h) =>
    match (if horizontal then w else h) with
    | none => none
    | some d => if d > 0 then some d else none
  | some (.fragment w h) =>
    if (if horizontal then w else h) > 0 then some (if horizontal then w else h) else none
  | _ => none

/-- A dimension is reported only if positive; it is the symbol's or fragment's width for the
    horizontal axis and height for the vertical one, and other references give nothing. -/
theorem referenced_use_dimension_positive (horizontal : Bool) (r : Option UseRef) :
    (∀ d, referencedUseDimension horizontal r = some d → 0 < d) ∧
    (∀ w h, r = some (.symbol w h) →
      referencedUseDimension horizontal r = ((if horizontal then w else h).filter (0 < ·))) ∧
    ((r = none ∨ r = some .other) → referencedUseDimension horizontal r = none) := by
  refine ⟨?_, ?_, ?_⟩
  · intro d h
    unfold referencedUseDimension at h
    cases horizontal <;> (repeat' split at h) <;> simp_all <;> omega
  · rintro w h rfl
    simp only [referencedUseDimension]
    split <;> rename_i hx <;> rw [hx]
    · rfl
    · rename_i d
      by_cases hd : 0 < d <;> simp [Option.filter, hd]
  · rintro (rfl | rfl) <;> rfl

/-- `CompileEmbeddedSvgDocumentImageSceneNode`: `(geometry bounds, translation)` of the node. -/
def embeddedImageNode (compiled rendered : Bool) (l t r b : Int) :
    Option ((Int × Int × Int × Int) × (Int × Int)) :=
  if !compiled then none
  else if !rendered then none
  else some ((0, 0, r - l, b - t), (l, t))

/-- An embedded image node exists only when the nested document compiled and rendered; its
    viewport is the destination size at the origin, translated back onto the destination clip. -/
theorem embedded_image_node_maps_to_dest (compiled rendered : Bool) (l t r b : Int)
    (n : (Int × Int × Int × Int) × (Int × Int)) (h : embeddedImageNode compiled rendered l t r b = some n) :
    compiled = true ∧ rendered = true ∧ n.1 = (0, 0, r - l, b - t) ∧
    (n.2.1 + n.1.1, n.2.2 + n.1.2.1, n.2.1 + n.1.2.2.1, n.2.2 + n.1.2.2.2) = (l, t, r, b) := by
  unfold embeddedImageNode at h
  cases compiled <;> cases rendered <;> simp at h
  subst h
  simp only [Prod.mk.injEq, true_and]
  omega

inductive UnitType | percentage | user | other
  deriving DecidableEq

/-- `HasImplicitDocumentSize`: `|v − 100| ≤ float.Epsilon` holds for a float only at exactly 100
    (the float spacing at 100 is far above `float.Epsilon`), so the model compares exactly. -/
def hasImplicitDocumentSize (w h : UnitType × Int) : Bool :=
  w.1 == .percentage && h.1 == .percentage && w.2 == 100 && h.2 == 100

theorem has_implicit_document_size_iff (w h : UnitType × Int) :
    hasImplicitDocumentSize w h = true ↔ w = (.percentage, 100) ∧ h = (.percentage, 100) := by
  obtain ⟨wu, wv⟩ := w
  obtain ⟨hu, hv⟩ := h
  cases wu <;> cases hu <;> simp [hasImplicitDocumentSize]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part04"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs"
  [ ⟨``referenced_use_dimension_positive, .impl, s, f, "L86-L116", [], "Referenced use dimensions are positive and come from the symbol or fragment on the requested axis."⟩,
    ⟨``embedded_image_node_maps_to_dest, .impl, s, f, "L532-L578", [], "Embedded SVG image nodes exist only after compile and render and map onto the destination clip."⟩,
    ⟨``has_implicit_document_size_iff, .impl, s, f, "L590-L596", [], "A document has implicit size exactly when width and height are both 100%."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart04Depth
