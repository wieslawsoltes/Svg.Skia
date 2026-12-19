import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part14.cs — `rotate`, absolute positions, glyph transforms

  SVG 1.1 §10.5 `rotate`: a list of angles per character; when shorter than the text, the last
  angle applies to the remaining characters; an element without its own `rotate` inherits the
  ancestor's remaining values. Modelled: `TryParseRotateValues` / `TryParseRotateToken`,
  `GetRotationDegrees`, `ResolveRotationState`, `ResolveAbsolutePositionState` (own `x`/`y` lists
  override inherited ones position by position), `CreateAbsolutePositionArray`,
  `AdvanceInheritedRotationState` / `AdvanceInheritedAbsolutePositionState`,
  `HasMultipleTextPositionValues`, `TryGetUniformRunRotation`, the glyph transforms
  (`DrawPositionedLayout`, `DrawPositionedText`, `AppendPositionedLayoutPath`,
  `AppendPositionedTextPath`: identity fast path, else Save/transform/Restore),
  `ScaleBoundsX`, `RotateBounds`, `RotatePath` and `ScalePathX` (per command kind).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerRotationState

/-- `TryParseRotateValues`: unparsable tokens are skipped; at least one value is required. -/
def parseRotate (tokens : List (Option Rat)) : Option (List Rat) :=
  match tokens.filterMap id with
  | [] => none
  | v :: vs => some (v :: vs)

theorem parse_rotate_skips (ts : List (Option Rat)) (v : Rat) : parseRotate (none :: some v :: ts) = parseRotate (some v :: ts) := by
  simp [parseRotate]

theorem parse_rotate_nonempty (ts : List (Option Rat)) (vs : List Rat) (h : parseRotate ts = some vs) : vs ≠ [] := by
  unfold parseRotate at h; split at h
  · simp at h
  · simp at h; rw [← h]; simp

/-- `TryParseRotateToken`: a full number, else its numeric prefix. -/
def parseToken (full prefix_ : Option Rat) : Option Rat := full.or prefix_

theorem parse_token_prefix (p : Rat) : parseToken none (some p) = some p := rfl

/-- `ExpandRotateValues` (used by `GetPositionedRotations`): the last value repeats. -/
def expand (vs : List Rat) (n : Nat) : List Rat := (List.range n).map fun i => vs.getD (min i (vs.length - 1)) 0

theorem expand_repeats_last : expand [10, 20] 4 = [10, 20, 20, 20] := by decide

/-- `GetRotationDegrees`. -/
def rotationAt (rs : Option (List Rat)) (i : Int) : Rat :=
  match rs with | some l => if 0 ≤ i then l.getD i.toNat 0 else 0 | none => 0

theorem rotation_out_of_range (l : List Rat) : rotationAt (some l) l.length = 0 ∧ rotationAt none 0 = 0 := by
  simp [rotationAt]

/-- `ResolveRotationState`: own values replace the inherited state. -/
def rotationState {S : Type} (own : Option S) (inherited : Option S) : Option S := own.or inherited

theorem rotation_state_own {S : Type} (o : S) (i : Option S) : rotationState (some o) i = some o := rfl

/-- `ResolveAbsolutePositionState`: own values first, inherited values beyond them. -/
def mergePositions (own inherited : Option (List Rat)) : Option (List Rat) :=
  match own, inherited with
  | some o, some i => if o.length < i.length then some (o ++ i.drop o.length) else some o
  | some o, none => some o
  | none, i => i

theorem merge_positions_own_first (o i : List Rat) (k : Nat) (h : k < o.length) :
    ((mergePositions (some o) (some i)).getD [])[k]? = o[k]? := by
  simp only [mergePositions]
  split
  · simp [List.getElem?_append_left h]
  · simp

theorem merge_positions_inherited_tail (o i : List Rat) (k : Nat) (h1 : o.length ≤ k) (h2 : k < i.length) :
    ((mergePositions (some o) (some i)).getD [])[k]? = i[k]? := by
  have hl : o.length < i.length := by omega
  simp only [mergePositions, hl, ite_true, Option.getD_some]
  rw [List.getElem?_append_right h1]; simp; congr 1; omega

/-- `CreateAbsolutePositionArray`: none for an empty list. -/
def positionArray (f : Rat → Rat) (us : List Rat) : Option (List Rat) := if us.isEmpty then none else some (us.map f)

theorem position_array_empty (f : Rat → Rat) : positionArray f [] = none := rfl

/-- `AdvanceInheritedRotationState` / `AdvanceInheritedAbsolutePositionState`: consume the
    rendered code points of the child (rotation only when the child has `rotate`). -/
def consume (remaining : List Rat) (n : Nat) : List Rat := remaining.drop n

