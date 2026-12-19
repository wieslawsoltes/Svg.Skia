import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneRenderer.cs — quantified laws

  Selection ancestor collection with early exit, and background-content rendering order.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererDepth

/-- A set is closed along a parent chain (nearest ancestor first) when, once an ancestor is in
    the set, all of that ancestor's ancestors are too (the shape every prefix walk leaves). -/
def Closed {N : Type} (s : List N) : List N → Prop
  | [] => True
  | p :: rest => (p ∈ s → ∀ y ∈ rest, y ∈ s) ∧ Closed s rest

/-- The inner loop of the `SelectionRenderContext` constructor: add parents until one is
    already present. -/
def addAncestors {N : Type} [DecidableEq N] (s : List N) : List N → List N
  | [] => s
  | p :: rest => if p ∈ s then s else addAncestors (p :: s) rest

theorem closed_cons_of_not_mem {N : Type} (s : List N) (p : N) (l : List N) (hc : Closed s l) (hp : p ∉ l) :
    Closed (p :: s) l := by
  induction l with
  | nil => trivial
  | cons q qs ih =>
    obtain ⟨h1, h2⟩ := hc
    refine ⟨fun hq y hy => ?_, ih h2 (fun h => hp (List.mem_cons_of_mem q h))⟩
    rcases List.mem_cons.mp hq with hq | hq
    · exact absurd (hq ▸ List.mem_cons_self) hp
    · exact List.mem_cons_of_mem p (h1 hq y hy)

/-- Stopping at the first ancestor already collected loses nothing: for a duplicate-free chain
    and a set closed along it, the result is exactly the set plus the whole chain. -/
theorem add_ancestors_complete {N : Type} [DecidableEq N] (s c : List N) (hn : c.Nodup) (hc : Closed s c) :
    ∀ x, x ∈ addAncestors s c ↔ x ∈ s ∨ x ∈ c := by
  induction c generalizing s with
  | nil => simp [addAncestors]
  | cons p rest ih =>
    intro x
    obtain ⟨h1, h2⟩ := hc
    have hpn : p ∉ rest := (List.nodup_cons.mp hn).1
    simp only [addAncestors]
    split
    · rename_i hp
      constructor
      · exact Or.inl
      · rintro (hx | hx)
        · exact hx
        · rcases List.mem_cons.mp hx with rfl | hx
          · exact hp
          · exact h1 hp x hx
    · rw [ih (p :: s) (List.nodup_cons.mp hn).2 (closed_cons_of_not_mem s p rest h2 hpn) x]
      simp only [List.mem_cons]
      constructor
      · rintro ((h | h) | h)
        · exact Or.inr (Or.inl h)
        · exact Or.inl h
        · exact Or.inr (Or.inr h)
      · rintro (h | h | h)
        · exact Or.inl (Or.inr h)
        · exact Or.inl (Or.inl h)
        · exact Or.inr h

inductive Step | localVisuals | children | phases | nonMarkerChildren
  deriving DecidableEq

/-- `RenderBackgroundNodeContentToCanvas`: the steps performed and the result (`false` once
    the `until` node has been reached). -/
def renderBackgroundContent (paintOrder renderable childrenOk phasesOk nonMarkerOk : Bool) :
    List Step × Bool :=
  if !paintOrder then
    ((if renderable then [Step.localVisuals] else []) ++ [.children], childrenOk)
  else if !phasesOk then ([.phases], false)
  else ([.phases, .nonMarkerChildren], nonMarkerOk)

/-- Without paint-order phases, local visuals are drawn exactly for renderable nodes before the
    children; with phases, children are rendered only if the phases did not stop. -/
theorem render_background_content_order (po r c ph nm : Bool) :
    (po = false → (Step.localVisuals ∈ (renderBackgroundContent po r c ph nm).1 ↔ r = true) ∧
      (renderBackgroundContent po r c ph nm).2 = c) ∧
    (po = true → ph = false → renderBackgroundContent po r c ph nm = ([.phases], false)) ∧
    (po = true → ph = true → (renderBackgroundContent po r c ph nm).2 = nm) := by
  refine ⟨?_, ?_, ?_⟩
  · rintro rfl; cases r <;> simp [renderBackgroundContent]
  · rintro rfl rfl; rfl
  · rintro rfl rfl; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRenderer"
  let f := "src/Svg.SceneGraph/SvgSceneRenderer.cs"
  [ ⟨``add_ancestors_complete, .impl, s, f, "L91-L98", [], "Stopping at an already collected ancestor still collects every ancestor of the selection."⟩,
    ⟨``render_background_content_order, .impl, s, f, "L496-L518", [], "Background content draws local visuals only for renderable nodes and stops after failed phases."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererDepth
