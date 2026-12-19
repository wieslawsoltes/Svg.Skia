import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part14.cs — quantified laws

  Multiple position values, per-glyph path transforms and path rotation.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart14Depth

/-- `HasMultipleTextPositionValues`. -/
def hasMultiplePositions (x y dx dy : Nat) : Bool := x > 1 || y > 1 || dx > 1 || dy > 1

theorem has_multiple_positions_iff (x y dx dy : Nat) :
    hasMultiplePositions x y dx dy = false ↔ x ≤ 1 ∧ y ≤ 1 ∧ dx ≤ 1 ∧ dy ≤ 1 := by
  simp [hasMultiplePositions]; omega

inductive Op | scaleX | rotate
  deriving DecidableEq

/-- The per-glyph transform sequence: horizontal scaling (if any) before rotation (if any). -/
def glyphOps (rotation scale1000 : Int) : List Op :=
  (if scale1000 ≠ 1000 then [Op.scaleX] else []) ++ (if rotation ≠ 0 then [Op.rotate] else [])

/-- `AppendPositionedLayoutPath`: `none` appends the glyph path directly, otherwise the glyph is
    built in a scratch path and transformed by the listed operations. -/
def layoutPathOps (rotation scale1000 : Int) : Option (List Op) :=
  if rotation = 0 ∧ scale1000 = 1000 then none else some (glyphOps rotation scale1000)

theorem layout_path_ops_cases (rotation scale : Int) :
    (layoutPathOps rotation scale = none ↔ rotation = 0 ∧ scale = 1000) ∧
    (∀ ops, layoutPathOps rotation scale = some ops → ops ≠ [] ∧ ops.Sublist [Op.scaleX, Op.rotate]) := by
  unfold layoutPathOps glyphOps
  constructor
  · split <;> simp_all
  · intro ops h
    split at h
    · simp at h
    · rename_i hc
      simp only [Option.some.injEq] at h
      subst h
      by_cases hs : scale = 1000 <;> by_cases hr : rotation = 0 <;> simp_all

/-- `AppendPositionedTextPath`: no outline, nothing appended; otherwise the operations. -/
def textPathOps (hasPath : Bool) (rotation scale1000 : Int) : Option (List Op) :=
  if hasPath then some (glyphOps rotation scale1000) else none

theorem text_path_ops_cases (hasPath : Bool) (rotation scale : Int) :
    (textPathOps hasPath rotation scale = none ↔ hasPath = false) ∧
    (textPathOps true rotation scale = some [] ↔ rotation = 0 ∧ scale = 1000) ∧
    (Op.rotate ∈ glyphOps rotation scale ↔ rotation ≠ 0) := by
  refine ⟨by cases hasPath <;> simp [textPathOps], ?_, ?_⟩
  · simp only [textPathOps, ↓reduceIte, Option.some.injEq, glyphOps]
    by_cases hs : scale = 1000 <;> by_cases hr : rotation = 0 <;> simp [hs, hr]
  · unfold glyphOps; by_cases hs : scale = 1000 <;> by_cases hr : rotation = 0 <;> simp [hs, hr]

abbrev P := Int × Int

inductive Cmd
  | moveTo (p : P) | lineTo (p : P) | quadTo (c p : P) | cubicTo (c1 c2 p : P)
  | arcTo (rx ry axis : Int) (large sweep : Bool) (p : P) | poly (pts : List P) (close : Bool)
  | circle (c : P) (r : Int) | close

def Cmd.kind : Cmd → Nat
  | .moveTo .. => 0 | .lineTo .. => 1 | .quadTo .. => 2 | .cubicTo .. => 3
  | .arcTo .. => 4 | .poly .. => 5 | .circle .. => 6 | .close => 7

/-- One command of `RotatePath`: every point rotated, arcs also turn their x-axis rotation. -/
def rotateCmd (rot : P → P) (deg : Int) : Cmd → Cmd
  | .moveTo p => .moveTo (rot p)
  | .lineTo p => .lineTo (rot p)
  | .quadTo c p => .quadTo (rot c) (rot p)
  | .cubicTo a b p => .cubicTo (rot a) (rot b) (rot p)
  | .arcTo rx ry ax l s p => .arcTo rx ry (ax + deg) l s (rot p)
  | .poly pts c => .poly (pts.map rot) c
  | .circle c r => .circle (rot c) r
  | .close => .close

/-- `RotatePath` after axis-aligned shapes were expanded into lines and arcs. -/
def rotatePath (rot : P → P) (deg : Int) (cmds : List Cmd) : List Cmd :=
  if deg = 0 ∨ cmds = [] then cmds else cmds.map (rotateCmd rot deg)

/-- A zero rotation changes nothing; otherwise every command keeps its kind and position in the
    path, radii are preserved and each arc's x-axis rotation grows by the angle. -/
theorem rotate_path_laws (rot : P → P) (deg : Int) (cmds : List Cmd) :
    (deg = 0 → rotatePath rot deg cmds = cmds) ∧
    (rotatePath rot deg cmds).map Cmd.kind = cmds.map Cmd.kind ∧
    (∀ rx ry ax l s p, deg ≠ 0 → rotateCmd rot deg (.arcTo rx ry ax l s p) = .arcTo rx ry (ax + deg) l s (rot p)) ∧
    (∀ c r, rotateCmd rot deg (.circle c r) = .circle (rot c) r) := by
  refine ⟨fun h => by simp [rotatePath, h], ?_, fun _ _ _ _ _ _ _ => rfl, fun _ _ => rfl⟩
  unfold rotatePath
  split
  · rfl
  · simp only [List.map_map]
    congr 1
    funext c
    cases c <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part14"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part14.cs"
  [ ⟨``has_multiple_positions_iff, .impl, s, f, "L54-L60", [], "Text has multiple position values when any of x, y, dx, dy lists more than one."⟩,
    ⟨``layout_path_ops_cases, .impl, s, f, "L293-L317", [], "SVG-font glyph paths are appended directly unless scaled or rotated, scaling first."⟩,
    ⟨``text_path_ops_cases, .impl, s, f, "L330-L354", [], "Fallback glyph outlines are appended only when present, scaled then rotated as needed."⟩,
    ⟨``rotate_path_laws, .impl, s, f, "L404-L457", [], "Path rotation keeps command kinds and radii and turns arc axes by the angle; zero is a no-op."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart14Depth
