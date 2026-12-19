import SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerBindings
import SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationColourClamping

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part02.cs — general laws of bindings and event timing

  Quantified companions of `SvgAnimationControllerBindings` (SMIL 3 / SVG 1.1 §19):
  * timing lists never contain unparsable tokens and keep every parsable one;
  * a target outside the root's children disables the top-level index optimisation;
  * access-key dependents are listed once and dependencies are exactly the access-key specs;
  * preserved event times come from future instances of the same key, and pruning only removes;
  * only `motion`/`transform`/named attribute animations have an attribute name;
  * event-handler attributes are `on` plus lower-case ASCII letters, and the listed attributes are
    never animated.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerBindingsGeneral

open SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerBindings
open SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationColourClamping (nonAnimatable isEventHandler)

/-! ## Timing -/

theorem parse_timing_no_junk (b i : Bool) (ts : List Token) : ∀ t ∈ parseTiming b i ts, t ≠ .junk := by
  intro t ht
  unfold parseTiming at ht
  split at ht
  · split at ht <;> simp at ht; subst ht; decide
  · simp at ht; exact ht.2

theorem parse_timing_keeps (i : Bool) (ts : List Token) (t : Token) (h : t ∈ ts) (hj : t ≠ .junk) :
    t ∈ parseTiming false i ts := by
  simp [parseTiming, h, hj]

theorem event_spec_id (p : Option Spec) : eventSpec p = p := rfl

/-! ## Discovery -/

theorem map_m_none_of_mem (ts : List (Option Nat)) (h : none ∈ ts) : ts.mapM id = none := by
  induction ts with
  | nil => simp at h
  | cons x xs ih =>
    rcases List.mem_cons.mp h with rfl | hm
    · simp
    · cases x <;> simp [ih hm]

/-- A target outside the root's children disables the top-level index optimisation. -/
theorem top_level_detached (ts : List (Option Nat)) (h : none ∈ ts) : topLevelIndexes ts = none := by
  unfold topLevelIndexes
  split
  · rfl
  · simp [map_m_none_of_mem ts h]

theorem inside_defs_iff (as : List Bool) : insideDefs as = true ↔ true ∈ as := by
  simp [insideDefs]

theorem attribute_name_none_iff (a : Anim) : attributeName a = none ↔ a = .other ∨ a = .attribute none := by
  rcases a with _ | (_ | _) | (_ | _) | _ <;> simp [attributeName]

/-! ## Event dependencies -/

theorem add_once_mem (l : List Nat) (b : Nat) : b ∈ addOnce l b := by
  unfold addOnce; split
  · rename_i h; simpa using h
  · simp

theorem add_once_keeps (l : List Nat) (b x : Nat) (h : x ∈ l) : x ∈ addOnce l b := by
  unfold addOnce; split
  · exact h
  · simp [h]

theorem access_key_dependencies_mem (specs : List Spec) (k : String) :
    k ∈ accessKeyDependencies specs ↔ Spec.accessKey k ∈ specs := by
  simp only [accessKeyDependencies, List.mem_filterMap]
  constructor
  · rintro ⟨s, hs, hk⟩
    rw [access_key_only_access_key s k hk] at hs; exact hs
  · intro h; exact ⟨_, h, rfl⟩

/-- Preserved event times come from future instances of the same key. -/
theorem relevant_sources_future (k : String) (now : Nat) (inst : List (Nat × String × Option Nat)) (s : Nat)
    (h : s ∈ relevantSources k now inst) : ∃ t, now < t ∧ (t, k, some s) ∈ inst := by
  simp only [relevantSources, List.mem_filterMap] at h
  obtain ⟨⟨t, k', src⟩, hm, hs⟩ := h
  split at hs
  · rename_i hc
    obtain ⟨h1, rfl⟩ := hc
    subst hs
    exact ⟨t, h1, hm⟩
  · simp at hs

/-- Pruning only removes event times. -/
theorem prune_subset (ts : List Nat) (d : Bool) (r : Nat → Bool) : ∀ x ∈ prune ts d r, x ∈ ts := by
  intro x hx
  unfold prune at hx
  split at hx
  · exact hx
  · split at hx
    · simp at hx
    · exact (List.mem_filter.mp hx).1

/-! ## Attributes -/

theorem non_animatable_iff (a : String) :
    SvgAnimationColourClamping.binds a = false ↔ a ∈ nonAnimatable := by
  simp [SvgAnimationColourClamping.binds]

/-- Event-handler attributes are `on` followed by lower-case ASCII letters only. -/
theorem event_handler_shape (n : List Char) (h : isEventHandler n = true) :
    2 < n.length ∧ n.take 2 = ['o', 'n'] ∧ ∀ c ∈ n.drop 2, 'a' ≤ c ∧ c ≤ 'z' := by
  unfold isEventHandler at h
  split at h
  · rename_i rest
    simp only [Bool.and_eq_true, Bool.not_eq_true', List.isEmpty_eq_false_iff, List.all_eq_true,
      decide_eq_true_eq] at h
    obtain ⟨hne, hall⟩ := h
    refine ⟨?_, rfl, fun c hc => ?_⟩
    · have : rest.length ≠ 0 := by simpa using hne
      simp; omega
    · simpa using hall c (by simpa using hc)
  · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs"
  [ ⟨``add_once_mem, .impl, s, f, "L16-L41", [], "Access-key dependents always include the binding."⟩,
    ⟨``add_once_keeps, .impl, s, f, "L16-L41", [], "Adding a dependent keeps existing ones."⟩,
    ⟨``top_level_detached, .impl, s, f, "L95-L122", [], "Detached targets disable the top-level index optimisation."⟩,
    ⟨``access_key_dependencies_mem, .impl, s, f, "L135-L144", ["animate.TimingAttributes"], "Access-key dependencies are exactly the access-key specs."⟩,
    ⟨``inside_defs_iff, .impl, s, f, "L242-L253", [], "An element is inside defs exactly with a defs ancestor."⟩,
    ⟨``parse_timing_no_junk, .impl, s, f, "L279-L316", ["animate.TimingAttributes"], "Timing lists never contain unparsable tokens."⟩,
    ⟨``parse_timing_keeps, .impl, s, f, "L279-L316", ["animate.TimingAttributes"], "Every parsable timing token is kept."⟩,
    ⟨``prune_subset, .impl, s, f, "L340-L363", [], "Pruning only removes event times."⟩,
    ⟨``relevant_sources_future, .impl, s, f, "L395-L413", [], "Preserved times come from future instances of the same key."⟩,
    ⟨``event_spec_id, .impl, s, f, "L415-L426", [], "Event timing specs are passed through as parsed."⟩,
    ⟨``non_animatable_iff, .impl, s, f, "L442-L450", ["animate.TargetAttributes"], "Exactly the listed attributes are never animated."⟩,
    ⟨``event_handler_shape, .impl, s, f, "L452-L463", ["animate.TargetAttributes"], "Event handlers are on plus lower-case ASCII letters."⟩,
    ⟨``attribute_name_none_iff, .impl, s, f, "L465-L485", ["animate.TargetAttributes"], "Only unnamed attribute animations and other elements have no attribute."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerBindingsGeneral
