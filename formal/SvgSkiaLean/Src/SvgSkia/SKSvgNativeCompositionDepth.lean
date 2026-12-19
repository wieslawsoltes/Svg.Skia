import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.NativeComposition.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgNativeCompositionDepth

/-- `TryCreateNativeCompositionFrame`: one layer per animated child index (hidden when the
    root node is missing); any out-of-range index aborts the frame. -/
def buildLayers {L : Type} (childCount : Nat) (idx : List Int) (resolve : Int → Option L) :
    Option (List (Int × Option L)) :=
  if idx.all (fun i => decide (0 ≤ i) && decide (i < childCount)) then some (idx.map fun i => (i, resolve i)) else none

theorem build_layers_spec {L : Type} (n : Nat) (idx : List Int) (resolve : Int → Option L)
    (ls : List (Int × Option L)) (h : buildLayers n idx resolve = some ls) :
    ls.length = idx.length ∧ ∀ i ∈ idx, 0 ≤ i ∧ i < n := by
  unfold buildLayers at h
  split at h
  · rename_i hall
    simp only [Option.some.injEq] at h
    subst h
    refine ⟨by simp, ?_⟩
    intro i hi
    have := List.all_eq_true.1 hall i hi
    simpa using this
  · simp at h

/-- `SortedSet` accumulation: add an index once. -/
def addIndex (acc : List Int) (i : Int) : List Int := if i ∈ acc then acc else acc ++ [i]

def addAll (acc : List Int) : List Int → List Int
  | [] => acc
  | i :: r => addAll (addIndex acc i) r

theorem add_all_nodup (acc l : List Int) (h : acc.Nodup) : (addAll acc l).Nodup := by
  induction l generalizing acc with
  | nil => exact h
  | cons i r ih =>
    apply ih
    unfold addIndex
    split
    · exact h
    · rename_i hi
      rw [List.nodup_append]
      refine ⟨h, by simp, ?_⟩
      intro a ha b hb
      simp at hb; subst hb
      intro hab; subst hab; exact hi ha

/-- `TryGetRenderableNativeCompositionAnimatedChildIndexes` (uncached path). -/
def renderableIndexes (preOk sceneOk : Bool) (perKey : List (Option (List Int))) : Option (List Int) :=
  if preOk && sceneOk then
    match perKey.mapM id with
    | some lists =>
      let r := addAll [] lists.flatten
      if r = [] then none else some r
    | none => none
  else none

theorem renderable_indexes_spec (p s : Bool) (perKey : List (Option (List Int))) (l : List Int)
    (h : renderableIndexes p s perKey = some l) : p = true ∧ s = true ∧ l ≠ [] ∧ l.Nodup := by
  unfold renderableIndexes at h
  cases p <;> cases s <;> simp only [Bool.and_self, Bool.and_false, Bool.false_and, Bool.false_eq_true, ↓reduceIte, reduceCtorEq] at h
  revert h
  split
  · intro h
    split at h
    · exact absurd h (by simp)
    · rename_i hne
      simp only [Option.some.injEq] at h
      subst h
      exact ⟨rfl, rfl, hne, add_all_nodup _ _ List.nodup_nil⟩
  · intro h; exact absurd h (by simp)

/-- `TryAddRenderableNativeCompositionAnimatedChildIndexes`: `none` when the key has no nodes,
    otherwise `(found, added)`. -/
def addRenderable {N : Type} (nodes : List N) (renderableRoot : N → Option Int) : Option (Bool × List Int) :=
  if nodes = [] then none else
    let added := nodes.filterMap renderableRoot
    some (!added.isEmpty, added)

theorem add_renderable_spec {N : Type} (nodes : List N) (root : N → Option Int) (found : Bool) (added : List Int)
    (h : addRenderable nodes root = some (found, added)) :
    nodes ≠ [] ∧ added = nodes.filterMap root ∧ (found = true ↔ added ≠ []) := by
  unfold addRenderable at h
  split at h
  · simp at h
  · rename_i hn
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    refine ⟨hn, rfl, ?_⟩
    cases nodes.filterMap root <;> simp

/-- `TryGetRetainedSceneForDocument`: the retained scene for the same document, else a compile. -/
def sceneFor {S : Type} (retainedSameDoc : Option S) (compiled : Option S) : Option S := retainedSameDoc.or compiled

theorem scene_for_spec {S : Type} (r c : Option S) :
    (r.isSome → sceneFor r c = r) ∧ (r = none → sceneFor r c = c) := by
  cases r <;> simp [sceneFor]

structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat

def offset (x : Rect) (dx dy : Rat) : Rect := ⟨x.l + dx, x.t + dy, x.r + dx, x.b + dy⟩

def positive (x : Rect) : Bool := decide (x.r - x.l > 0) && decide (x.b - x.t > 0)

/-- `CanRenderNativeCompositionRoot`. -/
def canRenderRoot (renderable : Bool) (bounds : Rect) (translation : Option (Rat × Rat)) : Bool :=
  renderable && positive (match translation with | some (dx, dy) => offset bounds (-dx) (-dy) | none => bounds)

/-- Removing the native translation never changes whether the root renders. -/
theorem can_render_translation_invariant (r : Bool) (x : Rect) (t : Option (Rat × Rat)) :
    canRenderRoot r x t = canRenderRoot r x none := by
  cases t with
  | none => rfl
  | some p =>
    obtain ⟨dx, dy⟩ := p
    have h1 : x.r + -dx - (x.l + -dx) = x.r - x.l := by grind
    have h2 : x.b + -dy - (x.t + -dy) = x.b - x.t := by grind
    simp [canRenderRoot, positive, offset, h1, h2]

/-- `GetNativeCompositionDocumentChildIndex`: parse the first address segment. -/
def childIndex (address : Option (List Char)) (parse : List Char → Option Int) (fallback : Int) : Int :=
  match address with
  | none => fallback
  | some a => (parse (a.takeWhile (fun c => c != '/'))).getD fallback

theorem take_while_seg (seg rest : List Char) (h : '/' ∉ seg) :
    (seg ++ '/' :: rest).takeWhile (fun c => c != '/') = seg := by
  induction seg with
  | nil => simp
  | cons c r ih =>
    have hc : c ≠ '/' := fun e => h (e ▸ List.mem_cons_self)
    have hr : '/' ∉ r := fun e => h (List.mem_cons_of_mem _ e)
    rw [List.cons_append, List.takeWhile_cons_of_pos (by simp [hc]), ih hr]

theorem child_index_spec (seg rest : List Char) (parse : List Char → Option Int) (fb : Int) (h : '/' ∉ seg) :
    childIndex (some (seg ++ '/' :: rest)) parse fb = (parse seg).getD fb ∧ childIndex none parse fb = fb := by
  simp [childIndex, take_while_seg seg rest h]

structure Matrix where
  sx : Rat
  kx : Rat
  tx : Rat
  ky : Rat
  sy : Rat
  ty : Rat
  p0 : Rat
  p1 : Rat
  p2 : Rat

/-- `TryGetNativeCompositionTranslation`: a pure, non-zero translation. -/
def translation (m : Matrix) : Option (Rat × Rat) :=
  if m.sx = 1 ∧ m.sy = 1 ∧ m.kx = 0 ∧ m.ky = 0 ∧ m.p0 = 0 ∧ m.p1 = 0 ∧ m.p2 = 1 ∧ ¬(m.tx = 0 ∧ m.ty = 0)
  then some (m.tx, m.ty) else none

theorem translation_spec (m : Matrix) (dx dy : Rat) :
    translation m = some (dx, dy) ↔
      m = ⟨1, 0, dx, 0, 1, dy, 0, 0, 1⟩ ∧ ¬(dx = 0 ∧ dy = 0) := by
  unfold translation
  constructor
  · intro h
    split at h
    · rename_i hc
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl⟩ := h
      obtain ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩ := hc
      cases m; simp_all
    · simp at h
  · rintro ⟨rfl, h⟩
    simp [h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.NativeComposition"
  let f := "src/Svg.Skia/SKSvg.NativeComposition.cs"
  [ ⟨``build_layers_spec, .impl, s, f, "L60-L92", [], "A native frame has one layer per animated child, all in range."⟩,
    ⟨``renderable_indexes_spec, .impl, s, f, "L120-L171", [], "Renderable child indexes need every precondition and are non-empty and duplicate-free."⟩,
    ⟨``add_all_nodup, .impl, s, f, "L120-L171", [], "Index accumulation never duplicates a child index."⟩,
    ⟨``add_renderable_spec, .impl, s, f, "L234-L259", [], "A target key contributes exactly when one of its nodes has a renderable root."⟩,
    ⟨``scene_for_spec, .impl, s, f, "L261-L280", [], "The retained scene is reused for the same document; otherwise it is compiled."⟩,
    ⟨``can_render_translation_invariant, .impl, s, f, "L422-L436", [], "Removing the native translation never changes the renderability decision."⟩,
    ⟨``child_index_spec, .impl, s, f, "L460-L477", [], "The document child index is the first address segment, else the fallback."⟩,
    ⟨``translation_spec, .impl, s, f, "L505-L524", [], "Native translation applies exactly to pure non-zero translations."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgNativeCompositionDepth
