import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — primitive validation, defaults and subregions

  SVG 1.1 §15:
  * `feConvolveMatrix`: the kernel must have `orderX * orderY` entries and an explicit divisor of
    zero is an error — `CreateConvolveMatrix` returns no filter for either;
  * `feTurbulence`: a negative base frequency is an error — `CreateTurbulence` returns no filter;
    `type` selects turbulence or fractal noise (`SvgTurbulence.Type` defaults to `Turbulence`), and
    the seed is forwarded unrounded to `SKShader.CreatePerlinNoise*`, which truncates it;
  * `feComponentTransfer`: a missing `feFuncX` behaves as `type="identity"` — every channel starts
    from `s_identitySvgFunc*` and the identity table `(byte)i`;
  * each primitive's output is limited to its subregion: every `Create*` call receives
    `cropRect = skFilterPrimitiveRegion`;
  * a primitive in error yields no result (`GetFilterResult` returns `null`); when the filter ends
    without a result `CreateFilterPaint` sets `IsValid = false` and `SvgSceneDocument` sets
    `SuppressSubtreeRendering` (the element is not rendered).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterPrimitiveRules

/-! ## feConvolveMatrix -/

/-- The validation steps of `CreateConvolveMatrix` after the order check: `none` = no filter. -/
def convolveKernel (orderX orderY : Nat) (kernel : List Rat) (divisorAttr : Option Rat) :
    Option (List Rat × Rat) :=
  if orderX * orderY ≠ kernel.length then none else
  match divisorAttr with
  | some 0 => none
  | some d => some (kernel.reverse, d)
  | none =>
    let s := kernel.foldr (· + ·) 0
    some (kernel.reverse, if s = 0 then 1 else s)

/-- A kernel whose length is not `orderX * orderY` puts the primitive in error. -/
theorem kernel_count_mismatch_is_error (ox oy : Nat) (k : List Rat) (d : Option Rat)
    (h : ox * oy ≠ k.length) : convolveKernel ox oy k d = none := by
  simp [convolveKernel, h]

/-- An explicit divisor of zero puts the primitive in error. -/
theorem zero_divisor_is_error (ox oy : Nat) (k : List Rat) : convolveKernel ox oy k (some 0) = none := by
  unfold convolveKernel; split <;> rfl

/-- A well-sized kernel with a non-zero divisor is accepted with that divisor. -/
theorem valid_kernel_accepted (ox oy : Nat) (k : List Rat) (d : Rat) (h : ox * oy = k.length)
    (hd : d ≠ 0) : convolveKernel ox oy k (some d) = some (k.reverse, d) := by
  simp [convolveKernel, h]
  split <;> simp_all

/-! ## feTurbulence -/

inductive TurbulenceType | fractalNoise | turbulence
  deriving DecidableEq, Repr

inductive Noise | fractal | turbulent
  deriving DecidableEq, Repr

structure NoiseShader where
  kind : Noise
  baseX : Rat
  baseY : Rat
  seed : Rat
  deriving DecidableEq, Repr

/-- `CreateTurbulence` (finite inputs, `numOctaves ≥ 0`). -/
def createTurbulence (t : TurbulenceType) (bx by_ seed : Rat) : Option NoiseShader :=
  if bx < 0 ∨ by_ < 0 then none
  else some { kind := (match t with | .fractalNoise => .fractal | .turbulence => .turbulent),
              baseX := bx, baseY := by_, seed := seed }

/-- A negative base frequency puts the primitive in error. -/
theorem negative_base_frequency_is_error (t : TurbulenceType) (bx by_ s : Rat)
    (h : bx < 0 ∨ by_ < 0) : createTurbulence t bx by_ s = none := by
  simp [createTurbulence, h]

/-- `type` selects the noise function: `turbulence` → turbulence, `fractalNoise` → fractal noise. -/
theorem type_selects_noise (bx by_ s : Rat) (hx : 0 ≤ bx) (hy : 0 ≤ by_) :
    (createTurbulence .turbulence bx by_ s).map NoiseShader.kind = some .turbulent ∧
    (createTurbulence .fractalNoise bx by_ s).map NoiseShader.kind = some .fractal := by
  have : ¬ (bx < 0 ∨ by_ < 0) := by grind
  simp [createTurbulence, this]

/-- The seed reaches the noise shader unrounded (Skia's Perlin set-up truncates it); rounding it
    here (e.g. `2.7 → 3`) would break the required truncation. -/
theorem seed_forwarded_unrounded (t : TurbulenceType) (bx by_ s : Rat) (hx : 0 ≤ bx) (hy : 0 ≤ by_) :
    (createTurbulence t bx by_ s).map NoiseShader.seed = some s := by
  have : ¬ (bx < 0 ∨ by_ < 0) := by grind
  simp [createTurbulence, this]

/-! ## feComponentTransfer -/

/-- `CreateComponentTransfer`: a channel's table is the identity table transformed by the given
    function, or by the identity function when no `feFuncX` child is present. -/
def channelTable (f : Option (Nat → Nat)) : List Nat :=
  (List.range 256).map (f.getD id)

/-- A missing transfer function behaves as `type="identity"`. -/
theorem missing_function_is_identity : channelTable none = List.range 256 := by
  simp [channelTable]

/-! ## Subregion and error propagation -/

/-- `cropRect = skFilterPrimitiveRegion`: the primitive's output is its unclipped output masked by
    the subregion (`inRegion`), transparent (`none`) elsewhere. -/
def cropped {P C : Type} (inRegion : P → Bool) (out : P → Option C) (p : P) : Option C :=
  if inRegion p then out p else none

theorem output_limited_to_subregion {P C : Type} (inRegion : P → Bool) (out : P → Option C)
    (p : P) (h : inRegion p = false) : cropped inRegion out p = none := by
  simp [cropped, h]

/-- `CreateFilterPaint` + `SvgSceneDocument`: no final result → the element is not rendered. -/
def elementRendered {F : Type} (lastResult : Option F) : Bool := lastResult.isSome

theorem error_result_not_rendered {F : Type} : elementRendered (none : Option F) = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``kernel_count_mismatch_is_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L309-L320",
      ["filters.feConvolveMatrixElement#4", "attribute.kernelMatrix"],
      "A kernelMatrix whose length is not orderX*orderY yields no filter (primitive in error)."⟩,
    ⟨``zero_divisor_is_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L328-L332",
      ["filters.feConvolveMatrixElement#5", "attribute.divisor"],
      "An explicit divisor of zero yields no filter (primitive in error)."⟩,
    ⟨``valid_kernel_accepted, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L309-L346", ["filters.feConvolveMatrixElement"],
      "A well-sized kernel with a non-zero divisor is used."⟩,
    ⟨``negative_base_frequency_is_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L446-L449",
      ["filters.feTurbulenceElement#1", "attribute.baseFrequency"],
      "A negative baseFrequency yields no filter (primitive in error)."⟩,
    ⟨``type_selects_noise, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L481-L490", ["filters.feTurbulenceElement#3"],
      "feTurbulence type selects the turbulence or fractal noise function."⟩,
    ⟨``seed_forwarded_unrounded, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L457-L490", ["filters.feTurbulenceElement#2"],
      "The seed is forwarded unrounded to the noise shader, which truncates it."⟩,
    ⟨``missing_function_is_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L223-L265",
      ["filters.feComponentTransferElement#1"],
      "A missing feFuncX behaves as type=identity."⟩,
    ⟨``output_limited_to_subregion, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L209-L221",
      ["filters.FilterPrimitiveSubRegion#1", "filters.FilterPrimitiveSubRegion"],
      "Each primitive is created with cropRect = its subregion: no output outside it."⟩,
    ⟨``error_result_not_rendered, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L376-L396",
      ["filters.feConvolveMatrixElement#4", "filters.feConvolveMatrixElement#5",
       "filters.feTurbulenceElement#1", "implnote.ErrorProcessing"],
      "A filter that ends without a result is invalid and the element is not rendered."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterPrimitiveRules
