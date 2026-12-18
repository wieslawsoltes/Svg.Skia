import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — primitive subregions

  SVG 1.1 §15.7.3: `x`, `y`, `width`, `height` of a primitive default to the union of the subregions
  of the referenced nodes; when an input is a standard input (`SourceGraphic`, …) or there is no
  input, the default is the filter region. Each axis falls back independently. The model works on
  finite regions (`Rat` edges); non-finite edges are handled in `SvgSceneFilterContextRegion`.

  Methods: `GetFilterPrimitiveRegion` (three overloads), `GetDefaultFilterPrimitiveSubregion`,
  `GetFilterResultRegion`, `NormalizeFilterPrimitiveRegion`, `AreSameRegion`, `IsStandardInput`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextSubregion

structure RR where
  l : Rat
  t : Rat
  r : Rat
  b : Rat
  deriving DecidableEq, Repr

def RR.empty : RR := ⟨0, 0, 0, 0⟩

/-- `IsUsableRegion` on finite regions. -/
def usable (x : RR) : Bool := decide (x.l < x.r) && decide (x.t < x.b)

/-- `SKRect.Union`. -/
def union (a b : RR) : RR :=
  ⟨if a.l ≤ b.l then a.l else b.l, if a.t ≤ b.t then a.t else b.t,
   if a.r ≤ b.r then b.r else a.r, if a.b ≤ b.b then b.b else a.b⟩

def contains (a b : RR) : Prop := a.l ≤ b.l ∧ a.t ≤ b.t ∧ b.r ≤ a.r ∧ b.b ≤ a.b

/-- An input result: a standard input or a primitive result with its recorded region. -/
inductive In
  | std
  | node (region : RR)
  deriving DecidableEq, Repr

/-- The loop of `GetDefaultFilterPrimitiveSubregion` (`acc` = `hasUnion ? union : none`). -/
def go (fr : RR) : Option RR → List (Option In) → RR
  | acc, [] => acc.getD RR.empty
  | _, none :: _ => fr
  | _, some .std :: _ => fr
  | acc, some (.node r) :: rest =>
    go fr (if usable r then some (match acc with | some u => union u r | none => r) else acc) rest

/-- `GetDefaultFilterPrimitiveSubregion`. -/
def defaultSubregion (fr : RR) (inputs : List (Option In)) : RR :=
  if inputs.isEmpty then fr else go fr none inputs

theorem go_hits_standard (fr : RR) : ∀ (l : List (Option In)) (acc : Option RR),
    (∃ x ∈ l, x = none ∨ x = some .std) → go fr acc l = fr := by
  intro l
  induction l with
  | nil => intro _ h; simp at h
  | cons x rest ih =>
    intro acc h
    rcases x with _ | _ | r
    · rfl
    · rfl
    · simp only [go]
      apply ih
      obtain ⟨y, hy, hy'⟩ := h
      rcases List.mem_cons.mp hy with rfl | hy
      · simp at hy'
      · exact ⟨y, hy, hy'⟩

/-- A missing or standard input anywhere among the inputs makes the default the filter region. -/
theorem standard_input_defaults_to_filter_region (fr : RR) (l : List (Option In))
    (h : ∃ x ∈ l, x = none ∨ x = some .std) : defaultSubregion fr l = fr := by
  unfold defaultSubregion
  split
  · rfl
  · exact go_hits_standard fr l none h

theorem union_contains (a b : RR) : contains (union a b) a ∧ contains (union a b) b := by
  simp only [contains, union]
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ?_, ?_, ?_, ?_⟩ <;> split <;> grind

theorem contains_trans (a b c : RR) (h1 : contains a b) (h2 : contains b c) : contains a c := by
  simp only [contains] at *; grind

theorem contains_refl (a : RR) : contains a a := by simp [contains]

/-- Primitive-result inputs only (no standard input). -/
def nodes (l : List RR) : List (Option In) := l.map fun r => some (.node r)

theorem go_contains (fr : RR) : ∀ (l : List RR) (acc : Option RR),
    (∀ u, acc = some u → contains (go fr acc (nodes l)) u) ∧
    (∀ r ∈ l, usable r = true → contains (go fr acc (nodes l)) r) := by
  intro l
  induction l with
  | nil =>
    intro acc
    refine ⟨fun u hu => ?_, fun _ h => by simp at h⟩
    subst hu; exact contains_refl u
  | cons r0 rest ih =>
    intro acc
    simp only [nodes, List.map_cons, go]
    have key : ∀ u, (if usable r0 = true then some (match acc with | some u => union u r0 | none => r0)
        else acc) = some u → contains (go fr (if usable r0 = true then
          some (match acc with | some u => union u r0 | none => r0) else acc) (nodes rest)) u :=
      fun u hu => (ih _).1 u hu
    refine ⟨fun u hu => ?_, fun r hr hu => ?_⟩
    · subst hu
      by_cases h0 : usable r0 = true
      · have := key (union u r0) (by simp only [h0, ite_true])
        simp only [h0, ite_true] at this ⊢
        exact contains_trans _ _ _ this (union_contains u r0).1
      · simp only [h0] at key ⊢
        exact key u rfl
    · rcases List.mem_cons.mp hr with rfl | hr
      · cases acc with
        | none =>
          have := key r (by simp only [hu, ite_true])
          simp only [hu, ite_true] at this ⊢
          exact this
        | some u =>
          have := key (union u r) (by simp only [hu, ite_true])
          simp only [hu, ite_true] at this ⊢
          exact contains_trans _ _ _ this (union_contains u r).2
      · exact (ih _).2 r hr hu

