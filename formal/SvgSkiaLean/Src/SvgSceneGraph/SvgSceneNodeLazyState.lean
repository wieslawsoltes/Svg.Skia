import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneNode.cs — lazily allocated node state

  Rarely used node properties live in side objects (`VisualState`, `ResourceKeyState`,
  `EffectState`, `OpacityState`) that are only allocated when a non-default value is stored.
  Every property follows the same pattern: the getter returns the default without a side object;
  the setter writes the default into an existing side object (never allocating) and allocates for
  any other value. So a stored value is always read back, and storing the default on a node
  without the side object allocates nothing. `OpacityState` is additionally dropped once both of
  its fields are back to their defaults (`ClearOpacityStateIfDefault`). `HasLocalVisuals` is also
  covered here.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeLazyState

/-- One lazily stored field: `none` means the side object is not allocated. -/
def lazyGet {α : Type} (d : α) (s : Option α) : α := s.getD d

def lazySet {α : Type} [DecidableEq α] (d : α) (s : Option α) (v : α) : Option α :=
  if v = d then s.map (fun _ => d) else some v

theorem lazy_round_trip {α : Type} [DecidableEq α] (d : α) (s : Option α) (v : α) : lazyGet d (lazySet d s v) = v := by
  unfold lazyGet lazySet
  split
  · next h => subst h; cases s <;> rfl
  · rfl

theorem lazy_default_no_alloc {α : Type} [DecidableEq α] (d : α) : lazySet d none d = none := by
  simp [lazySet]

/-- Property instances (strings stand for keys and cursors, `Nat` for paints and rectangles). -/
theorem cursor_round_trip (s : Option (Option String)) (v : Option String) : lazyGet none (lazySet none s v) = v :=
  lazy_round_trip none s v

theorem background_layer_default : lazyGet false (none : Option Bool) = false := rfl

theorem background_layer_round_trip (s : Option Bool) (v : Bool) : lazyGet false (lazySet false s v) = v :=
  lazy_round_trip false s v

theorem background_clip_round_trip (s : Option (Option Nat)) (v : Option Nat) : lazyGet none (lazySet none s v) = v :=
  lazy_round_trip none s v

theorem isolation_default : lazyGet false (none : Option Bool) = false ∧ lazySet false none false = none := ⟨rfl, rfl⟩

theorem isolation_round_trip (s : Option Bool) (v : Bool) : lazyGet false (lazySet false s v) = v :=
  lazy_round_trip false s v

theorem clip_key_round_trip (s : Option (Option String)) (v : Option String) : lazyGet none (lazySet none s v) = v :=
  lazy_round_trip none s v

theorem mask_key_no_alloc : lazySet (none : Option String) none none = none := lazy_default_no_alloc none

theorem filter_key_round_trip (s : Option (Option String)) (k : String) : lazyGet none (lazySet none s (some k)) = some k :=
  lazy_round_trip none s (some k)

theorem overflow_round_trip (s : Option (Option Nat)) (v : Option Nat) : lazyGet none (lazySet none s v) = v :=
  lazy_round_trip none s v

theorem clip_rect_no_alloc : lazySet (none : Option Nat) none none = none := lazy_default_no_alloc none

theorem inner_clip_round_trip (s : Option (Option Nat)) (r : Nat) : lazyGet none (lazySet none s (some r)) = some r :=
  lazy_round_trip none s (some r)

theorem clip_path_cleared (s : Option (Option Nat)) : lazyGet none (lazySet none s none) = none :=
  lazy_round_trip none s none

theorem mask_paint_round_trip (s : Option (Option Nat)) (v : Option Nat) : lazyGet none (lazySet none s v) = v :=
  lazy_round_trip none s v

theorem mask_dst_in_cleared_keeps_state (p : Option Nat) : lazySet none (some p) none = some none := by
  simp [lazySet]

theorem blend_paint_round_trip (s : Option (Option Nat)) (v : Option Nat) : lazyGet none (lazySet none s v) = v :=
  lazy_round_trip none s v

theorem filter_paint_round_trip (s : Option (Option Nat)) (p : Nat) : lazyGet none (lazySet none s (some p)) = some p :=
  lazy_round_trip none s (some p)

theorem filter_clip_no_alloc : lazySet (none : Option Nat) none none = none ∧ lazyGet (none : Option Nat) none = none :=
  ⟨rfl, rfl⟩

theorem global_layer_default : lazyGet false (none : Option Bool) = false ∧ lazySet false none false = none := ⟨rfl, rfl⟩

theorem global_layer_round_trip (s : Option Bool) (v : Bool) : lazyGet false (lazySet false s v) = v :=
  lazy_round_trip false s v

theorem global_clip_round_trip (s : Option (Option Nat)) (v : Option Nat) : lazyGet none (lazySet none s v) = v :=
  lazy_round_trip none s v

/-- `OpacityState`: (paint, value) with defaults (none, 1); dropped when both are default. -/
def clearIfDefault (s : Option (Option Nat × Rat)) : Option (Option Nat × Rat) :=
  match s with
  | some (none, v) => if v = 1 then none else s
  | _ => s

def setOpacity (s : Option (Option Nat × Rat)) (p : Option Nat) : Option (Option Nat × Rat) :=
  match p with
  | none => clearIfDefault (s.map fun st => (none, st.2))
  | some q => some (some q, (s.map (·.2)).getD 1)

def setOpacityValue (s : Option (Option Nat × Rat)) (v : Rat) : Option (Option Nat × Rat) :=
  if v = 1 then clearIfDefault (s.map fun st => (st.1, 1)) else some ((s.map (·.1)).getD none, v)

def opacityValue (s : Option (Option Nat × Rat)) : Rat := (s.map (·.2)).getD 1

def opacityPaint (s : Option (Option Nat × Rat)) : Option Nat := (s.map (·.1)).getD none

theorem clear_if_default_drops : clearIfDefault (some (none, 1)) = none := by simp [clearIfDefault]

theorem opacity_paint_round_trip (s : Option (Option Nat × Rat)) (p : Option Nat) : opacityPaint (setOpacity s p) = p := by
  cases p with
  | none =>
    cases s with
    | none => rfl
    | some st => simp only [setOpacity, Option.map_some, clearIfDefault]; split <;> simp [opacityPaint]
  | some q => rfl

theorem opacity_value_round_trip (s : Option (Option Nat × Rat)) (v : Rat) : opacityValue (setOpacityValue s v) = v := by
  unfold setOpacityValue
  split
  · next h =>
    subst h
    cases s with
    | none => rfl
    | some st =>
      obtain ⟨p, w⟩ := st
      cases p <;> simp [clearIfDefault, opacityValue]
  · rfl

theorem opacity_value_default : opacityValue none = 1 := rfl

theorem opacity_reset_frees : setOpacityValue (some (none, 1 / 2)) 1 = none := by
  simp [setOpacityValue, clearIfDefault]

/-- `HasLocalVisuals`: a non-empty local model, or a local path with fill or stroke. -/
def hasLocalVisuals (modelCommands : Nat) (path fill stroke : Bool) : Bool :=
  modelCommands > 0 || (path && (fill || stroke))

theorem local_visuals_path_without_paint : hasLocalVisuals 0 true false false = false := rfl

theorem local_visuals_model (n : Nat) (p f s : Bool) : hasLocalVisuals (n + 1) p f s = true := by
  simp [hasLocalVisuals]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneNode"
  let f := "src/Svg.SceneGraph/SvgSceneNode.cs"
  [ ⟨``cursor_round_trip, .impl, s, f, "L62-L75", ["property.cursor"], "A stored cursor is read back."⟩,
    ⟨``background_layer_default, .impl, s, f, "L80-L80", ["property.enable-background"], "Nodes create no background layer by default."⟩,
    ⟨``background_layer_round_trip, .impl, s, f, "L81-L94", ["property.enable-background"], "The background layer flag is read back."⟩,
    ⟨``background_clip_round_trip, .impl, s, f, "L100-L113", ["property.enable-background"], "The background clip is read back."⟩,
    ⟨``isolation_default, .impl, s, f, "L118-L118", [], "Nodes are not isolation groups by default."⟩,
    ⟨``isolation_round_trip, .impl, s, f, "L119-L132", [], "The isolation flag is read back."⟩,
    ⟨``clip_key_round_trip, .impl, s, f, "L138-L151", ["property.clip-path"], "The clip resource key is read back."⟩,
    ⟨``mask_key_no_alloc, .impl, s, f, "L157-L170", ["property.mask"], "Clearing a mask key allocates nothing."⟩,
    ⟨``filter_key_round_trip, .impl, s, f, "L176-L189", ["property.filter"], "The filter resource key is read back."⟩,
    ⟨``overflow_round_trip, .impl, s, f, "L242-L255", ["property.overflow"], "The overflow clip is read back."⟩,
    ⟨``clip_rect_no_alloc, .impl, s, f, "L261-L274", ["property.clip"], "Clearing the clip rectangle allocates nothing."⟩,
    ⟨``inner_clip_round_trip, .impl, s, f, "L280-L293", [], "The inner clip is read back."⟩,
    ⟨``clip_path_cleared, .impl, s, f, "L299-L312", ["property.clip-path"], "A cleared clip path reads as none."⟩,
    ⟨``mask_paint_round_trip, .impl, s, f, "L318-L331", ["property.mask"], "The mask paint is read back."⟩,
    ⟨``mask_dst_in_cleared_keeps_state, .impl, s, f, "L337-L350", ["property.mask"], "Clearing keeps an existing side object."⟩,
    ⟨``opacity_paint_round_trip, .impl, s, f, "L356-L370", ["property.opacity"], "The opacity paint is read back."⟩,
    ⟨``opacity_value_default, .impl, s, f, "L375-L375", ["property.opacity"], "Opacity defaults to 1."⟩,
    ⟨``opacity_value_round_trip, .impl, s, f, "L376-L390", ["property.opacity"], "The opacity value is read back."⟩,
    ⟨``blend_paint_round_trip, .impl, s, f, "L396-L409", [], "The blend paint is read back."⟩,
    ⟨``filter_paint_round_trip, .impl, s, f, "L415-L428", ["property.filter"], "The filter paint is read back."⟩,
    ⟨``filter_clip_no_alloc, .impl, s, f, "L434-L447", ["filters.FilterEffectsRegion"], "Clearing the filter clip allocates nothing."⟩,
    ⟨``global_layer_default, .impl, s, f, "L452-L452", ["property.filter"], "Filters use no global layer by default."⟩,
    ⟨``global_layer_round_trip, .impl, s, f, "L453-L466", ["property.filter"], "The global layer flag is read back."⟩,
    ⟨``global_clip_round_trip, .impl, s, f, "L472-L485", ["filters.FilterEffectsRegion"], "The global filter clip is read back."⟩,
    ⟨``local_visuals_path_without_paint, .impl, s, f, "L510-L512", [], "A path without paint is not a local visual."⟩,
    ⟨``local_visuals_model, .impl, s, f, "L510-L512", [], "A recorded local model is a local visual."⟩,
    ⟨``clear_if_default_drops, .impl, s, f, "L534-L540", ["property.opacity"], "Default opacity state is dropped."⟩,
    ⟨``opacity_reset_frees, .impl, s, f, "L534-L540", ["property.opacity"], "Resetting opacity frees the state."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeLazyState
