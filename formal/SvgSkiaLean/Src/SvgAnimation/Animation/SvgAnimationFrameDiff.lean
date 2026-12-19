import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationFrameState.cs, SvgAnimationHostBackend.cs, SvgAnimationInvalidation.cs

  Animation frames are maps from `element|attribute` keys to animated values. Consecutive frames
  are diffed so that only changed attributes are re-applied to the retained scene:
  * an attribute is dirty when it is new or its value/target changed; removed keys are reported
    separately; the dirty count is exactly dirty + removed;
  * equivalent frames have nothing dirty and nothing removed;
  * the first frame (no previous) is entirely dirty.
  Host backends fall back from native composition to the render loop, then a dispatcher timer,
  then manual ticking.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationFrameDiff

abbrev Frame := List (String × Nat)

def changed (prev : Frame) (k : String) (v : Nat) : Bool := prev.lookup k != some v

/-- `EnumerateDirtyAttributes`. -/
def dirty (cur : Frame) (prev : Option Frame) : List String :=
  match prev with
  | none => cur.map (·.1)
  | some p => (cur.filter fun kv => changed p kv.1 kv.2).map (·.1)

/-- `EnumerateRemovedKeys` / `EnumerateRemovedAttributes`. -/
def removed (cur : Frame) (prev : Option Frame) : List String :=
  match prev with
  | none => []
  | some p => (p.filter fun kv => (cur.lookup kv.1).isNone).map (·.1)

/-- `GetDirtyTargetCount`. -/
def dirtyCount (cur : Frame) (prev : Option Frame) : Nat :=
  match prev with
  | none => cur.length
  | some p => (cur.countP fun kv => changed p kv.1 kv.2) + (p.countP fun kv => (cur.lookup kv.1).isNone)

theorem dirty_count_is_dirty_plus_removed (cur : Frame) (prev : Option Frame) :
    dirtyCount cur prev = (dirty cur prev).length + (removed cur prev).length := by
  cases prev <;> simp [dirtyCount, dirty, removed, List.countP_eq_length_filter]

theorem first_frame_all_dirty (cur : Frame) : dirty cur none = cur.map (·.1) := rfl
theorem first_frame_nothing_removed (cur : Frame) : removed cur none = [] := rfl
theorem identical_frame_clean : dirty [("a|x", 1)] (some [("a|x", 1)]) = [] := by decide
theorem changed_value_dirty : dirty [("a|x", 2)] (some [("a|x", 1)]) = ["a|x"] := by decide
theorem dropped_key_removed : removed [] (some [("a|x", 1)]) = ["a|x"] := by decide
theorem removed_attributes_match_keys : removed [("b|y", 0)] (some [("a|x", 1), ("b|y", 0)]) = ["a|x"] := by decide

/-- `HasSameValue`: name, value and target address all equal. -/
def sameValue (a b : String × String × String) : Bool := a == b
theorem target_matters : sameValue ("fill", "red", "0/1") ("fill", "red", "0/2") = false := by decide

/-- `IsEquivalentTo`: same size and every key has the same value. -/
def equivalent (a b : Frame) : Bool := a.length == b.length && a.all fun kv => b.lookup kv.1 == some kv.2
theorem frame_equivalent_self : equivalent [("a|x", 1)] [("a|x", 1)] = true := by decide
theorem different_sizes_not_equivalent : equivalent [] [("a|x", 1)] = false := by decide

/-- Constructor: frames keep their time, version and attributes. -/
def mk (time version : Nat) (attrs : Frame) : Nat × Nat × Frame := (time, version, attrs)
theorem frame_keeps_attributes (t v : Nat) (a : Frame) : (mk t v a).2.2 = a := rfl

/-! ## Host backends -/

inductive Backend | nativeComposition | renderLoop | dispatcherTimer | manual
  deriving DecidableEq

/-- `ResolveNativeCompositionFallback`. -/
def fallback (renderLoop dispatcher : Bool) : Backend :=
  if renderLoop then .renderLoop else if dispatcher then .dispatcherTimer else .manual

theorem render_loop_preferred (d : Bool) : fallback true d = .renderLoop := rfl
theorem manual_last : fallback false false = .manual := rfl

/-- `SupportsAutomaticTicks`. -/
def automaticTicks (renderLoop dispatcher : Bool) : Bool := renderLoop || dispatcher
theorem no_tick_source_manual : automaticTicks false false = false := rfl

/-- `IsFallback`: a reason and a different backend. -/
def isFallback (reasonBlank : Bool) (requested actual : Backend) : Bool := !reasonBlank && requested != actual
theorem same_backend_not_fallback (b : Backend) : isFallback false b b = false := by cases b <;> rfl

/-- `AffectsDescendantSubtree`: inherited presentation attributes only. -/
def inheritedAttrs : List String := ["fill", "stroke", "font-size", "visibility", "color"]
def affectsDescendants (name : String) : Bool := !name.isEmpty && inheritedAttrs.contains name
theorem fill_affects_descendants : affectsDescendants "fill" = true := by decide
theorem x_not_inherited : affectsDescendants "x" = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationFrameState"
  let f := "src/Svg.Animation/Animation/SvgAnimationFrameState.cs"
  let h := "src/Svg.Animation/Animation/SvgAnimationHostBackend.cs"
  [ ⟨``target_matters, .impl, s, f, "L24-L29", [], "Attribute states compare their target address."⟩,
    ⟨``frame_keeps_attributes, .impl, s, f, "L36-L41", [], "Frames keep their attributes."⟩,
    ⟨``frame_equivalent_self, .perf, s, f, "L56-L78", ["animate.Introduction"], "Identical frames are equivalent."⟩,
    ⟨``different_sizes_not_equivalent, .impl, s, f, "L56-L78", [], "Frames of different sizes differ."⟩,
    ⟨``dirty_count_is_dirty_plus_removed, .impl, s, f, "L80-L107", [], "The dirty count is dirty plus removed."⟩,
    ⟨``first_frame_all_dirty, .impl, s, f, "L109-L129", [], "The first frame is entirely dirty."⟩,
    ⟨``identical_frame_clean, .perf, s, f, "L109-L129", [], "Unchanged attributes are not dirty."⟩,
    ⟨``changed_value_dirty, .impl, s, f, "L109-L129", [], "Changed values are dirty."⟩,
    ⟨``first_frame_nothing_removed, .impl, s, f, "L131-L145", [], "The first frame removes nothing."⟩,
    ⟨``dropped_key_removed, .impl, s, f, "L131-L145", ["animate.TimingAttributes"], "Ended animations remove their keys."⟩,
    ⟨``removed_attributes_match_keys, .impl, s, f, "L147-L161", [], "Removed attributes match removed keys."⟩,
    ⟨``same_backend_not_fallback, .impl, s, h, "L55-L57", [], "The requested backend is not a fallback."⟩,
    ⟨``no_tick_source_manual, .impl, s, h, "L175-L178", [], "Without tick sources playback is manual."⟩,
    ⟨``render_loop_preferred, .impl, s, h, "L180-L204", [], "The render loop is the first fallback."⟩,
    ⟨``manual_last, .impl, s, h, "L180-L204", [], "Manual ticking is the last fallback."⟩,
    ⟨``fill_affects_descendants, .impl, s, "src/Svg.Animation/SvgAnimationInvalidation.cs", "L64-L68", ["styling.Inheritance"], "Inherited attributes affect descendants."⟩,
    ⟨``x_not_inherited, .impl, s, "src/Svg.Animation/SvgAnimationInvalidation.cs", "L64-L68", [], "Geometry attributes do not."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationFrameDiff
