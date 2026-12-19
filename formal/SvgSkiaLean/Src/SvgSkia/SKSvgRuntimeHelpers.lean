import SvgSkiaLean.Core.LawEntry

/-!
  # SKSvg runtime helpers in the split part files

  * `SKSvg.AnimationLayers.cs`: `RetainedAnimationLayerEntry.Sync`/`Rebuild` dirty tracking and
    the picture ownership protocol of `ReplaceRegisteredPicture` / `DisposeRegisteredPicture` /
    `DisposeDeferredPictures` (every replaced native picture is disposed exactly once, either
    immediately or after the frame via the deferred list).
  * `SKSvg.Model.Part01.cs`: animation `Begin`/`End` by id short-circuit on unknown ids;
    `NotifyPointerEvent` refreshes the frame only when the event was recorded.
  * `SKSvg.Model.Part04.cs` / `Part05.cs`: text-selection clearing re-renders only when a
    selection existed; `GetBoundedFocusCharnum`; `AreSameVisualSelectionLine`;
    `GetStandaloneViewport`.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgRuntimeHelpers

/-! ## Retained animation layers -/

structure Layer where
  root : Nat
  order : Nat
  dirty : Bool

/-- `Sync`: returns whether root or order changed; a change marks the layer dirty. -/
def sync (l : Layer) (root order : Nat) : Bool × Layer :=
  let changed := l.root != root || l.order != order
  (changed, { root, order, dirty := l.dirty || changed })

theorem sync_same_is_noop (l : Layer) : sync l l.root l.order = (false, l) := by
  simp [sync]

theorem sync_change_marks_dirty (l : Layer) (r o : Nat) (h : (sync l r o).1 = true) : (sync l r o).2.dirty = true := by
  simp [sync] at h ⊢; omega

/-- `Rebuild` short-circuit: a clean layer with a model and a picture is reused. -/
def needsRebuild (dirty hasModel hasPicture : Bool) : Bool := dirty || !hasModel || !hasPicture

theorem clean_complete_layer_reused : needsRebuild false true true = false := rfl

theorem dirty_layer_rebuilt (m p : Bool) : needsRebuild true m p = true := rfl

/-- Picture ownership: `DisposeRegisteredPicture` either disposes now or appends to the deferred
    list; `DisposeDeferredPictures` disposes the list and clears it. -/
structure Pictures where
  disposed : List Nat
  deferred : List Nat

def disposeRegistered (s : Pictures) (picture : Option Nat) (defer : Bool) : Pictures :=
  match picture with
  | none => s
  | some p => if defer then { s with deferred := s.deferred ++ [p] } else { s with disposed := s.disposed ++ [p] }

def disposeDeferred (s : Pictures) : Pictures := { disposed := s.disposed ++ s.deferred, deferred := [] }

/-- After the deferred flush, a replaced picture has been disposed whichever path it took. -/
theorem replaced_picture_disposed (s : Pictures) (p : Nat) (defer : Bool) :
    p ∈ (disposeDeferred (disposeRegistered s (some p) defer)).disposed := by
  cases defer <;> simp [disposeRegistered, disposeDeferred]

/-- The flush leaves nothing pending and disposes each deferred picture once. -/
theorem flush_clears (s : Pictures) :
    (disposeDeferred s).deferred = [] ∧ (disposeDeferred s).disposed.length = s.disposed.length + s.deferred.length := by
  simp [disposeDeferred]

/-- A missing native picture disposes nothing. -/
theorem missing_picture_noop (s : Pictures) (d : Bool) : disposeRegistered s none d = s := rfl

/-- `ReplaceRegisteredPicture`: a new picture is registered only when both model and picture exist. -/
def registersNew (hasModel hasPicture : Bool) : Bool := hasModel && hasPicture

theorem register_requires_both (m p : Bool) : registersNew m p = true ↔ m = true ∧ p = true := by
  simp [registersNew]

/-! ## Animation control and pointer notifications -/

/-- `BeginAnimationElement(id, …)` / `EndAnimationElement(id, …)`: unknown ids return false
    without scheduling. -/
def scheduleById {A : Type} (lookup : Option A) (schedule : A → Bool) : Bool :=
  match lookup with | some a => schedule a | none => false

theorem unknown_id_not_scheduled {A : Type} (f : A → Bool) : scheduleById none f = false := rfl

/-- `NotifyPointerEvent` returns `recorded` and refreshes exactly when it is true. -/
def notifyPointer (recorded : Bool) : Bool × Bool := (recorded, recorded)

theorem refresh_iff_recorded (r : Bool) : (notifyPointer r).2 = (notifyPointer r).1 := rfl

/-! ## Text selection -/

/-- `ClearTextSelection` re-renders only when a selection existed (and a scene is available). -/
def clearRerenders (hadSelection sceneAvailable : Bool) : Bool := hadSelection && sceneAvailable

theorem no_selection_no_render (s : Bool) : clearRerenders false s = false := rfl

/-- `GetBoundedFocusCharnum` (64-bit end, so no overflow). -/
def boundedFocus (charnum nchars count : Int) : Int :=
  if nchars ≤ 0 then charnum else if charnum + nchars ≥ count then count - 1 else charnum + nchars - 1

theorem focus_within_text (c n k : Int) (hn : 0 < n) : boundedFocus c n k < k := by
  unfold boundedFocus; split <;> (try split) <;> omega

theorem focus_is_last_selected (c n k : Int) (hn : 0 < n) (h : c + n < k) : boundedFocus c n k = c + n - 1 := by
  unfold boundedFocus; split <;> (try split) <;> omega

theorem empty_selection_focus (c n k : Int) (hn : n ≤ 0) : boundedFocus c n k = c := by
  simp [boundedFocus, hn]

/-- `AreSameVisualSelectionLine` on `(top, bottom)` intervals, heights as given. -/
def sameLine (t1 b1 t2 b2 : Int) : Bool :=
  let overlap := min b1 b2 - max t1 t2
  let h1 := if b1 - t1 < 0 then t1 - b1 else b1 - t1
  let h2 := if b2 - t2 < 0 then t2 - b2 else b2 - t2
  let minH := min h1 h2
  decide (0 < minH) && decide (2 * overlap ≥ minH)

theorem same_line_symmetric (t1 b1 t2 b2 : Int) : sameLine t1 b1 t2 b2 = sameLine t2 b2 t1 b1 := by
  simp only [sameLine]; grind

theorem rect_same_line_as_itself (t b : Int) (h : t < b) : sameLine t b t b = true := by
  simp [sameLine]; omega

/-- `GetStandaloneViewport`: a missing or degenerate viewport is empty. -/
def standaloneViewport (vp : Option (Int × Int × Int × Int)) : Option (Int × Int × Int × Int) :=
  match vp with
  | some (l, t, w, h) => if w ≤ 0 ∨ h ≤ 0 then none else some (l, t, w, h)
  | none => none

theorem viewport_positive (vp : Option (Int × Int × Int × Int)) (l t w h : Int)
    (hv : standaloneViewport vp = some (l, t, w, h)) : 0 < w ∧ 0 < h := by
  rcases vp with _ | ⟨l', t', w', h'⟩
  · simp [standaloneViewport] at hv
  · simp only [standaloneViewport] at hv; split at hv
    · simp at hv
    · simp at hv; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  [ ⟨``sync_same_is_noop, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L49-L60", ["animate.Introduction"],
      "Syncing a layer to its own root and order changes nothing."⟩,
    ⟨``sync_change_marks_dirty, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L49-L60", ["animate.Introduction"],
      "A root or order change marks the layer dirty."⟩,
    ⟨``clean_complete_layer_reused, .perf, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L67-L87", [],
      "Rebuild reuses a clean layer that has a model and a picture."⟩,
    ⟨``dirty_layer_rebuilt, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L67-L87", [],
      "Dirty layers are always re-recorded."⟩,
    ⟨``replaced_picture_disposed, .memory, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L528-L548", [],
      "A replaced native picture is disposed immediately or at the deferred flush."⟩,
    ⟨``flush_clears, .memory, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L550-L558", [],
      "DisposeDeferredPictures disposes every deferred picture once and clears the list."⟩,
    ⟨``missing_picture_noop, .memory, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L528-L548", [],
      "Disposing a missing picture does nothing."⟩,
    ⟨``register_requires_both, .memory, s, "src/Svg.Skia/SKSvg.AnimationLayers.cs", "L513-L526", [],
      "ReplaceRegisteredPicture registers a new picture only with both model and native picture."⟩,
    ⟨``unknown_id_not_scheduled, .impl, s, "src/Svg.Skia/SKSvg.Model.Part01.cs", "L495-L530", ["animate.InterfaceElementTimeControl"],
      "beginElement/endElement by an unknown id schedule nothing."⟩,
    ⟨``refresh_iff_recorded, .impl, s, "src/Svg.Skia/SKSvg.Model.Part01.cs", "L532-L541", ["interact.pointer-processing"],
      "NotifyPointerEvent refreshes the frame exactly when the event was recorded."⟩,
    ⟨``no_selection_no_render, .perf, s, "src/Svg.Skia/SKSvg.Model.Part04.cs", "L408-L421", [],
      "Clearing an empty text selection does not re-render."⟩,
    ⟨``focus_within_text, .impl, s, "src/Svg.Skia/SKSvg.Model.Part05.cs", "L77-L86", ["text.CharactersAndGlyphs"],
      "The bounded focus character stays inside the text."⟩,
    ⟨``focus_is_last_selected, .impl, s, "src/Svg.Skia/SKSvg.Model.Part05.cs", "L77-L86", ["text.CharactersAndGlyphs"],
      "Inside the text the focus is the last selected character."⟩,
    ⟨``empty_selection_focus, .impl, s, "src/Svg.Skia/SKSvg.Model.Part05.cs", "L77-L86", [],
      "An empty selection focuses its start."⟩,
    ⟨``same_line_symmetric, .impl, s, "src/Svg.Skia/SKSvg.Model.Part05.cs", "L70-L75", [],
      "AreSameVisualSelectionLine is symmetric."⟩,
    ⟨``rect_same_line_as_itself, .impl, s, "src/Svg.Skia/SKSvg.Model.Part05.cs", "L70-L75", [],
      "A non-degenerate selection rect is on its own line."⟩,
    ⟨``viewport_positive, .impl, s, "src/Svg.Skia/SKSvg.Model.Part05.cs", "L277-L290", ["coords.ViewportSpace"],
      "The standalone viewport is either empty or has positive size."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgRuntimeHelpers
