import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgAnimationLayersPart01Depth

/-- `PopulateCompilationRootOrder` over the pre-order (children, then mask) key sequence:
    a selected key is appended once; its order is its index. -/
def populate (sel : String → Bool) : List (Option String) → List String → List String
  | [], acc => acc
  | none :: r, acc => populate sel r acc
  | some k :: r, acc => if sel k = true ∧ k ∉ acc then populate sel r (acc ++ [k]) else populate sel r acc

theorem populate_nodup (sel : String → Bool) (l : List (Option String)) (acc : List String)
    (h : acc.Nodup) : (populate sel l acc).Nodup := by
  induction l generalizing acc with
  | nil => exact h
  | cons x r ih =>
    cases x with
    | none => exact ih acc h
    | some k =>
      simp only [populate]
      split
      · rename_i hk
        apply ih
        rw [List.nodup_append]
        refine ⟨h, by simp, ?_⟩
        intro a ha b hb
        simp at hb
        subst hb
        intro hab; subst hab; exact hk.2 ha
      · exact ih acc h

theorem populate_selected (sel : String → Bool) (l : List (Option String)) (acc : List String) :
    ∀ k ∈ populate sel l acc, k ∈ acc ∨ sel k = true := by
  induction l generalizing acc with
  | nil => intro k hk; exact Or.inl hk
  | cons x r ih =>
    cases x with
    | none => exact ih acc
    | some k =>
      intro j hj
      simp only [populate] at hj
      split at hj
      · rename_i hk
        rcases ih _ j hj with h | h
        · rw [List.mem_append] at h
          rcases h with h | h
          · exact Or.inl h
          · simp at h; subst h; exact Or.inr hk.1
        · exact Or.inr h
      · exact ih acc j hj

/-- `GetDepth`: the number of ancestors; a child is one deeper than its parent. -/
def depth {α : Type} (ancestors : List α) : Nat := ancestors.length

theorem depth_child {α : Type} (parent : α) (ancestors : List α) :
    depth (parent :: ancestors) = depth ancestors + 1 := rfl

/-- `IsSameOrDescendantAddress`. -/
def isDesc (blank : List Char → Bool) (cand anc : List Char) : Bool :=
  !blank cand && !blank anc && (cand == anc || (anc ++ ['/']).isPrefixOf cand)

theorem is_desc_trans (blank : List Char → Bool) (a b c : List Char)
    (hcb : isDesc blank c b = true) (hba : isDesc blank b a = true) : isDesc blank c a = true := by
  simp only [isDesc, Bool.and_eq_true, Bool.not_eq_true', Bool.or_eq_true, beq_iff_eq,
    List.isPrefixOf_iff_prefix] at *
  obtain ⟨⟨hc, _⟩, h1⟩ := hcb
  obtain ⟨⟨_, ha⟩, h2⟩ := hba
  refine ⟨⟨hc, ha⟩, ?_⟩
  rcases h1 with rfl | ⟨x, rfl⟩ <;> rcases h2 with rfl | ⟨y, rfl⟩
  · exact Or.inl rfl
  · exact Or.inr ⟨y, rfl⟩
  · exact Or.inr ⟨x, rfl⟩
  · exact Or.inr ⟨y ++ ['/'] ++ x, by simp⟩

/-- A sibling sharing a name prefix (`a/bc` vs `a/b`) is not a descendant. -/
theorem is_desc_sibling (blank : List Char → Bool) (a rest : List Char) (c : Char) (hc : c ≠ '/') :
    isDesc blank (a ++ c :: rest) a = false := by
  simp only [isDesc, Bool.and_eq_false_iff, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
  right
  refine ⟨by simp, ?_⟩
  rw [Bool.eq_false_iff]
  intro h
  rw [List.isPrefixOf_iff_prefix, List.prefix_append_right_inj] at h
  simp only [List.cons_prefix_cons, List.nil_prefix, and_true] at h
  exact hc h.symm

/-- `TryGetAddressKey`: the part before the first `|`. -/
def addressKey (key : List Char) : List Char := key.takeWhile (· ≠ '|')

theorem address_key_spec (key : List Char) :
    '|' ∉ addressKey key ∧ addressKey key <+: key := by
  refine ⟨?_, List.takeWhile_prefix _⟩
  unfold addressKey
  induction key with
  | nil => simp
  | cons c r ih =>
    by_cases hc : c = '|'
    · simp [List.takeWhile, hc]
    · simp only [List.takeWhile, ne_eq, hc, not_false_eq_true, decide_true, List.mem_cons, not_or]
      exact ⟨fun h => hc h.symm, ih⟩

/-- `RecordOverlayNodeModel` records only for non-empty bounds with positive size. -/
def recordsOverlay (isEmpty : Bool) (w h : Rat) : Bool := !(isEmpty || decide (w ≤ 0) || decide (h ≤ 0))

theorem records_overlay_spec (e : Bool) (w h : Rat) :
    recordsOverlay e w h = true ↔ e = false ∧ 0 < w ∧ 0 < h := by
  cases e <;> simp [recordsOverlay] <;> grind

structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat

def hasPositiveArea (x : Rect) : Bool := decide (x.r - x.l > 0) && decide (x.b - x.t > 0)

def rectsIntersect (x y : Rect) : Bool := decide (x.l < y.r) && decide (y.l < x.r) && decide (x.t < y.b) && decide (y.t < x.b)

def canDrawInCull (model cull : Rect) : Bool :=
  !hasPositiveArea model || !hasPositiveArea cull || rectsIntersect model cull

theorem rects_intersect_symm (x y : Rect) : rectsIntersect x y = rectsIntersect y x := by
  simp only [rectsIntersect]
  cases decide (x.l < y.r) <;> cases decide (y.l < x.r) <;> cases decide (x.t < y.b) <;> cases decide (y.t < x.b) <;> rfl

theorem can_draw_symm (m c : Rect) : canDrawInCull m c = canDrawInCull c m := by
  simp only [canDrawInCull, rects_intersect_symm m c]
  cases hasPositiveArea m <;> cases hasPositiveArea c <;> rfl

/-- A positive model that misses a positive cull rect is skipped. -/
theorem can_draw_disjoint (m c : Rect) (hm : hasPositiveArea m = true) (hc : hasPositiveArea c = true)
    (hd : rectsIntersect m c = false) : canDrawInCull m c = false := by
  simp [canDrawInCull, hm, hc, hd]

theorem has_positive_area_spec (x : Rect) : hasPositiveArea x = true ↔ x.l < x.r ∧ x.t < x.b := by
  simp only [hasPositiveArea, Bool.and_eq_true, decide_eq_true_eq]
  constructor <;> rintro ⟨h1, h2⟩ <;> constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.AnimationLayers.Part01"
  let f := "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs"
  [ ⟨``populate_nodup, .impl, s, f, "L132-L155", [], "Each compilation root receives one order slot; orders never collide."⟩,
    ⟨``populate_selected, .impl, s, f, "L132-L155", [], "Only selected compilation roots receive an order."⟩,
    ⟨``depth_child, .impl, s, f, "L157-L166", [], "A node is one level deeper than its parent."⟩,
    ⟨``is_desc_trans, .impl, s, f, "L173-L186", [], "Address descent is transitive."⟩,
    ⟨``is_desc_sibling, .impl, s, f, "L173-L186", [], "A sibling address sharing a name prefix is not a descendant."⟩,
    ⟨``address_key_spec, .impl, s, f, "L188-L199", [], "The address key is the '|'-free prefix of the attribute key."⟩,
    ⟨``records_overlay_spec, .impl, s, f, "L270-L297", [], "Overlays are recorded only for non-empty bounds with positive size."⟩,
    ⟨``can_draw_symm, .impl, s, f, "L452-L457", [], "Cull testing is symmetric in the model and cull rectangles."⟩,
    ⟨``can_draw_disjoint, .impl, s, f, "L452-L457", [], "A positive model that misses a positive cull rect is skipped."⟩,
    ⟨``rects_intersect_symm, .impl, s, f, "L459-L465", [], "Rectangle intersection is symmetric."⟩,
    ⟨``has_positive_area_spec, .impl, s, f, "L467-L470", [], "Positive area means strictly increasing edges on both axes."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgAnimationLayersPart01Depth
