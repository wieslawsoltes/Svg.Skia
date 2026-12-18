import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — CSS filter lists

  `TryInitializeCssFilterList` chains the steps of a CSS `filter` list: each function step consumes
  the previous output; a `url()` step to a missing filter is skipped; a `url()` step to a filter
  whose nested context is invalid fails the list (element not rendered); an empty chain means
  "valid, no filter". `CreateCssFilterFunction` dispatches on the function name.
  `CreateCssDropShadow` builds `merge(colorize(offset(blur(alpha(input)))), input)`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssList

/-- A list step: a function (by name) or a `url()` reference; `resolved` is
    `ResolveFilterReference(...) is not null`, `nested` the nested context's paint filter
    (`none` when invalid) given the current source. -/
inductive Step
  | fn (name : String)
  | url (resolved : Bool) (nested : Option Nat → Option Nat)

/-- The fold over the steps (`none` = return false). `mkFn` stands for `CreateCssFilterFunction`. -/
def run (mkFn : String → Option Nat → Option Nat) : Option Nat → List Step → Option (Option Nat)
  | cur, [] => some cur
  | cur, .fn n :: rest =>
    match mkFn n cur with
    | none => none
    | some f => run mkFn (some f) rest
  | cur, .url false _ :: rest => run mkFn cur rest
  | cur, .url true nested :: rest =>
    match nested cur with
    | none => none
    | some f => run mkFn (some f) rest

/-- `TryInitializeCssFilterList`: `some hasFilter` on success. -/
def initList (mkFn : String → Option Nat → Option Nat) (steps : List Step) : Option Bool :=
  (run mkFn none steps).map Option.isSome

/-- A `url()` to a filter that does not exist is skipped; the rest of the chain is unaffected. -/
theorem unresolved_url_skipped (mk : String → Option Nat → Option Nat) (cur : Option Nat)
    (n : Option Nat → Option Nat) (rest : List Step) : run mk cur (.url false n :: rest) = run mk cur rest := rfl

/-- A list of only missing references is valid and applies no filter. -/
theorem all_unresolved_no_filter (mk : String → Option Nat → Option Nat) (ns : List (Option Nat → Option Nat)) :
    initList mk (ns.map (Step.url false)) = some false := by
  suffices ∀ ns : List (Option Nat → Option Nat), run mk none (ns.map (Step.url false)) = some none by
    simp [initList, this]
  intro ns
  induction ns with
  | nil => rfl
  | cons n rest ih => simpa [run] using ih

/-- An unknown function or an invalid nested filter fails the whole list. -/
theorem failing_step_fails_list (mk : String → Option Nat → Option Nat) (cur : Option Nat) (name : String)
    (rest : List Step) (h : mk name cur = none) : run mk cur (.fn name :: rest) = none := by
  simp [run, h]

/-- Steps compose left to right: each function consumes the previous output. -/
theorem functions_compose (mk : String → Option Nat → Option Nat) (a b : String) (fa fb : Nat)
    (ha : mk a none = some fa) (hb : mk b (some fa) = some fb) :
    run mk none [.fn a, .fn b] = some (some fb) := by
  simp [run, ha, hb]

/-- `hasFilter` holds exactly when the chain produced a filter. -/
theorem has_filter_iff (mk : String → Option Nat → Option Nat) (steps : List Step) :
    initList mk steps = some true ↔ ∃ f, run mk none steps = some (some f) := by
  simp only [initList, Option.map_eq_some_iff]
  constructor
  · rintro ⟨c, hc, h⟩; cases c <;> simp_all
  · rintro ⟨f, hf⟩; exact ⟨some f, hf, rfl⟩

/-! ## `CreateCssFilterFunction` -/

inductive Fn
  | blur | brightness | contrast | grayscale | hueRotate | invert | opacity | saturate | sepia | dropShadow
  deriving DecidableEq, Repr

def Fn.name : Fn → String
  | .blur => "blur" | .brightness => "brightness" | .contrast => "contrast"
  | .grayscale => "grayscale" | .hueRotate => "hue-rotate" | .invert => "invert"
  | .opacity => "opacity" | .saturate => "saturate" | .sepia => "sepia" | .dropShadow => "drop-shadow"

/-- The `switch (function.Name)`. -/
def fnOf (n : String) : Option Fn :=
  if n = "blur" then some .blur else if n = "brightness" then some .brightness
  else if n = "contrast" then some .contrast else if n = "grayscale" then some .grayscale
  else if n = "hue-rotate" then some .hueRotate else if n = "invert" then some .invert
  else if n = "opacity" then some .opacity else if n = "saturate" then some .saturate
  else if n = "sepia" then some .sepia else if n = "drop-shadow" then some .dropShadow else none