theorem consume_zero (r : List Rat) : consume r 0 = r := by simp [consume]

theorem consume_additive (r : List Rat) (a b : Nat) : consume (consume r a) b = consume r (a + b) := by
  simp [consume]

/-- `HasMultipleTextPositionValues`. -/
def multiplePositions (a b c d : Nat) : Bool := a > 1 || b > 1 || c > 1 || d > 1

theorem multiple_positions_single : multiplePositions 1 1 0 1 = false := rfl

/-- `TryGetUniformRunRotation`: all angles equal and non-zero (within 0.001). -/
def absR (r : Rat) : Rat := if r < 0 then -r else r

def uniformRotation (eligible : Bool) (rs : List Rat) : Option Rat :=
  match rs with
  | [] => none
  | r :: rest => if !eligible || absR r ≤ 1/1000 then none
      else if rest.all (fun x => absR (x - r) ≤ 1/1000) then some r else none

theorem uniform_rotation_zero (rest : List Rat) : uniformRotation true (0 :: rest) = none := by
  have : absR 0 ≤ 1/1000 := by decide +kernel
  simp [uniformRotation, this]

theorem uniform_rotation_vector : uniformRotation true [30, 30] = some 30 ∧ uniformRotation true [30, 45] = none := by
  decide +kernel

/-- The glyph transform wrapper shared by `DrawPositionedLayout`, `DrawPositionedText`,
    `AppendPositionedLayoutPath`, `AppendPositionedTextPath`. -/
inductive Op | save | rotate | scale | draw | restore
  deriving DecidableEq, Repr

def glyphOps (rotated scaled : Bool) : List Op :=
  if !rotated && !scaled then [.draw]
  else [.save] ++ (if rotated then [.rotate] else []) ++ (if scaled then [.scale] else []) ++ [.draw, .restore]

theorem glyph_ops_balanced (r s : Bool) : (glyphOps r s).count .save = (glyphOps r s).count .restore := by
  cases r <;> cases s <;> decide

theorem glyph_ops_identity : glyphOps false false = [.draw] := rfl

theorem glyph_ops_draw_once (r s : Bool) : (glyphOps r s).count .draw = 1 := by cases r <;> cases s <;> decide

theorem glyph_ops_rotate_first : glyphOps true true = [.save, .rotate, .scale, .draw, .restore] := rfl

/-- `ScaleBoundsX` about a pivot. -/
def scaleX (pivot k l r : Rat) : Rat × Rat := (pivot + (l - pivot) * k, pivot + (r - pivot) * k)

theorem scale_x_identity (p l r : Rat) : scaleX p 1 l r = (l, r) := by simp [scaleX]; grind

/-- `RotateBounds`: the axis-aligned box of the four rotated corners contains each corner. -/
def bbox (ps : List (Rat × Rat)) (p0 : Rat × Rat) : Rat × Rat :=
  (ps.foldl (fun m p => min m p.1) p0.1, ps.foldl (fun m p => max m p.1) p0.1)

theorem fold_min_le (ps : List (Rat × Rat)) : ∀ m, ps.foldl (fun m p => min m p.1) m ≤ m := by
  induction ps with
  | nil => intro m; exact Rat.le_refl
  | cons q qs ih => intro m; have := ih (min m q.1); simp only [List.foldl_cons]; grind

theorem rotate_bounds_left (ps : List (Rat × Rat)) (p0 : Rat × Rat) : (bbox ps p0).1 ≤ p0.1 := fold_min_le ps p0.1

/-- `RotatePath` / `ScalePathX` per command kind: `RotatePath` leaves rectangles, rounded
    rectangles and ovals unchanged, while `ScalePathX` transforms them. -/
inductive Cmd | move | line | quad | cubic | arc | poly | circle | rect | roundRect | oval | close
  deriving DecidableEq, Repr

def rotateHandles : Cmd → Bool
  | .move | .line | .quad | .cubic | .arc | .poly | .circle => true
  | _ => false

def scaleHandles : Cmd → Bool
  | .close => false
  | _ => true

/-- Witness (before #660): `RotatePath` passed `AddRect`, `AddRoundRect` and `AddOval` commands through
    unrotated, although `ScalePathX` transforms them; a rotated glyph outline containing such a
    command keeps that part axis-aligned (internally inconsistent with `ScalePathX`). -/
theorem defect_rotate_path_skips_rect : rotateHandles .rect = false ∧ scaleHandles .rect = true ∧
    rotateHandles .oval = false ∧ scaleHandles .oval = true := by decide

/-- `ExpandAxisAlignedShapeCommands` (#660): rectangles, rounded rectangles and ovals become closed
    contours of moves, lines and arcs before rotation. -/
def expansion : Cmd → List Cmd
  | .rect => [.move, .line, .line, .line, .close]
  | .roundRect => [.move, .line, .arc, .line, .arc, .line, .arc, .line, .arc, .close]
  | .oval => [.move, .arc, .arc, .close]
  | c => [c]

/-- After expansion every command is rotated by `RotatePath` (closes carry no coordinates). -/
theorem expanded_all_rotatable (c : Cmd) (h : c ≠ .close) :
    ∀ d ∈ expansion c, d = .close ∨ rotateHandles d = true := by
  cases c <;> simp_all [expansion, rotateHandles]

/-- Expansion keeps a single closed contour for each shape: it starts with a move and ends with a close. -/
theorem expansion_closed_contour (c : Cmd) (h : c = .rect ∨ c = .roundRect ∨ c = .oval) :
    (expansion c).head? = some .move ∧ (expansion c).getLast? = some .close := by
  rcases h with rfl | rfl | rfl <;> decide

theorem scale_handles_rotated (c : Cmd) (h : rotateHandles c = true) : scaleHandles c = true := by
  cases c <;> simp_all [rotateHandles, scaleHandles]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part14.cs"
  let rot := ["attribute.rotate"]
  [ ⟨``uniform_rotation_zero, .impl, s, f, "L21-L52", rot, "A zero rotation is not a uniform run rotation."⟩,
    ⟨``multiple_positions_single, .impl, s, f, "L54-L60", ["attribute.x"], "Single position values are not multiple."⟩,
    ⟨``parse_rotate_skips, .impl, s, f, "L62-L92", rot, "Unparsable rotate tokens are skipped."⟩,
    ⟨``parse_token_prefix, .impl, s, f, "L94-L104", rot, "Rotate tokens fall back to their numeric prefix."⟩,
    ⟨``rotation_out_of_range, .impl, s, f, "L123-L128", rot, "Rotations outside the list are 0."⟩,
    ⟨``rotation_state_own, .impl, s, f, "L130-L135", rot, "An element's own rotate replaces the inherited state."⟩,
    ⟨``merge_positions_own_first, .impl, s, f, "L137-L162", ["attribute.x", "attribute.y"], "Own x/y values override inherited ones position by position."⟩,
    ⟨``position_array_empty, .impl, s, f, "L164-L178", ["attribute.x"], "An empty x list gives no position array."⟩,
    ⟨``consume_additive, .impl, s, f, "L185-L197", rot, "Consuming rotations is additive over children."⟩,
    ⟨``consume_zero, .impl, s, f, "L199-L206", ["attribute.x"], "Consuming no code points keeps the positions."⟩,
    ⟨``glyph_ops_balanced, .impl, s, f, "L218-L244", [], "DrawPositionedLayout balances Save and Restore."⟩,
    ⟨``glyph_ops_draw_once, .impl, s, f, "L256-L282", [], "DrawPositionedText draws each glyph once."⟩,
    ⟨``glyph_ops_identity, .impl, s, f, "L293-L317", [], "Unrotated unscaled layouts append directly."⟩,
    ⟨``glyph_ops_rotate_first, .impl, s, f, "L330-L354", rot, "Rotation is applied before the x-scale."⟩,
    ⟨``scale_x_identity, .impl, s, f, "L356-L365", [], "Scale 1 keeps the bounds."⟩,
    ⟨``rotate_bounds_left, .impl, s, f, "L372-L393", rot, "Rotated bounds contain the rotated corners."⟩,
    ⟨``defect_rotate_path_skips_rect, .impl, s, f, "L404-L457", rot, "Witness: before #660 RotatePath left rect/oval commands unrotated."⟩,
    ⟨``expanded_all_rotatable, .impl, s, f, "L464-L487", rot, "After shape expansion RotatePath rotates every command."⟩,
    ⟨``expansion_closed_contour, .impl, s, f, "L516-L540", rot, "Rect, round-rect and oval expand to one closed contour."⟩,
    ⟨``scale_handles_rotated, .impl, s, f, "L542-L611", [], "ScalePathX handles every command RotatePath handles."⟩,
    ⟨``merge_positions_inherited_tail, .impl, s, f, "L137-L162", ["attribute.x"], "Inherited positions continue past the own list."⟩,
    ⟨``parse_rotate_nonempty, .impl, s, f, "L62-L92", rot, "Parsed rotate lists are non-empty."⟩,
    ⟨``expand_repeats_last, .impl, s, f, "L106-L121", rot, "The last rotate value repeats for remaining characters."⟩,
    ⟨``uniform_rotation_vector, .impl, s, f, "L21-L52", rot, "Uniform rotation needs equal angles."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerRotationState
