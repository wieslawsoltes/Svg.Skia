import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextRegion

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — constructor, `Initialize`, `CreateFilterPaint`

  * The constructor seeds `SourceGraphic`/`SourceAlpha` from an initial source result and runs
    `CreateFilterPaint` only when `Initialize` succeeded.
  * `Initialize` (SVG 1.1 §15.3, §15.7): a CSS `filter` list wins unless an override URI is given;
    an empty list means "no filter"; a missing reference means "no filter"; an unresolvable reference
    or an unusable filter region makes the element not render; the region attributes are taken from
    the first filter of the `xlink:href` chain that declares them (defaults `-10% -10% 120% 120%`,
    `objectBoundingBox`, `userSpaceOnUse`); a chain without primitives renders transparent black;
    primitives whose subregion is unusable are skipped.
  * `CreateFilterPaint`: a paint exists iff the transparent-black mode is on or some primitive
    produced a result; the paint is the last result converted to sRGB.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInitialize

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextRegion

/-! ## Constructor -/

/-- The state the constructor leaves behind (filters are opaque ids). -/
structure CtorState where
  results : List (String × Nat)
  regions : List (Nat × Rect)
  paint : Option Nat

/-- The constructor: `alphaOf` stands for `CreateSourceAlphaFilterResult`, `init` for `Initialize()`
    and `paint` for `CreateFilterPaint()`. -/
def ctor (initial : Option Nat) (initialRegion : Option Rect) (bounds : Rect) (alphaOf : Nat → Rect → Nat)
    (init : Bool) (paint : Option Nat) : CtorState :=
  let seeded : List (String × Nat) × List (Nat × Rect) :=
    match initial with
    | some g =>
      let r := initialRegion.getD bounds
      ([("SourceGraphic", g), ("SourceAlpha", alphaOf g r)], [(g, r)])
    | none => ([], [])
  { results := seeded.1, regions := seeded.2, paint := if init then paint else none }

/-- An initial source graphic is what `SourceGraphic` resolves to; its region defaults to the bounds. -/
theorem ctor_seeds_source_graphic (g : Nat) (ir : Option Rect) (b : Rect) (a : Nat → Rect → Nat)
    (init : Bool) (p : Option Nat) :
    (ctor (some g) ir b a init p).results.lookup "SourceGraphic" = some g ∧
    (ctor (some g) ir b a init p).results.lookup "SourceAlpha" = some (a g (ir.getD b)) ∧
    (ctor (some g) ir b a init p).regions = [(g, ir.getD b)] := by
  simp [ctor, List.lookup]

/-- Without an initial source nothing is seeded; a failed `Initialize` never yields a paint. -/
theorem ctor_unseeded_and_failed_init (ir : Option Rect) (b : Rect) (a : Nat → Rect → Nat) (p : Option Nat) :
    (ctor none ir b a true p).results = [] ∧ (ctor none ir b a false p).paint = none := by
  simp [ctor]

/-! ## Initialize -/

/-- One `filter` element of the `xlink:href` chain: the region attributes it declares itself. -/
structure FilterNode where
  x : Option Len
  y : Option Len
  width : Option Len
  height : Option Len
  filterUnits : Option Units
  primitiveUnits : Option Units
  childCount : Nat

/-- The first declaration along the chain (`firstX?.X ?? default`, …). -/
def resolveRegion (chain : List FilterNode) : FilterAttrs :=
  { x := (chain.findSome? (·.x)).getD (.pct (-10))
    y := (chain.findSome? (·.y)).getD (.pct (-10))
    width := (chain.findSome? (·.width)).getD (.pct 120)
    height := (chain.findSome? (·.height)).getD (.pct 120)
    filterUnits := (chain.findSome? (·.filterUnits)).getD .objectBoundingBox
    primitiveUnits := (chain.findSome? (·.primitiveUnits)).getD .userSpaceOnUse }

/-- How `Initialize` ends: no filter (valid, no paint), invalid (element not rendered), the CSS list's
    own verdict, transparent black over a region, or a primitive graph over a region. -/
inductive Outcome
  | unfiltered
  | invalid
  | css (hasFilter : Bool)
  | transparentBlack (region : Rect)
  | graph (region : Rect) (children : Nat)
  deriving DecidableEq, Repr

structure InitIn where
  overrideUri : Bool
  /-- `TryGetCssFilterSteps`: the parsed step count, `none` when the element has no CSS list. -/
  cssSteps : Option Nat
  /-- `TryInitializeCssFilterList`: `some hasFilter` on success. -/
  cssInit : Option Bool
  legacyRef : Bool
  /-- `GetLinkedFilter`: the resolved chain (empty when unresolvable). -/
  chain : List FilterNode
  rectOf : FilterAttrs → Option Rect

/-- `Initialize`. -/
def initFilter (i : InitIn) : Outcome :=
  match (if i.overrideUri then none else i.cssSteps) with
  | some n =>
    if n = 0 then .unfiltered
    else match i.cssInit with
      | some h => .css h
      | none => .invalid
  | none =>
    if !(i.overrideUri || i.legacyRef) then .unfiltered
    else if i.chain.isEmpty then .invalid
    else match i.rectOf (resolveRegion i.chain) with
      | none => .invalid
      | some r =>
        if !usable r then .invalid
        else match i.chain.find? (fun f => 0 < f.childCount) with
          | none => .transparentBlack r
          | some f => .graph r f.childCount

/-- An empty CSS `filter` list (e.g. `filter: none`) applies no filter and keeps the element visible. -/
theorem empty_css_list_unfiltered (i : InitIn) (h0 : i.overrideUri = false) (h1 : i.cssSteps = some 0) :
    initFilter i = .unfiltered := by
  simp [initFilter, h0, h1]

/-- An element without any filter reference is rendered unfiltered. -/
theorem missing_reference_unfiltered (i : InitIn) (h0 : i.overrideUri = false) (h1 : i.cssSteps = none)
    (h2 : i.legacyRef = false) : initFilter i = .unfiltered := by
  simp [initFilter, h0, h1, h2]

/-- A reference that resolves to no `filter` element disables rendering of the element. -/
theorem unresolved_reference_invalid (i : InitIn) (h0 : i.overrideUri = true) (h1 : i.chain = []) :
    initFilter i = .invalid := by
  simp [initFilter, h0, h1]

/-- The region an outcome renders through, if any. -/
def Outcome.region? : Outcome → Option Rect
  | .transparentBlack r => some r
  | .graph r _ => some r
  | _ => none

/-- Whenever rendering goes through a filter region, that region is usable (finite, positive size). -/
theorem region_usable (i : InitIn) (r : Rect) (h : (initFilter i).region? = some r) : usable r = true := by
  unfold initFilter at h
  split at h
  · split at h
    · simp [Outcome.region?] at h
    · split at h <;> simp [Outcome.region?] at h
  · split at h
    · simp [Outcome.region?] at h
    · split at h
      · simp [Outcome.region?] at h
      · split at h
        · simp [Outcome.region?] at h
        · split at h
          · simp [Outcome.region?] at h
          · rename_i hu
            split at h <;> simp only [Outcome.region?, Option.some.injEq] at h <;> subst h <;> simpa using hu

/-- A chain whose filters have no children renders transparent black over a usable region. -/
theorem childless_chain_transparent_black (i : InitIn) (r : Rect) (h0 : i.overrideUri = true)
    (hne : i.chain ≠ []) (hr : i.rectOf (resolveRegion i.chain) = some r) (hu : usable r = true)
    (hc : ∀ f ∈ i.chain, f.childCount = 0) : initFilter i = .transparentBlack r := by
  have hf : i.chain.find? (fun f => 0 < f.childCount) = none := by
    rw [List.find?_eq_none]; intro f hf; simp [hc f hf]
  have he : i.chain.isEmpty = false := by cases hc' : i.chain <;> simp_all
  simp [initFilter, h0, he, hr, hu, hf]

/-- The filter's own declaration wins over any inherited one along the `xlink:href` chain. -/
theorem own_region_attribute_wins (f : FilterNode) (rest : List FilterNode) (v : Len) (h : f.x = some v) :
    (resolveRegion (f :: rest)).x = v := by
  simp [resolveRegion, List.findSome?, h]

/-- With no declaration on the chain the SVG 1.1 defaults apply. -/
theorem undeclared_region_defaults (chain : List FilterNode)
    (h : ∀ f ∈ chain, f.x = none ∧ f.width = none ∧ f.filterUnits = none ∧ f.primitiveUnits = none) :
    (resolveRegion chain).x = .pct (-10) ∧ (resolveRegion chain).width = .pct 120 ∧
    (resolveRegion chain).filterUnits = .objectBoundingBox ∧
    (resolveRegion chain).primitiveUnits = .userSpaceOnUse := by
  simp only [resolveRegion]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> rw [List.findSome?_eq_none_iff.mpr (fun f hf => by simp [(h f hf)])] <;> rfl

/-- Primitive subregion attribute (`x` shown; `y/width/height` are identical): an absent attribute takes
    the default (`0%` or `100%`) with the valid flag off; a present one is used only when it parses. -/
def primitiveAxis (attr : Option String) (convert : String → Option Len) (dflt : Len) : Option Len × Bool :=
  match attr with
  | none => (some dflt, false)
  | some s => match convert s with
    | some u => (some u, true)
    | none => (none, false)

theorem primitive_axis_valid_iff (attr : Option String) (convert : String → Option Len) (d : Len) :
    (primitiveAxis attr convert d).2 = true ↔ ∃ s u, attr = some s ∧ convert s = some u := by
  unfold primitiveAxis
  split
  · simp
  · split <;> simp_all

/-- Only primitives with a usable subregion are kept. -/
def keptPrimitives {P : Type} (children : List (Option P)) (bounds : P → Option Rect) : List (P × Rect) :=
  children.filterMap fun c => c.bind fun p =>
    (bounds p).bind fun r => if usable r then some (p, r) else none

theorem kept_primitives_usable {P : Type} (cs : List (Option P)) (bounds : P → Option Rect) :
    ∀ x ∈ keptPrimitives cs bounds, usable x.2 = true ∧ bounds x.1 = some x.2 := by
  intro x hx
  simp only [keptPrimitives, List.mem_filterMap, Option.bind_eq_some_iff] at hx
  obtain ⟨_, _, p, _, r, hb, hr⟩ := hx
  split at hr
  · simp only [Option.some.injEq] at hr; subst hr; exact ⟨by assumption, hb⟩
  · simp at hr

/-! ## CreateFilterPaint -/

inductive CS
  | srgb
  | linear
  deriving DecidableEq, Repr

/-- `CreateFilterPaint`: the paint's image filter and the resulting `IsValid`/clip flag.
    `toSrgb` is `ApplyColourInterpolation(_, SRGB)`. -/
def createFilterPaint (transparent : Bool) (transparentImage : Nat) (last : Option (Nat × CS))
    (toSrgb : Nat → Nat) : Option Nat :=
  if transparent then some transparentImage
  else match last with
    | some (f, .srgb) => some f
    | some (f, .linear) => some (toSrgb f)
    | none => none

theorem paint_exists_iff (t : Bool) (ti : Nat) (last : Option (Nat × CS)) (c : Nat → Nat) :
    (createFilterPaint t ti last c).isSome = true ↔ t = true ∨ last.isSome = true := by
  unfold createFilterPaint
  cases t <;> rcases last with _ | ⟨f, _ | _⟩ <;> simp

/-- A linearRGB last result is converted back to sRGB; an sRGB one is passed through unchanged. -/
theorem paint_converted_to_srgb (ti f : Nat) (c : Nat → Nat) :
    createFilterPaint false ti (some (f, .linear)) c = some (c f) ∧
    createFilterPaint false ti (some (f, .srgb)) c = some f := by
  simp [createFilterPaint]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``ctor_seeds_source_graphic, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L120-L159", ["filters.CommonAttributes", "attribute.in"],
      "An initial source result seeds SourceGraphic and SourceAlpha; its region defaults to the bounds."⟩,
    ⟨``ctor_unseeded_and_failed_init, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L120-L159", [],
      "Nothing is seeded without an initial source and a failed Initialize never yields a paint."⟩,
    ⟨``empty_css_list_unfiltered, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["property.filter"],
      "An empty CSS filter list applies no filter."⟩,
    ⟨``missing_reference_unfiltered, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["property.filter"],
      "An element without a filter reference renders unfiltered."⟩,
    ⟨``unresolved_reference_invalid, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["property.filter", "filters.FilterProperty"],
      "A filter reference that resolves to no filter element disables rendering of the element."⟩,
    ⟨``region_usable, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["filters.FilterEffectsRegion"],
      "Initialize only proceeds with a filter region that is finite and of positive size."⟩,
    ⟨``childless_chain_transparent_black, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["filters.FilterElement"],
      "A filter chain without primitives renders transparent black over the filter region."⟩,
    ⟨``own_region_attribute_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["filters.FilterElement", "attribute.xlink:href"],
      "A region attribute declared on the referenced filter wins over the href chain."⟩,
    ⟨``undeclared_region_defaults, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352",
      ["filters.FilterEffectsRegion", "attribute.filterUnits", "attribute.primitiveUnits"],
      "Undeclared region attributes default to -10%/120%, objectBoundingBox and userSpaceOnUse."⟩,
    ⟨``primitive_axis_valid_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["filters.FilterPrimitiveSubRegion"],
      "A primitive subregion attribute is marked valid exactly when it is present and parses."⟩,
    ⟨``kept_primitives_usable, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L161-L352", ["filters.FilterPrimitiveSubRegion"],
      "Only primitives whose computed subregion is usable are added to the graph."⟩,
    ⟨``paint_exists_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L354-L397", ["filters.FilterElement"],
      "CreateFilterPaint yields a paint exactly in transparent-black mode or when a primitive produced a result."⟩,
    ⟨``paint_converted_to_srgb, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L354-L397", ["property.color-interpolation-filters"],
      "The paint's filter is the last result converted to sRGB when it was computed in linearRGB."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInitialize
