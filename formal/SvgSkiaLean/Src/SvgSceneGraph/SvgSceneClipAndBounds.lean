import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.cs — clip resources, fragment viewport clip, geometry bounds

  SVG 1.1 §14.3:
  * an invalid `clip-path` reference is treated as if the property were not specified:
    `TryGetClipResourceKey` returns `null` when `GetReference<SvgClipPath>` fails, so
    `SvgSceneDocument.ResolveClipPath` yields no clip;
  * the outermost `svg` establishes an initial clipping path: the `SvgDocument` node gets
    `node.Overflow = SKRect.Create(x, y, size.Width, size.Height)` (its viewport) unless overflow is
    `visible`/`auto`;
  * the bounding box of a clipped element is that of the unclipped element:
    `node.GeometryBounds = path?.Bounds` is computed from the geometry alone; the clip is kept
    separately in `node.ClipPath`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipAndBounds

/-- `TryGetClipResourceKey`: a key only for a resolved `clipPath` that passes conditional
    processing. -/
def clipKey (uri : Option String) (lookup : String → Option Bool) : Option String :=
  match uri with
  | none => none
  | some u =>
    match lookup u with
    | some true => some u
    | _ => none

/-- `ResolveClipPath`: the clip of the node (resources are looked up by key). -/
def resolveClip {C : Type} (key : Option String) (resource : String → Option C) : Option C :=
  key.bind resource

/-- An invalid `clip-path` reference behaves as if no `clip-path` were specified. -/
theorem invalid_clip_reference_ignored {C : Type} (u : String) (lookup : String → Option Bool)
    (resource : String → Option C) (h : lookup u = none ∨ lookup u = some false) :
    resolveClip (clipKey (some u) lookup) resource = resolveClip (clipKey none lookup) resource := by
  rcases h with h | h <;> simp [clipKey, resolveClip, h]

inductive Overflow | visible | auto | inherit | hidden | scroll
  deriving DecidableEq, Repr

/-- The `SvgDocument` branch: the viewport clip unless overflow is visible/auto/inherit. -/
def rootClip (o : Overflow) (viewport : Rat × Rat × Rat × Rat) : Option (Rat × Rat × Rat × Rat) :=
  match o with
  | .visible | .auto | .inherit => none
  | _ => some viewport

/-- The outermost `svg` clips its content to its viewport (initial clipping path). -/
theorem root_clips_to_viewport (v : Rat × Rat × Rat × Rat) :
    rootClip .hidden v = some v ∧ rootClip .scroll v = some v := ⟨rfl, rfl⟩

structure Node (C : Type) where
  pathBounds : Rat × Rat × Rat × Rat
  clipPath : Option C

/-- `node.GeometryBounds = path?.Bounds`. -/
def geometryBounds {C : Type} (n : Node C) : Rat × Rat × Rat × Rat := n.pathBounds

/-- Clipping never changes an element's bounding box. -/
theorem clip_keeps_bounding_box {C : Type} (n : Node C) (c : Option C) :
    geometryBounds { n with clipPath := c } = geometryBounds n := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  [ ⟨``invalid_clip_reference_ignored, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs", "L104-L123",
      ["masking.EstablishingANewClippingPath#2", "property.clip-path"],
      "An invalid clip-path reference is treated as if clip-path were not specified."⟩,
    ⟨``root_clips_to_viewport, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part02.cs", "L299-L315", ["masking.InitialClippingPath#1"],
      "The outermost svg clips its content to its viewport."⟩,
    ⟨``clip_keeps_bounding_box, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs", "L308-L308", ["masking.clipPath-geometry#1"],
      "Clipping does not change the element's geometry bounding box."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipAndBounds
