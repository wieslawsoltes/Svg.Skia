import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Part04.cs / Part05.cs — picture reuse, positioned text, primitive fast path

  * A picture converted again within the last two conversions enables caching of shaped text
    blobs and complex paints.
  * Positioned text runs (SVG 1.1 §10.4 `x`/`y`/`rotate` per glyph): unrotated, unscaled fragments
    are drawn directly; rotated ASCII single-character runs with left alignment use one RSXform blob;
    other fragments are drawn under a per-fragment rotation (about the glyph origin) and horizontal
    scale, always starting from the run's entry matrix, which is restored afterwards.
  * Single-primitive filled paths outside layers draw as rect/round-rect/oval/circle directly.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelPositionedText

/-- `ShouldCacheRepeatedPictureObjects`: (cache?, new last, new previous). -/
def repeated (last prev : Option Nat) (pic : Nat) : Bool × Option Nat × Option Nat :=
  if last = some pic ∨ prev = some pic then (true, last, prev) else (false, some pic, last)

theorem first_conversion_not_cached (l q : Option Nat) (n : Nat) (hl : l ≠ some n) (hq : q ≠ some n) :
    (repeated l q n).1 = false := by simp [repeated, hl, hq]
theorem second_conversion_cached (n : Nat) (q : Option Nat) : (repeated (some n) q n).1 = true := by
  simp [repeated]
theorem alternating_pictures_cached : (repeated (some 2) (some 1) 1).1 = true := by decide

/-- `ToWireframePicture`: empty pictures only preserve their cull rectangle. -/
def wireframe (picture : Option Nat) : Option Bool := picture.map (· > 0)

theorem null_wireframe (p : Option Nat) (h : p = none) : wireframe p = none := by simp [wireframe, h]
theorem empty_wireframe_cull_only : wireframe (some 0) = some false := rfl

structure Frag where
  rotation : Int
  scaleX : Int
  ascii1 : Bool
  deriving DecidableEq

/-- `DrawPositionedTextRun`: nothing without fragments, paint or font. -/
def drawsRun (fragments : Nat) (hasPaint hasFont : Bool) : Bool := fragments > 0 && hasPaint && hasFont

theorem empty_run_skipped (p f : Bool) : drawsRun 0 p f = false := rfl
theorem fontless_run_skipped (n : Nat) (p : Bool) : drawsRun n p false = false := by simp [drawsRun]

/-- `TryDrawRotationScalePositionedTextRunBlob` applicability (scale 1 = 100). -/
def rsxformBlob (leftAligned : Bool) (fs : List Frag) : Bool :=
  leftAligned && fs.all fun f => f.ascii1 && f.scaleX = 100

theorem centred_run_not_blob (fs : List Frag) : rsxformBlob false fs = false := rfl
theorem scaled_fragment_not_blob (r : Int) : rsxformBlob true [⟨r, 150, true⟩] = false := by simp [rsxformBlob]

inductive Mode | blob | direct | perFragment
  deriving DecidableEq

/-- `DrawPositionedTextRunFragments` strategy. -/
def strategy (leftAligned : Bool) (fs : List Frag) : Mode :=
  if rsxformBlob leftAligned fs then .blob
  else if fs.all fun f => f.rotation = 0 ∧ f.scaleX = 100 then .direct
  else .perFragment

theorem plain_run_direct : strategy false [⟨0, 100, false⟩, ⟨0, 100, false⟩] = .direct := by decide
theorem rotated_ascii_blob : strategy true [⟨30, 100, true⟩] = .blob := by decide
theorem rotated_unicode_per_fragment : strategy true [⟨30, 100, false⟩] = .perFragment := by decide

/-- `DrawPositionedTextRunFragment`: transforms applied after resetting to the entry matrix. -/
inductive Op | reset | rotate | scale | draw
  deriving DecidableEq

def fragmentOps (f : Frag) : List Op :=
  [.reset] ++ (if f.rotation ≠ 0 then [.rotate] else []) ++ (if f.scaleX ≠ 100 then [.scale] else []) ++ [.draw]

theorem fragment_starts_from_entry (f : Frag) : (fragmentOps f).head? = some .reset := by simp [fragmentOps]
theorem rotation_before_scale : fragmentOps ⟨10, 50, false⟩ = [.reset, .rotate, .scale, .draw] := by decide
theorem plain_fragment_draws_only : fragmentOps ⟨0, 100, true⟩ = [.reset, .draw] := by decide

/-! ## Primitive fast path (Part05) -/

inductive Prim | rect | rrect | oval | circle | other
  deriving DecidableEq

/-- `TryDrawDirectFilledPrimitivePath`. -/
def directPrimitive (commands : List Prim) (fill : Bool) (layerDepth : Option Nat) : Bool :=
  match commands, layerDepth with
  | [p], some 0 => fill && p ≠ .other
  | _, _ => false

theorem stroked_not_direct (p : Prim) : directPrimitive [p] false (some 0) = false := by simp [directPrimitive]
theorem inside_layer_not_direct (p : Prim) (d : Nat) : directPrimitive [p] true (some (d + 1)) = false := rfl
theorem filled_rect_direct : directPrimitive [.rect] true (some 0) = true := by decide
theorem multi_command_not_direct (a b : Prim) (d : Option Nat) : directPrimitive [a, b] true d = false := by
  cases d <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.Part04.cs"
  let g := "src/Svg.Skia/SkiaModel.Part05.cs"
  [ ⟨``first_conversion_not_cached, .perf, s, f, "L12-L26", [], "First conversions do not cache objects."⟩,
    ⟨``second_conversion_cached, .perf, s, f, "L12-L26", [], "Repeated conversions cache objects."⟩,
    ⟨``alternating_pictures_cached, .perf, s, f, "L12-L26", [], "Two alternating pictures both cache."⟩,
    ⟨``null_wireframe, .impl, s, f, "L28-L50", [], "No picture, no wireframe."⟩,
    ⟨``empty_wireframe_cull_only, .impl, s, f, "L28-L50", [], "Empty pictures keep only their bounds."⟩,
    ⟨``empty_run_skipped, .impl, s, f, "L64-L92", ["text.InterfaceSVGTextPositioningElement"], "Empty runs draw nothing."⟩,
    ⟨``fontless_run_skipped, .impl, s, f, "L64-L92", [], "Runs without a font draw nothing."⟩,
    ⟨``plain_run_direct, .perf, s, f, "L94-L140", [], "Plain runs draw directly."⟩,
    ⟨``rotated_ascii_blob, .perf, s, f, "L94-L140", ["attribute.rotate"], "Rotated ASCII runs use one RSXform blob."⟩,
    ⟨``rotated_unicode_per_fragment, .impl, s, f, "L94-L140", [], "Other rotated runs draw per fragment."⟩,
    ⟨``fragment_starts_from_entry, .impl, s, f, "L142-L178", [], "Fragments start from the entry matrix."⟩,
    ⟨``rotation_before_scale, .impl, s, f, "L142-L178", [], "Rotation is applied before horizontal scale."⟩,
    ⟨``plain_fragment_draws_only, .impl, s, f, "L142-L178", [], "Plain fragments only draw."⟩,
    ⟨``centred_run_not_blob, .impl, s, f, "L180-L227", [], "Only left-aligned runs use RSXform blobs."⟩,
    ⟨``scaled_fragment_not_blob, .impl, s, f, "L180-L227", [], "Scaled fragments do not use RSXform blobs."⟩,
    ⟨``stroked_not_direct, .impl, s, g, "L12-L51", [], "Stroked primitives take the path route."⟩,
    ⟨``inside_layer_not_direct, .impl, s, g, "L12-L51", [], "Primitives inside layers take the path route."⟩,
    ⟨``filled_rect_direct, .perf, s, g, "L12-L51", [], "Filled rectangles draw directly."⟩,
    ⟨``multi_command_not_direct, .impl, s, g, "L12-L51", [], "Multi-command paths take the path route."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelPositionedText
