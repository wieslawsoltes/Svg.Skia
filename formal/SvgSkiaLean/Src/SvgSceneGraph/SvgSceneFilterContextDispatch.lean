import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `CreateFilterPrimitiveFilter`

  The per-primitive switch. The model keeps what decides the filter graph:
  * `feBlend`/`feComposite` fall back to `in` when `in2` is blank and unresolved;
    `feDisplacementMap` has no such fallback (an unresolved `in2` skips it);
  * skipped primitives (`break` before `_lastResult` is assigned) leave the last result untouched;
  * `feFlood`/`feImage` results are tagged sRGB, `feOffset`/`feTile` inherit their input's colour
    space, every other primitive is tagged with `color-interpolation-filters`;
  * `feGaussianBlur`/`feMorphology` pass their input through when they produce no filter;
  * `feDropShadow` with an explicit, unresolved `in` produces transparent black.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextDispatch

inductive CS
  | srgb
  | linear
  deriving DecidableEq, Repr

inductive Prim
  | blend | colorMatrix | componentTransfer | composite | convolveMatrix | diffuseLighting
  | displacementMap | dropShadow | flood | gaussianBlur | image | merge | morphology | offset
  | specularLighting | tile | turbulence
  deriving DecidableEq, Repr

/-- A resolved input: image filter id and colour space. -/
structure Res where
  filter : Nat
  cs : CS
  deriving DecidableEq, Repr

/-- `in2` after the blank-key fallback. -/
def resolveIn2 (p : Prim) (in1 in2 : Option Res) (in2Blank : Bool) : Option Res :=
  match p with
  | .blend | .composite => if in2.isNone && in2Blank && in1.isSome then in1 else in2
  | _ => in2

/-- Whether the switch arm `break`s before assigning `_lastResult`. -/
def skipped (p : Prim) (in1 in2 : Option Res) (in2Blank mergeOk : Bool) : Bool :=
  match p with
  | .blend | .composite | .displacementMap => (resolveIn2 p in1 in2 in2Blank).isNone
  | .tile => in1.isNone
  | .merge => !mergeOk
  | _ => false

/-- The colour space a produced result is tagged with. -/
def resultSpace (p : Prim) (cif : CS) (in1 : Option Res) : CS :=
  match p with
  | .flood | .image => .srgb
  | .offset | .tile => (in1.map (·.cs)).getD cif
  | _ => cif

/-- `_lastResult` after the primitive: `produced` is the image filter the arm built,
    `transparent` the transparent-black image. -/
def step (p : Prim) (cif : CS) (in1 in2 : Option Res) (in2Blank mergeOk explicitUnresolved : Bool)
    (produced : Option Nat) (transparent : Nat) (last : Option Res) : Option Res :=
  if skipped p in1 in2 in2Blank mergeOk then last
  else if p = .dropShadow && explicitUnresolved then some ⟨transparent, cif⟩
  else match produced with
    | some f => some ⟨f, resultSpace p cif in1⟩
    | none => if p = .gaussianBlur || p = .morphology then in1 else none

/-- `feBlend`/`feComposite`: a blank, unresolved `in2` reuses `in`. -/
theorem blank_in2_reuses_in1 (p : Prim) (hp : p = .blend ∨ p = .composite) (a : Res) :
    resolveIn2 p (some a) none true = some a := by
  rcases hp with rfl | rfl <;> rfl

/-- `feDisplacementMap` never reuses `in` for its map, and an explicit `in2` is never replaced. -/
theorem in2_not_replaced (p : Prim) (in1 : Option Res) (b : Res) (blank : Bool) :
    resolveIn2 .displacementMap in1 none blank = none ∧ resolveIn2 p in1 (some b) blank = some b := by
  refine ⟨rfl, ?_⟩
  cases p <;> simp [resolveIn2]

/-- A skipped primitive leaves the last result untouched (the chain continues from it). -/
theorem skipped_keeps_last (p : Prim) (cif : CS) (in1 in2 : Option Res) (b m e : Bool) (pr : Option Nat)
    (t : Nat) (last : Option Res) (h : skipped p in1 in2 b m = true) :
    step p cif in1 in2 b m e pr t last = last := by
  simp [step, h]

/-- Generators that paint colour (`feFlood`, `feImage`) produce sRGB results whatever
    `color-interpolation-filters` says; `feOffset`/`feTile` keep their input's space. -/
theorem result_space_rules (cif : CS) (i : Res) (in1 : Option Res) :
    resultSpace .flood cif in1 = .srgb ∧ resultSpace .image cif in1 = .srgb ∧
    resultSpace .offset cif (some i) = i.cs ∧ resultSpace .tile cif (some i) = i.cs ∧
    resultSpace .gaussianBlur cif in1 = cif := by
  simp [resultSpace]

/-- Every non-skipped, produced primitive result is tagged per `resultSpace`. -/
theorem produced_result_tagged (p : Prim) (cif : CS) (in1 in2 : Option Res) (b m : Bool) (f t : Nat)
    (last : Option Res) (hs : skipped p in1 in2 b m = false) (hd : p ≠ .dropShadow) :
    step p cif in1 in2 b m true (some f) t last = some ⟨f, resultSpace p cif in1⟩ := by
  simp [step, hs, hd]

/-- `feGaussianBlur`/`feMorphology` that produce no filter pass their input through. -/
theorem blur_morphology_pass_through (p : Prim) (hp : p = .gaussianBlur ∨ p = .morphology) (cif : CS)
    (in1 in2 : Option Res) (b m e : Bool) (t : Nat) (last : Option Res) :
    step p cif in1 in2 b m e none t last = in1 := by
  rcases hp with rfl | rfl <;> simp [step, skipped]

/-- Other primitives that produce no filter clear the last result (an error result). -/
theorem other_failure_clears (p : Prim) (cif : CS) (in1 in2 : Option Res) (b m : Bool) (t : Nat)
    (last : Option Res) (hs : skipped p in1 in2 b m = false) (hd : p ≠ .dropShadow)
    (hb : p ≠ .gaussianBlur) (hm : p ≠ .morphology) :
    step p cif in1 in2 b m true none t last = none := by
  simp [step, hs, hd, hb, hm]

/-- `feDropShadow` whose explicit `in` names nothing renders transparent black. -/
theorem drop_shadow_unresolved_transparent (cif : CS) (in2 : Option Res) (b m : Bool)
    (pr : Option Nat) (t : Nat) (last : Option Res) :
    step .dropShadow cif none in2 b m true pr t last = some ⟨t, cif⟩ := by
  simp [step, skipped]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``blank_in2_reuses_in1, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["filters.feBlendElement", "filters.feCompositeElement", "attribute.in2"],
      "feBlend and feComposite reuse the in input when in2 is blank and unresolved."⟩,
    ⟨``in2_not_replaced, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["filters.feDisplacementMapElement", "attribute.in2"],
      "feDisplacementMap has no in2 fallback and an explicit in2 is never replaced."⟩,
    ⟨``skipped_keeps_last, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["filters.FilterPrimitivesOverview"],
      "A primitive whose required input is missing is skipped and keeps the previous result."⟩,
    ⟨``result_space_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["property.color-interpolation-filters", "element.feFlood", "element.feImage"],
      "feFlood/feImage results are sRGB, feOffset/feTile keep the input space, others use color-interpolation-filters."⟩,
    ⟨``produced_result_tagged, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["property.color-interpolation-filters"],
      "A produced primitive filter becomes the last result tagged with its result colour space."⟩,
    ⟨``blur_morphology_pass_through, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["filters.feGaussianBlurElement", "filters.feMorphologyElement"],
      "feGaussianBlur and feMorphology pass their input through when they produce no filter."⟩,
    ⟨``other_failure_clears, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["filters.FilterPrimitivesOverview"],
      "Other primitives that produce no filter clear the last result."⟩,
    ⟨``drop_shadow_unresolved_transparent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L16-L360", ["attribute.in"],
      "feDropShadow with an explicit unresolved in renders transparent black."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextDispatch
