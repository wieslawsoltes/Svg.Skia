import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.5.23 `SVGLocatable.getBBox()`

  `getBBox` returns the actual bounding box of the element's current geometry at the time of
  the call, even when the element has not been rendered yet: it is computed from the live
  geometry, never from a (possibly absent or stale) rendering cache.
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGLocatable

structure Box where
  minX : Rat
  minY : Rat
  maxX : Rat
  maxY : Rat
  deriving DecidableEq, Repr

def Box.contains (b : Box) (q : Rat × Rat) : Prop :=
  b.minX ≤ q.1 ∧ b.minY ≤ q.2 ∧ q.1 ≤ b.maxX ∧ q.2 ≤ b.maxY

def Box.extend (b : Box) (q : Rat × Rat) : Box :=
  ⟨if b.minX ≤ q.1 then b.minX else q.1, if b.minY ≤ q.2 then b.minY else q.2,
   if q.1 ≤ b.maxX then b.maxX else q.1, if q.2 ≤ b.maxY then b.maxY else q.2⟩

/-- Tight bounding box of a non-empty point list. -/
def bbox : List (Rat × Rat) → Option Box
  | [] => none
  | p :: ps => some (ps.foldl Box.extend ⟨p.1, p.2, p.1, p.2⟩)

structure ElemState where
  geometry : List (Rat × Rat)
  renderedBBox : Option Box

def getBBox (s : ElemState) : Option Box := bbox s.geometry

/-- Extending keeps every point the box already contained, and adds the new point. -/
theorem extend_spec (b : Box) (q x : Rat × Rat) :
    (b.contains x → (b.extend q).contains x) ∧ (b.extend q).contains q := by
  simp only [Box.contains, Box.extend]
  constructor
  · intro h; refine ⟨?_, ?_, ?_, ?_⟩ <;> split <;> grind
  · refine ⟨?_, ?_, ?_, ?_⟩ <;> split <;> grind

theorem fold_contains (ps : List (Rat × Rat)) (b : Box) :
    (∀ x, b.contains x → (ps.foldl Box.extend b).contains x) ∧
    ∀ q ∈ ps, (ps.foldl Box.extend b).contains q := by
  induction ps generalizing b with
  | nil => simp
  | cons q qs ih =>
    simp only [List.foldl_cons, List.mem_cons]
    have ih' := ih (b.extend q)
    refine ⟨fun x hx => ih'.1 x ((extend_spec b q x).1 hx), ?_⟩
    rintro x (rfl | hx)
    · exact ih'.1 _ (extend_spec b x x).2
    · exact ih'.2 x hx

theorem get_bbox_actual (s : ElemState) (cache : Option Box) :
    getBBox { s with renderedBBox := cache } = getBBox s ∧
    ∀ b, getBBox s = some b → ∀ q ∈ s.geometry, b.contains q := by
  refine ⟨rfl, fun b hb q hq => ?_⟩
  unfold getBBox at hb
  match hg : s.geometry, hb with
  | p :: ps, hb =>
    simp only [bbox, Option.some.injEq] at hb
    subst hb
    have := fold_contains ps ⟨p.1, p.2, p.1, p.2⟩
    rw [hg] at hq
    rcases List.mem_cons.mp hq with rfl | hq
    · exact this.1 _ ⟨Rat.le_refl, Rat.le_refl, Rat.le_refl, Rat.le_refl⟩
    · exact this.2 q hq

theorem unrendered_example :
    getBBox ⟨[(0, 0), (10, 5)], none⟩ = some ⟨0, 0, 10, 5⟩ ∧
    getBBox ⟨[(0, 0), (10, 5)], some ⟨0, 0, 1, 1⟩⟩ = some ⟨0, 0, 10, 5⟩ := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:types.html#InterfaceSVGLocatable"
  [ ⟨``get_bbox_actual, .spec, "Spec/Types", a, "-", ["types.InterfaceSVGLocatable#1"],
      "getBBox is the tight box of the live geometry, whatever the rendering state."⟩,
    ⟨``unrendered_example, .spec, "Spec/Types", a, "-", ["types.InterfaceSVGLocatable#1"],
      "An unrendered or stale-cached element still reports its actual bounding box."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGLocatable
