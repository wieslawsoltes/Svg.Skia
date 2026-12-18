import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part01–Part03.cs — C# emitters

  The code generator turns shim enums into C# enum member expressions and shim effects into
  `var` declarations. Laws: each enum emitter is injective and its `default:` arm coincides with
  the first member (so an out-of-range value is emitted as the backend's default, matching
  `SkiaModel`'s runtime mapping); `ToSKSamplingOptions` picks the cubic constructor exactly
  when `UseCubic`; `ToSKPathEffect` declares a variable in every case and emits
  `default(SKPathEffect)` for anything but a dash with intervals.
-/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelEmitters

inductive Channel | r | g | b | a | outOfRange
  deriving DecidableEq, Repr

/-- `ToSKColorChannel` (Part01); `default:` shares the `R` arm. -/
def colorChannel : Channel → String
  | .g => "SKColorChannel.G"
  | .b => "SKColorChannel.B"
  | .a => "SKColorChannel.A"
  | _ => "SKColorChannel.R"

theorem color_channel_injective (x y : Channel) (hx : x ≠ .outOfRange) (hy : y ≠ .outOfRange)
    (h : colorChannel x = colorChannel y) : x = y := by
  cases x <;> cases y <;> simp_all [colorChannel] <;> contradiction

theorem color_channel_default : colorChannel .outOfRange = colorChannel .r := rfl

/-- Two-valued emitters (Part03): `ToSKFilterMode`, `ToSKClipOperation`, `ToSKPathFillType`,
    `ToSKPathArcSize`; `first` is the `default:` arm. -/
def twoValued (first second : String) : Option Bool → String
  | some true => second
  | _ => first

theorem two_valued_injective (f s : String) (hne : f ≠ s) (x y : Bool)
    (h : twoValued f s (some x) = twoValued f s (some y)) : x = y := by
  cases x <;> cases y <;> simp_all [twoValued] <;> exact hne h.symm

theorem two_valued_default (f s : String) : twoValued f s none = f := rfl

/-- The emitted names are pairwise distinct for each two-valued enum. -/
theorem emitted_names_distinct :
    "SKFilterMode.Nearest" ≠ "SKFilterMode.Linear" ∧ "SKClipOperation.Difference" ≠ "SKClipOperation.Intersect" ∧
    "SKPathFillType.Winding" ≠ "SKPathFillType.EvenOdd" ∧ "SKPathArcSize.Small" ≠ "SKPathArcSize.Large" := by
  decide

/-- `ToSKSamplingOptions(SKSamplingOptions)`. -/
inductive Ctor | cubic | filterMipmap
  deriving DecidableEq, Repr

def samplingCtor (useCubic : Bool) : Ctor := if useCubic then .cubic else .filterMipmap

theorem sampling_ctor_iff (u : Bool) : samplingCtor u = .cubic ↔ u = true := by
  cases u <;> simp [samplingCtor]

/-- `ToSKPathEffect` (Part02): what the declared variable is initialised with. -/
inductive Effect | dash (hasIntervals : Bool) | other | null

inductive Init | createDash | defaultValue
  deriving DecidableEq, Repr

def pathEffectInit : Effect → Init
  | .dash true => .createDash
  | _ => .defaultValue

theorem dash_needs_intervals (e : Effect) : pathEffectInit e = .createDash ↔ ∃ h, e = .dash h ∧ h = true := by
  cases e with
  | dash h => cases h <;> simp [pathEffectInit]
  | other => simp [pathEffectInit]
  | null => simp [pathEffectInit]

/-- `ToSKColorFilter` (Part01): blend-mode, colour-matrix, luma and table filters are emitted;
    anything else (including null) is declared as `default(SKColorFilter)`, so the variable
    referenced by later code always exists. -/
inductive ColorFilter | blendMode | colorMatrix | lumaColor | table (hasTables : Bool) | null

def colorFilterEmitsCreate : ColorFilter → Bool
  | .null => false
  | .table h => h
  | _ => true

theorem null_color_filter_default : colorFilterEmitsCreate .null = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpModelExtensions"
  [ ⟨``color_channel_injective, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part01.cs", "L246-L260", ["filters.feDisplacementMapElement"],
      "ToSKColorChannel emits distinct C# names for distinct channels."⟩,
    ⟨``color_channel_default, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part01.cs", "L246-L260", [],
      "Out-of-range channels are emitted as SKColorChannel.R."⟩,
    ⟨``null_color_filter_default, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part01.cs", "L186-L244", [],
      "A null colour filter is declared as default(SKColorFilter)."⟩,
    ⟨``dash_needs_intervals, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part02.cs", "L567-L593", ["property.stroke-dasharray"],
      "ToSKPathEffect emits CreateDash exactly for dash effects with intervals."⟩,
    ⟨``two_valued_injective, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs", "L94-L104", [],
      "Two-valued enum emitters are injective."⟩,
    ⟨``two_valued_default, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs", "L298-L332", [],
      "Two-valued enum emitters fall back to the first member."⟩,
    ⟨``emitted_names_distinct, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs", "L298-L332", ["property.fill-rule"],
      "The emitted member names of each two-valued enum differ."⟩,
    ⟨``sampling_ctor_iff, .backend, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs", "L135-L140", [],
      "ToSKSamplingOptions emits the cubic constructor exactly when UseCubic."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelEmitters
