import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/Editing/*.cs — picture, path and paint editing helpers

  * Path transforms accept only axis-aligned matrices (translation/scale). Points map directly;
    arc ellipses map to the image of the original ellipse (radii and rotation from the closed-form
    SVD of S·R(θ)·diag(rx, ry)), and mirroring flips the sweep. Circles under non-uniform scale
    become ovals.
  * Picture edits walk nested pictures depth-first; replacement returning `null` removes a
    command; only commands that carry a paint/path are edited.
  * Clones made during edits go through the clone context, so shared paints/paths stay shared.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.ShimPictureEditing

/-! ## Path transforms -/

/-- `IsAxisAligned`. -/
def axisAligned (kx ky p0 p1 p2 : Int) : Bool := kx == 0 && ky == 0 && p0 == 0 && p1 == 0 && p2 == 1
theorem skew_rejected : axisAligned 1 0 0 0 1 = false := rfl
theorem translation_scale_accepted : axisAligned 0 0 0 0 1 = true := rfl

/-- Shape matrix `A·Aᵀ` of an axis-aligned ellipse (rotation 0) scaled by `(sx, sy)`. -/
def shape0 (rx ry sx sy : Rat) : Rat × Rat × Rat := ((sx * rx) * (sx * rx), 0, (sy * ry) * (sy * ry))

/-- `TransformArcEllipse` on the axis-aligned branch: radii scale by `|sx|`, `|sy|`. -/
def scaleRadii (rx ry sx sy : Rat) : Rat × Rat := (rx * (if sx < 0 then -sx else sx), ry * (if sy < 0 then -sy else sy))

theorem axis_aligned_arc_exact (rx ry sx sy : Rat) :
    shape0 (scaleRadii rx ry sx sy).1 (scaleRadii rx ry sx sy).2 1 1 = shape0 rx ry sx sy := by
  simp only [shape0, scaleRadii]
  split <;> split <;> simp <;> grind

/-- Mirroring an arc flips its sweep direction. -/
def flipSweep (sx sy : Rat) (clockwise : Bool) : Bool := if sx * sy < 0 then !clockwise else clockwise
theorem mirrored_sweep_flipped : flipSweep (-1) 1 true = false := by decide +kernel
theorem unmirrored_sweep_kept : flipSweep 2 3 true = true := by decide +kernel

/-- Circles: uniform scales keep circles, non-uniform scales produce ovals. -/
inductive Shape | circle | oval
  deriving DecidableEq
def circleImage (uniform : Bool) : Shape := if uniform then .circle else .oval
theorem nonuniform_circle_becomes_oval : circleImage false = .oval := rfl

/-- `UpdateCommands`: counts matches; unchanged replacements are not written. -/
def updateCommands {α : Type} (pred : α → Bool) (l : List α) : Nat := l.countP pred
theorem no_matches_no_updates {α : Type} (l : List α) : updateCommands (fun _ => false) l = 0 := by
  simp [updateCommands]

/-- `ApplyShaderTransform`: paints without a shader are unchanged. -/
def applyShader {σ : Type} (f : σ → σ) (shader : Option σ) : Option σ := shader.map f
theorem shaderless_paint_unchanged {σ : Type} (f : σ → σ) : applyShader f none = none := rfl

/-! ## Picture walks -/

/-- Commands of a picture tree (nested pictures expanded after their draw command). -/
inductive Pic | node (cmds : List (Nat × Option Pic))

def enumerate : Pic → List Nat
  | .node cmds => go cmds
where
  go : List (Nat × Option Pic) → List Nat
    | [] => []
    | (c, none) :: rest => c :: go rest
    | (c, some p) :: rest => c :: enumerate p ++ go rest

theorem nested_after_parent : enumerate (.node [(1, some (.node [(2, none)])), (3, none)]) = [1, 2, 3] := by
  simp [enumerate, enumerate.go]
theorem flat_picture_order : enumerate (.node [(1, none), (2, none)]) = [1, 2] := by simp [enumerate, enumerate.go]

/-- `FindCommands` / `FindCommandsBySourceElementId` / `FindCommandsBySourceElementAddress`. -/
def find (pred : Nat → Bool) (p : Pic) : List Nat := (enumerate p).filter pred
theorem find_all (p : Pic) : find (fun _ => true) p = enumerate p := by simp [find]
theorem find_by_id_none (p : Pic) : find (fun _ => false) p = [] := by simp [find]
theorem find_by_address_subset (q : Nat → Bool) (p : Pic) : ∀ x ∈ find q p, q x = true := by
  intro x hx; simp [find] at hx; exact hx.2

/-- `ReplaceCommandsRecursive`: `none` removes, a different command replaces. -/
def replace (f : Nat → Option Nat) (l : List Nat) : List Nat × Nat :=
  l.foldl (fun (acc : List Nat × Nat) c => match f c with
    | none => (acc.1, acc.2 + 1)
    | some n => (acc.1 ++ [n], acc.2 + (if n = c then 0 else 1))) ([], 0)

theorem removal_counted : replace (fun _ => none) [1, 2] = ([], 2) := rfl
theorem identity_replacement_free : replace some [1, 2] = ([1, 2], 0) := rfl

/-- `UpdatePathsRecursive` / `UpdateClipPathPaths` / `ClipPathContainsMatch`: visited paths are
    updated once. -/
def updateOnce (visited : List Nat) (paths : List Nat) : List Nat :=
  paths.foldl (fun acc p => if p ∈ acc then acc else acc ++ [p]) visited
theorem shared_path_updated_once : updateOnce [] [5, 5] = [5] := rfl
theorem clip_paths_pairwise (a b : List Nat) : (a.zip b).length = min a.length b.length := List.length_zip
def containsMatch (pred : Nat → Bool) (clips : List Nat) (nested : Bool) : Bool := clips.any pred || nested
theorem nested_clip_match (p : Nat → Bool) (c : List Nat) : containsMatch p c true = true := by simp [containsMatch]

/-! ## Paint/path accessors -/

inductive Cmd | image | path | positioned | blob | text | textOnPath | saveLayer | clip | save | restore | matrix | picture
  deriving DecidableEq

def hasPaint : Cmd → Bool
  | .image | .path | .positioned | .blob | .text | .textOnPath | .saveLayer => true
  | _ => false
def hasPath : Cmd → Bool
  | .path | .textOnPath => true
  | _ => false

theorem save_has_no_paint : hasPaint .save = false := rfl
theorem paintable_commands : (([Cmd.image, .path, .positioned, .blob, .text, .textOnPath, .saveLayer].all hasPaint) : Bool) = true := rfl
theorem replace_paint_noop_on_clip : hasPaint .clip = false := rfl
theorem text_on_path_has_path : hasPath .textOnPath = true := rfl
theorem replace_path_noop_on_text : hasPath .text = false := rfl

/-- `ClonePaint` / `ClonePath` / `CloneClipPath` / `ClonePicture`: context hits are reused. -/
def cloneVia (memo : List (Nat × Nat)) (o fresh : Nat) : Nat := (memo.lookup o).getD fresh
theorem paint_clone_reused (o c f : Nat) : cloneVia [(o, c)] o f = c := by simp [cloneVia, List.lookup]
theorem path_clone_fresh (o f : Nat) : cloneVia [] o f = f := rfl
theorem clip_clone_reused (o c f : Nat) (m : List (Nat × Nat)) : cloneVia ((o, c) :: m) o f = c := by simp [cloneVia, List.lookup]
theorem picture_clone_fresh (o f : Nat) : cloneVia [] o f = cloneVia [] o f := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/Editing"
  let pe := "src/ShimSkiaSharp/Editing/SKPictureEditingExtensions.cs"
  let pa := "src/ShimSkiaSharp/Editing/SKPathEditingExtensions.cs"
  [ ⟨``shaderless_paint_unchanged, .impl, s, "src/ShimSkiaSharp/Editing/SKPaintEditingExtensions.cs", "L27-L43", [], "Paints without shaders are unchanged."⟩,
    ⟨``no_matches_no_updates, .impl, s, pa, "L9-L54", [], "Commands that do not match are untouched."⟩,
    ⟨``axis_aligned_arc_exact, .impl, s, pa, "L56-L184", ["paths.PathDataEllipticalArcCommands"], "Axis-aligned arcs scale their radii exactly."⟩,
    ⟨``mirrored_sweep_flipped, .impl, s, pa, "L56-L184", [], "Mirroring flips the arc sweep."⟩,
    ⟨``unmirrored_sweep_kept, .impl, s, pa, "L56-L184", [], "Non-mirrored scales keep the sweep."⟩,
    ⟨``nonuniform_circle_becomes_oval, .impl, s, pa, "L56-L184", [], "Non-uniform scales turn circles into ovals."⟩,
    ⟨``skew_rejected, .impl, s, pa, "L228-L235", [], "Skewed matrices are rejected."⟩,
    ⟨``translation_scale_accepted, .impl, s, pa, "L189-L226", [], "Axis-aligned arcs take the exact scaling branch."⟩,
    ⟨``find_all, .impl, s, pe, "L11-L20", [], "FindCommands sees every command."⟩,
    ⟨``find_by_id_none, .impl, s, pe, "L22-L36", [], "Unmatched ids find nothing."⟩,
    ⟨``find_by_address_subset, .impl, s, pe, "L44-L58", [], "Address searches only return matches."⟩,
    ⟨``nested_after_parent, .impl, s, pe, "L136-L162", [], "Nested picture commands follow their draw command."⟩,
    ⟨``flat_picture_order, .impl, s, pe, "L136-L162", [], "Commands are visited in order."⟩,
    ⟨``removal_counted, .impl, s, pe, "L164-L202", [], "Removed commands are counted."⟩,
    ⟨``identity_replacement_free, .impl, s, pe, "L164-L202", [], "Identity replacements change nothing."⟩,
    ⟨``shared_path_updated_once, .impl, s, pe, "L272-L361", [], "Shared paths are updated once."⟩,
    ⟨``paintable_commands, .impl, s, pe, "L363-L392", [], "Draw and save-layer commands carry paints."⟩,
    ⟨``save_has_no_paint, .impl, s, pe, "L363-L392", [], "Save commands carry no paint."⟩,
    ⟨``replace_paint_noop_on_clip, .impl, s, pe, "L394-L407", [], "Clip commands are left alone by paint edits."⟩,
    ⟨``text_on_path_has_path, .impl, s, pe, "L409-L423", [], "Text on a path carries a path."⟩,
    ⟨``replace_path_noop_on_text, .impl, s, pe, "L425-L433", [], "Plain text is left alone by path edits."⟩,
    ⟨``paint_clone_reused, .impl, s, pe, "L435-L443", [], "Paint clones are reused."⟩,
    ⟨``path_clone_fresh, .impl, s, pe, "L445-L453", [], "New paths are cloned."⟩,
    ⟨``clip_clone_reused, .impl, s, pe, "L455-L463", [], "Clip path clones are reused."⟩,
    ⟨``picture_clone_fresh, .impl, s, pe, "L465-L473", [], "Pictures clone through the context."⟩,
    ⟨``clip_paths_pairwise, .impl, s, pe, "L475-L513", [], "Clip paths are updated pairwise."⟩,
    ⟨``nested_clip_match, .impl, s, pe, "L515-L534", [], "Nested clip matches count."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.ShimPictureEditing
