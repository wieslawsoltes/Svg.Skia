import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.6 `pointer-events` with clipping, masking and filters

  Hit-testing uses the element's geometry restricted by its clipping path (a binary boundary):
  points in clipped-away regions never hit. Masks and filters are ignored: an area where the
  mask is fully transparent still captures events, and the filter's output extent plays no
  role. Svg.Skia: `SvgSceneHitTestService` checks `Clip`/`InnerClip`/`ClipPath` only.
-/

namespace SvgSkiaLean.Spec.Interact.PointerEventsProperty

structure HitInputs (P : Type) where
  geometry : P → Bool
  clip : Option (P → Bool)
  maskAlpha : Option (P → Rat)
  filterExtent : Option (P → Bool)

def hits {P : Type} (h : HitInputs P) (p : P) : Bool :=
  h.geometry p && (h.clip.map (· p)).getD true

theorem hit_testing_clip_mask_filter {P : Type} (g c : P → Bool) (m : P → Rat) (f : P → Bool) (p : P) :
    hits ⟨g, some c, none, none⟩ p = (g p && c p) ∧
    (c p = false → hits ⟨g, some c, none, none⟩ p = false) ∧
    hits ⟨g, none, some m, none⟩ p = g p ∧
    hits ⟨g, none, none, some f⟩ p = g p := by
  refine ⟨rfl, fun h => ?_, ?_, ?_⟩ <;> simp [hits, *]

/-- Event-based timing: `begin="id.click+offset"` resolves to an instance time `t + offset`
    when the event occurs at `t`. -/
def eventInstanceTime (eventTime offset : Rat) : Rat := eventTime + offset

theorem event_value_instance_time (t o : Rat) :
    eventInstanceTime t o = t + o ∧ eventInstanceTime t 0 = t := by
  simp [eventInstanceTime, Rat.add_zero]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Interact"
  let a := "spec:interact.html#PointerEventsProperty"
  [ ⟨``hit_testing_clip_mask_filter, .spec, s, a, "-",
      ["interact.PointerEventsProperty#1", "interact.PointerEventsProperty#2",
       "interact.PointerEventsProperty#3", "masking.clipPath-geometry#2"],
      "Hit-testing honours clipping paths but ignores masks and filters."⟩,
    ⟨``event_value_instance_time, .spec, s, "spec:interact.html#event-processing", "-",
      ["interact.event-processing#2"],
      "An event-value begin/end resolves to an instance time at the event time plus offset."⟩ ]

end SvgSkiaLean.Spec.Interact.PointerEventsProperty