/-- Every CSS filter function name dispatches to its own builder. -/
theorem fn_round_trip (k : Fn) : fnOf k.name = some k := by
  cases k <;> decide

/-- Any other name (the `default` arm) produces no filter. -/
theorem unknown_fn_none (n : String) (h : ∀ k : Fn, n ≠ k.name) : fnOf n = none := by
  have := h .blur; have := h .brightness; have := h .contrast; have := h .grayscale
  have := h .hueRotate; have := h .invert; have := h .opacity; have := h .saturate
  have := h .sepia; have := h .dropShadow
  simp_all [fnOf, Fn.name]

/-! ## `CreateCssDropShadow` -/

inductive G
  | input
  | identity
  | alpha (g : G)
  | blur (sx sy : Rat) (g : G)
  | offset (dx dy : Rat) (g : G)
  | colorize (r g b a : Rat) (x : G)
  | merge (xs : List G)
  deriving Repr

/-- Values are `[dx, dy, sigma]`, colour components are bytes. -/
def dropShadow (dx dy sigma : Rat) (r g b a : Nat) (input : Option G) : G :=
  let shadow := G.colorize (r / 255) (g / 255) (b / 255) (a / 255)
    (.offset dx dy (.blur sigma sigma (.alpha (input.getD .input))))
  .merge [shadow, input.getD .identity]

/-- The shadow is the blurred, offset alpha of the input, painted under the unchanged source. -/
theorem drop_shadow_structure (dx dy s : Rat) (r g b a : Nat) (i : G) :
    dropShadow dx dy s r g b a (some i) =
      .merge [.colorize (r / 255) (g / 255) (b / 255) (a / 255) (.offset dx dy (.blur s s (.alpha i))), i] := rfl

/-- The colorize matrix (`col 3 = channel / 255`, rest 0) maps a pixel to the shadow colour scaled by
    the pixel's alpha (premultiplied shadow colour). -/
def colorizeApply (r g b a : Nat) (px : Rat × Rat × Rat × Rat) : Rat × Rat × Rat × Rat :=
  let α := px.2.2.2
  (0 * px.1 + 0 * px.2.1 + 0 * px.2.2.1 + (r / 255 : Rat) * α + 0,
   0 * px.1 + 0 * px.2.1 + 0 * px.2.2.1 + (g / 255 : Rat) * α + 0,
   0 * px.1 + 0 * px.2.1 + 0 * px.2.2.1 + (b / 255 : Rat) * α + 0,
   0 * px.1 + 0 * px.2.1 + 0 * px.2.2.1 + (a / 255 : Rat) * α + 0)

theorem colorize_ignores_rgb (r g b a : Nat) (x y z α : Rat) :
    colorizeApply r g b a (x, y, z, α) = ((r / 255 : Rat) * α, (g / 255 : Rat) * α, (b / 255 : Rat) * α,
      (a / 255 : Rat) * α) := by
  simp only [colorizeApply, Rat.zero_mul, Rat.zero_add, Rat.add_zero]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``unresolved_url_skipped, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L16-L87", ["property.filter"],
      "A url() step to a missing filter is skipped without affecting the rest of the list."⟩,
    ⟨``all_unresolved_no_filter, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L16-L87", ["property.filter"],
      "A CSS list of only missing references is valid and applies no filter."⟩,
    ⟨``failing_step_fails_list, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L16-L87", ["property.filter"],
      "A step that produces no filter fails the whole CSS filter list."⟩,
    ⟨``functions_compose, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L16-L87", ["property.filter"],
      "CSS filter steps compose left to right."⟩,
    ⟨``has_filter_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L16-L87", ["property.filter"],
      "TryInitializeCssFilterList reports hasFilter exactly when the chain produced a filter."⟩,
    ⟨``fn_round_trip, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L89-L116", [],
      "Each of the ten CSS filter function names dispatches to its own builder."⟩,
    ⟨``unknown_fn_none, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L89-L116", [],
      "Unknown CSS filter function names produce no filter."⟩,
    ⟨``drop_shadow_structure, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L121-L150", ["filters.feOffsetElement", "filters.feGaussianBlurElement", "filters.feMergeElement"],
      "CSS drop-shadow merges the colorized, offset, blurred alpha of the input under the input."⟩,
    ⟨``colorize_ignores_rgb, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L121-L150", [],
      "The drop-shadow colorize matrix paints the shadow colour scaled by the source alpha."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssList
