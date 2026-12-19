import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs — quantified laws (#612)

  The enum mappers emit `<Type>.<Name>` for every defined value and a fixed fallback otherwise;
  the object writers emit an assignment only for properties that differ from the default.
-/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensionsPart03Depth

/-- An enum mapper: defined raw values emit their own name, others the fallback name. -/
def emitEnum (names : List String) (fallback : String) (n : Nat) : String :=
  (names[n]?).getD fallback

theorem emit_enum_spec (names : List String) (fallback : String) (n : Nat) :
    (n < names.length → emitEnum names fallback n = names[n]!) ∧
    (names.length ≤ n → emitEnum names fallback n = fallback) := by
  constructor
  · intro h; simp [emitEnum, h, getElem!_pos]
  · intro h; simp [emitEnum, List.getElem?_eq_none h]

/-- With distinct names, distinct defined values emit distinct code. -/
theorem emit_enum_injective (names : List String) (fallback : String) (h : names.Nodup)
    (n m : Nat) (hn : n < names.length) (hm : m < names.length)
    (he : emitEnum names fallback n = emitEnum names fallback m) : n = m := by
  simp only [emitEnum, List.getElem?_eq_getElem hn, List.getElem?_eq_getElem hm, Option.getD_some] at he
  exact (List.Nodup.getElem_inj h).mp he

def blendNames : List String :=
  ["Clear", "Src", "Dst", "SrcOver", "DstOver", "SrcIn", "DstIn", "SrcOut", "DstOut", "SrcATop",
   "DstATop", "Xor", "Plus", "Modulate", "Screen", "Overlay", "Darken", "Lighten", "ColorDodge",
   "ColorBurn", "HardLight", "SoftLight", "Difference", "Exclusion", "Multiply", "Hue",
   "Saturation", "Color", "Luminosity"].map ("SKBlendMode." ++ ·)

theorem blend_names_nodup : blendNames.Nodup := by decide

/-- `ToSKBlendMode`: all 29 modes emit their own name; anything else emits `SrcOver` (#593). -/
theorem to_sk_blend_mode_spec (n m : Nat) (hn : n < 29) (hm : m < 29)
    (he : emitEnum blendNames "SKBlendMode.SrcOver" n = emitEnum blendNames "SKBlendMode.SrcOver" m) :
    n = m ∧ ∀ k, 29 ≤ k → emitEnum blendNames "SKBlendMode.SrcOver" k = "SKBlendMode.SrcOver" := by
  refine ⟨emit_enum_injective _ _ blend_names_nodup n m hn hm he, fun k hk => ?_⟩
  exact (emit_enum_spec _ _ k).2 (by simp [blendNames]; omega)

def samplingNames : List String :=
  ["new SKSamplingOptions(SKFilterMode.Nearest, SKMipmapMode.None)",
   "new SKSamplingOptions(SKFilterMode.Linear, SKMipmapMode.None)",
   "new SKSamplingOptions(SKFilterMode.Linear, SKMipmapMode.Linear)",
   "new SKSamplingOptions(SKCubicResampler.Mitchell)"]

/-- `ToSKSamplingOptions`: None/Low/Medium/High map to distinct samplers; unknown values sample
    like `None`. -/
theorem to_sk_sampling_spec (k : Nat) :
    (4 ≤ k → emitEnum samplingNames samplingNames[0]! k = samplingNames[0]!) ∧
    (k < 4 → emitEnum samplingNames samplingNames[0]! k = samplingNames[k]!) := by
  constructor
  · intro h; exact (emit_enum_spec _ _ k).2 (by simp [samplingNames]; omega)
  · intro h; exact (emit_enum_spec _ _ k).1 (by simp [samplingNames]; omega)

/-- `ToSKMipmapMode`, `ToSKPathDirection`, `ToSKPathOp`: defined values emit their own name and
    unknown values fall back to the first (default) member. -/
def mipmapNames : List String := ["SKMipmapMode.None", "SKMipmapMode.Nearest", "SKMipmapMode.Linear"]
def directionNames : List String := ["SKPathDirection.Clockwise", "SKPathDirection.CounterClockwise"]
def pathOpNames : List String :=
  ["SKPathOp.Difference", "SKPathOp.Intersect", "SKPathOp.Union", "SKPathOp.Xor", "SKPathOp.ReverseDifference"]

theorem to_sk_mipmap_spec (k : Nat) :
    emitEnum mipmapNames "SKMipmapMode.None" k = (if k < 3 then mipmapNames[k]! else "SKMipmapMode.None") := by
  split
  · exact (emit_enum_spec _ _ k).1 (by simp [mipmapNames]; omega)
  · exact (emit_enum_spec _ _ k).2 (by simp [mipmapNames]; omega)

theorem to_sk_path_direction_spec (k : Nat) :
    emitEnum directionNames "SKPathDirection.Clockwise" k =
      (if k < 2 then directionNames[k]! else "SKPathDirection.Clockwise") := by
  split
  · exact (emit_enum_spec _ _ k).1 (by simp [directionNames]; omega)
  · exact (emit_enum_spec _ _ k).2 (by simp [directionNames]; omega)

theorem to_sk_path_op_spec (k : Nat) :
    emitEnum pathOpNames "SKPathOp.Difference" k =
      (if k < 5 then pathOpNames[k]! else "SKPathOp.Difference") := by
  split
  · exact (emit_enum_spec _ _ k).1 (by simp [pathOpNames]; omega)
  · exact (emit_enum_spec _ _ k).2 (by simp [pathOpNames]; omega)

/-- `ToSKPaint`: an assignment is written only for a property whose value differs from the
    `new SKPaint()` default; replaying the written assignments over the defaults rebuilds the
    paint. Properties: (default, value). -/
def emitted (props : List (Nat × Nat)) : List (Nat × Nat) := props.filter (fun p => p.2 != p.1)

def replay (props : List (Nat × Nat)) : List Nat :=
  props.map (fun p => if p.2 != p.1 then p.2 else p.1)

theorem to_sk_paint_round_trip (props : List (Nat × Nat)) :
    replay props = props.map (·.2) ∧ ∀ p ∈ emitted props, p.2 ≠ p.1 := by
  constructor
  · simp only [replay]
    apply List.map_congr_left
    intro p _
    by_cases h : p.2 = p.1 <;> simp [h]
  · intro p hp; simp [emitted] at hp; exact hp.2

/-- `ToSKFont` (from a paint): edging is `Alias` without antialiasing, else `SubpixelAntialias`
    with LCD text, else the default `Antialias`. -/
inductive Edging | alias | antialias | subpixel deriving DecidableEq

def edgingOf (antialias lcd : Bool) : Edging :=
  if !antialias then .alias else if lcd then .subpixel else .antialias

theorem to_sk_font_edging (antialias lcd : Bool) :
    (antialias = false → edgingOf antialias lcd = .alias) ∧
    (antialias = true → edgingOf antialias lcd = if lcd then .subpixel else .antialias) := by
  cases antialias <;> cases lcd <;> simp [edgingOf]

/-- `ToSKFont` (from a font): the edging line is written only when it differs from `Antialias`,
    and the typeface block only when a typeface is set. -/
def fontLines (hasTypeface : Bool) (edging : Edging) : Nat :=
  (if hasTypeface then 1 else 0) + (if edging = .antialias then 0 else 1)

theorem to_sk_font_lines (t : Bool) (e : Edging) :
    fontLines t e = 0 ↔ t = false ∧ e = .antialias := by
  cases t <;> cases e <;> simp [fontLines]

/-- `ToSKPath`: the fill type is written only when it is not `Winding`; every command emits one
    call, except a polyline without points. Commands: `some n` = a call, `none` = empty poly. -/
def pathCalls (cmds : List (Option Nat)) : Nat := (cmds.filterMap id).length

theorem to_sk_path_calls (cmds : List (Option Nat)) :
    pathCalls cmds + (cmds.filter (·.isNone)).length = cmds.length := by
  induction cmds with
  | nil => rfl
  | cons c cs ih =>
      cases c <;> simp_all [pathCalls] <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpModelExtensions"
  let f := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs"
  [ ⟨``to_sk_blend_mode_spec, .impl, s, f, "L12-L76", [], "Every blend mode emits its own name, distinct modes distinct code, unknown values SrcOver."⟩,
    ⟨``to_sk_sampling_spec, .impl, s, f, "L78-L92", [], "Filter qualities map to their samplers; unknown values sample like None."⟩,
    ⟨``to_sk_mipmap_spec, .impl, s, f, "L106-L118", [], "Mipmap modes emit their own name; unknown values emit None."⟩,
    ⟨``to_sk_paint_round_trip, .impl, s, f, "L142-L229", [], "Only non-default paint properties are written, and replaying them rebuilds the paint."⟩,
    ⟨``to_sk_font_edging, .impl, s, f, "L231-L262", [], "Font edging follows antialias, then LCD text."⟩,
    ⟨``to_sk_font_lines, .impl, s, f, "L264-L296", [], "Font code writes typeface and edging lines only when they differ from the defaults."⟩,
    ⟨``to_sk_path_direction_spec, .impl, s, f, "L334-L344", [], "Path directions emit their own name; unknown values emit Clockwise."⟩,
    ⟨``to_sk_path_op_spec, .impl, s, f, "L346-L362", [], "Path ops emit their own name; unknown values emit Difference."⟩,
    ⟨``to_sk_path_calls, .impl, s, f, "L364-L477", [], "Each path command emits exactly one call, except empty polylines."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensionsPart03Depth