/-- The default subregion of primitive-result inputs contains every usable input region (the union). -/
theorem default_contains_inputs (fr : RR) (l : List RR) (r : RR) (hr : r ∈ l) (hu : usable r = true) :
    contains (defaultSubregion fr (nodes l)) r := by
  have hne : (nodes l).isEmpty = false := by cases l <;> simp_all [nodes]
  simp only [defaultSubregion, hne]
  exact (go_contains fr l none).2 r hr hu

/-- No input at all: the filter region. Inputs whose regions are all unusable: the empty rect. -/
theorem default_edge_cases (fr : RR) (l : List RR) (h : ∀ r ∈ l, usable r = false) (hne : l ≠ []) :
    defaultSubregion fr [] = fr ∧ defaultSubregion fr (nodes l) = RR.empty := by
  refine ⟨rfl, ?_⟩
  have hne' : (nodes l).isEmpty = false := by cases l <;> simp_all [nodes]
  simp only [defaultSubregion, hne']
  suffices ∀ l : List RR, (∀ r ∈ l, usable r = false) → go fr none (nodes l) = RR.empty from this l h
  intro l
  induction l with
  | nil => intro _; rfl
  | cons r rest ih =>
    intro h
    simp only [nodes, List.map_cons, go, h r List.mem_cons_self]
    exact ih (fun x hx => h x (List.mem_cons_of_mem _ hx))

/-! ## `GetFilterPrimitiveRegion` -/

/-- `IsXValid`/`IsYValid`/`IsWidthValid`/`IsHeightValid`. -/
structure Valid where
  x : Bool
  y : Bool
  w : Bool
  h : Bool

/-- `SKRect.Create(x, y, w, h)` from the per-axis choice between the boundaries and the default. -/
def pick (v : Valid) (bounds dflt : RR) : RR :=
  let x := if v.x then bounds.l else dflt.l
  let y := if v.y then bounds.t else dflt.t
  let w := if v.w then bounds.r - bounds.l else dflt.r - dflt.l
  let h := if v.h then bounds.b - bounds.t else dflt.b - dflt.t
  ⟨x, y, x + w, y + h⟩

/-- `NormalizeFilterPrimitiveRegion`. -/
def normalize (x : RR) : RR := if usable x then x else RR.empty

/-- Overload 1 (one optional input), overload 2 (two inputs), overload 3 (merge input list). -/
def region1 (v : Valid) (bounds fr : RR) (i : Option In) : RR := normalize (pick v bounds (defaultSubregion fr [i]))
def region2 (v : Valid) (bounds fr : RR) (i1 : Option In) (i2 : In) : RR :=
  normalize (pick v bounds (defaultSubregion fr [i1, some i2]))
def regionN (v : Valid) (bounds fr : RR) (is : List In) : RR :=
  normalize (pick v bounds (defaultSubregion fr (is.map some)))

theorem normalize_usable_or_empty (x : RR) : usable (normalize x) = true ∨ normalize x = RR.empty := by
  unfold normalize; split <;> simp_all

/-- Generator primitives (no input): with no declared subregion attribute, the filter region. -/
theorem region1_no_input_is_filter_region (bounds fr : RR) (hfr : usable fr = true) :
    region1 ⟨false, false, false, false⟩ bounds fr none = fr := by
  simp only [region1, defaultSubregion, List.isEmpty_cons, go, pick, normalize]
  obtain ⟨l, t, r, b⟩ := fr
  simp only [ite_false, Bool.false_eq_true]
  have : (⟨l, t, l + (r - l), t + (b - t)⟩ : RR) = ⟨l, t, r, b⟩ := by congr 1 <;> grind
  rw [this, hfr]; rfl

/-- All four attributes valid: the declared boundaries, whatever the input (when usable). -/
theorem region1_declared (bounds fr : RR) (i : Option In) (hb : usable bounds = true) :
    region1 ⟨true, true, true, true⟩ bounds fr i = bounds := by
  obtain ⟨l, t, r, b⟩ := bounds
  simp only [region1, pick, ite_true, normalize]
  have : (⟨l, t, l + (r - l), t + (b - t)⟩ : RR) = ⟨l, t, r, b⟩ := by congr 1 <;> grind
  rw [this, hb]; rfl

/-- Two-input primitives: a standard first input makes the default the filter region. -/
theorem region2_standard_first (v : Valid) (bounds fr : RR) (i2 : In) :
    region2 v bounds fr (some .std) i2 = region1 v bounds fr none := by
  simp [region2, region1, defaultSubregion, go]

/-- Merge: the default subregion is computed from all merge inputs (a standard one wins). -/
theorem region_list_standard_member (v : Valid) (bounds fr : RR) (is : List In) (h : In.std ∈ is) :
    regionN v bounds fr is = normalize (pick v bounds fr) := by
  simp only [regionN]
  rw [standard_input_defaults_to_filter_region fr _ ⟨some .std, by simpa using h, by simp⟩]

/-! ## `GetFilterResultRegion`, `IsStandardInput`, `AreSameRegion` -/

def standardKeys : List String :=
  ["SourceGraphic", "SourceAlpha", "BackgroundImage", "BackgroundAlpha", "FillPaint", "StrokePaint"]

/-- `IsStandardInput` (the key switch). -/
def isStandard (key : Option String) : Bool :=
  match key with
  | some k => standardKeys.contains k
  | none => false

theorem is_standard_iff (k : String) : isStandard (some k) = true ↔ k ∈ standardKeys := by
  simp [isStandard]

theorem is_standard_vectors :
    isStandard (some "SourceGraphic") = true ∧ isStandard (some "StrokePaint") = true ∧
    isStandard (some "blur1") = false ∧ isStandard none = false := by
  decide

/-- `GetFilterResultRegion`: input is `(key, filter id)`. -/
def resultRegion (fr : RR) (regions : List (Nat × RR)) : Option (String × Nat) → RR
  | none => fr
  | some (k, f) => if isStandard (some k) then fr else (regions.lookup f).getD fr

theorem result_region_lookup (fr : RR) (regions : List (Nat × RR)) (k : String) (f : Nat) (r : RR)
    (hk : k ∉ standardKeys) (h : regions.lookup f = some r) : resultRegion fr regions (some (k, f)) = r := by
  have : isStandard (some k) = false := by simpa [isStandard] using hk
  simp [resultRegion, this, h]

theorem result_region_standard (fr : RR) (regions : List (Nat × RR)) (k : String) (f : Nat)
    (hk : k ∈ standardKeys) : resultRegion fr regions (some (k, f)) = fr := by
  have : isStandard (some k) = true := (is_standard_iff k).mpr hk
  simp [resultRegion, this]

/-- `AreSameRegion`: every edge within `0.001`. -/
def near (a b : Rat) : Bool := decide (a - b ≤ 1/1000) && decide (b - a ≤ 1/1000)
def sameRegion (a b : RR) : Bool := near a.l b.l && near a.t b.t && near a.r b.r && near a.b b.b

theorem same_region_refl_symm (a b : RR) : sameRegion a a = true ∧ sameRegion a b = sameRegion b a := by
  simp only [sameRegion, near]
  constructor
  · simp; grind
  · grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``standard_input_defaults_to_filter_region, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L404-L438", ["filters.FilterPrimitiveSubRegion"],
      "A missing or standard input makes the default primitive subregion the filter region."⟩,
    ⟨``default_contains_inputs, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L404-L438", ["filters.FilterPrimitiveSubRegion"],
      "The default subregion is a union containing every usable input subregion."⟩,
    ⟨``default_edge_cases, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L404-L438", ["filters.FilterPrimitiveSubRegion"],
      "No inputs give the filter region; inputs with only unusable regions give the empty rect."⟩,
    ⟨``region1_no_input_is_filter_region, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L362-L373", ["filters.FilterPrimitiveSubRegion"],
      "A generator primitive without subregion attributes covers the filter region."⟩,
    ⟨``region1_declared, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L362-L373", ["filters.FilterPrimitiveSubRegion"],
      "Fully declared subregion attributes are used as the primitive subregion."⟩,
    ⟨``region2_standard_first, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L375-L386", ["filters.FilterPrimitiveSubRegion"],
      "A two-input primitive whose first input is standard defaults to the filter region."⟩,
    ⟨``region_list_standard_member, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L388-L399", ["filters.FilterPrimitiveSubRegion", "element.feMerge"],
      "A merge with a standard input defaults its subregion to the filter region."⟩,
    ⟨``normalize_usable_or_empty, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L447-L450", ["filters.FilterPrimitiveSubRegion"],
      "NormalizeFilterPrimitiveRegion yields a usable region or the empty rect."⟩,
    ⟨``is_standard_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L461-L473", ["filters.CommonAttributes", "attribute.in"],
      "IsStandardInput recognises exactly the six standard input keywords."⟩,
    ⟨``is_standard_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L461-L473", ["attribute.in"],
      "Standard keywords are recognised; result names and a missing key are not."⟩,
    ⟨``result_region_lookup, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L440-L450", ["filters.FilterPrimitiveSubRegion"],
      "GetFilterResultRegion returns the region recorded for a primitive result."⟩,
    ⟨``result_region_standard, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L440-L450", ["filters.FilterPrimitiveSubRegion"],
      "Standard inputs cover the filter region."⟩,
    ⟨``same_region_refl_symm, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L452-L459", [],
      "AreSameRegion is reflexive and symmetric (edge tolerance 0.001)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextSubregion
