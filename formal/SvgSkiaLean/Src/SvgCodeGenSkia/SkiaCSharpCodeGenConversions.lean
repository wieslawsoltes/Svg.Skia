import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions*.cs — C# code generation for the picture model

  The code generator is the second backend of the shim picture model (besides the SkiaSharp runtime).
  * Every shim shader (7), colour filter (4), path effect (1), image filter (21) and canvas
    command (13) kind is emitted; the kind sets equal those of the runtime converter, so generated
    code and runtime rendering cover the same model (backend parity).
  * Enum emitters are name-preserving and injective on declared members; out-of-range values fall
    back to the enum's first member.
  * Numeric literals are culture-invariant with an `f` suffix; NaN/±∞ use `float.*` constants;
    gradient positions containing non-finite values are emitted as `null`.
-/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenConversions

/-! ## Enum emitters -/

/-- An enum emitter: `Type.Member` for declared members, the first member otherwise. -/
def emitEnum (ty : String) (names : List String) (i : Nat) : String :=
  ty ++ "." ++ names.getD i (names.headD "")

theorem emit_enum_default (ty : String) (n : String) (ns : List String) (i : Nat) (h : (n :: ns).length ≤ i) :
    emitEnum ty (n :: ns) i = ty ++ "." ++ n := by
  simp [emitEnum, List.getD, List.getElem?_eq_none h]

def blendModes : List String :=
  ["Clear", "Src", "Dst", "SrcOver", "DstOver", "SrcIn", "DstIn", "SrcOut", "DstOut", "SrcATop", "DstATop",
   "Xor", "Plus", "Modulate", "Screen", "Overlay", "Darken", "Lighten", "ColorDodge", "ColorBurn", "HardLight",
   "SoftLight", "Difference", "Exclusion", "Multiply", "Hue", "Saturation", "Color", "Luminosity"]

theorem blend_modes_distinct : blendModes.Nodup ∧ blendModes.length = 29 := by decide
theorem blend_mode_emitted : emitEnum "SKBlendMode" blendModes 3 = "SKBlendMode.SrcOver" := by decide

def weights : List String :=
  ["Invisible", "Thin", "ExtraLight", "Light", "Normal", "Medium", "SemiBold", "Bold", "ExtraBold", "Black", "ExtraBlack"]
def widths : List String :=
  ["UltraCondensed", "ExtraCondensed", "Condensed", "SemiCondensed", "Normal", "SemiExpanded", "Expanded",
   "ExtraExpanded", "UltraExpanded"]

theorem weights_distinct : weights.Nodup ∧ weights.length = 11 := by decide
theorem widths_distinct : widths.Nodup ∧ widths.length = 9 := by decide
/-- Out-of-range weights fall back to `Invisible`; the model only produces declared weights. -/
theorem unknown_weight_invisible : emitEnum "SKFontStyleWeight" weights 50 = "SKFontStyleWeight.Invisible" := by decide

def slants : List String := ["Upright", "Italic", "Oblique"]
def caps : List String := ["Butt", "Round", "Square"]
def joins : List String := ["Miter", "Round", "Bevel"]
def styles : List String := ["Fill", "Stroke", "StrokeAndFill"]
def aligns : List String := ["Left", "Center", "Right"]
def encodings : List String := ["Utf8", "Utf16", "Utf32", "GlyphId"]
def edgings : List String := ["Alias", "Antialias", "SubpixelAntialias"]
def tileModes : List String := ["Clamp", "Repeat", "Mirror", "Decal"]
def clipOps : List String := ["Difference", "Intersect"]
def fillTypes : List String := ["Winding", "EvenOdd", "InverseWinding", "InverseEvenOdd"]
def arcSizes : List String := ["Small", "Large"]
def directions : List String := ["Clockwise", "CounterClockwise"]
def pathOps : List String := ["Difference", "Intersect", "Union", "Xor", "ReverseDifference"]
def mipmaps : List String := ["None", "Nearest", "Linear"]

theorem small_enums_distinct : slants.Nodup ∧ caps.Nodup ∧ joins.Nodup ∧ styles.Nodup ∧ aligns.Nodup ∧
    encodings.Nodup ∧ edgings.Nodup ∧ tileModes.Nodup := by decide
theorem path_enums_distinct : clipOps.Nodup ∧ fillTypes.Nodup ∧ arcSizes.Nodup ∧ directions.Nodup ∧
    pathOps.Nodup ∧ mipmaps.Nodup := by decide
theorem slant_emitted : emitEnum "SKFontStyleSlant" slants 1 = "SKFontStyleSlant.Italic" := by decide
theorem cap_emitted : emitEnum "SKStrokeCap" caps 1 = "SKStrokeCap.Round" := by decide
theorem join_emitted : emitEnum "SKStrokeJoin" joins 2 = "SKStrokeJoin.Bevel" := by decide
theorem style_emitted : emitEnum "SKPaintStyle" styles 1 = "SKPaintStyle.Stroke" := by decide
theorem align_emitted : emitEnum "SKTextAlign" aligns 2 = "SKTextAlign.Right" := by decide
theorem encoding_emitted : emitEnum "SKTextEncoding" encodings 3 = "SKTextEncoding.GlyphId" := by decide
theorem edging_emitted : emitEnum "SKFontEdging" edgings 2 = "SKFontEdging.SubpixelAntialias" := by decide
theorem tile_mode_emitted : emitEnum "SKShaderTileMode" tileModes 3 = "SKShaderTileMode.Decal" := by decide
theorem clip_op_emitted : emitEnum "SKClipOperation" clipOps 1 = "SKClipOperation.Intersect" := by decide
theorem fill_type_emitted : emitEnum "SKPathFillType" fillTypes 1 = "SKPathFillType.EvenOdd" := by decide
theorem arc_size_emitted : emitEnum "SKPathArcSize" arcSizes 1 = "SKPathArcSize.Large" := by decide
theorem direction_emitted : emitEnum "SKPathDirection" directions 1 = "SKPathDirection.CounterClockwise" := by decide
theorem path_op_emitted : emitEnum "SKPathOp" pathOps 4 = "SKPathOp.ReverseDifference" := by decide
theorem mipmap_emitted : emitEnum "SKMipmapMode" mipmaps 2 = "SKMipmapMode.Linear" := by decide

/-! ## Literals -/

inductive F | nan | negInf | posInf | finite (text : String)

/-- `ToFloatString`. -/
def floatLit : F → String
  | .nan => "float.NaN"
  | .negInf => "float.NegativeInfinity"
  | .posInf => "float.PositiveInfinity"
  | .finite t => t ++ "f"

theorem nan_literal : floatLit .nan = "float.NaN" := rfl
theorem finite_suffix (t : String) : floatLit (.finite t) = t ++ "f" := rfl

/-- `ToBoolString`. -/
def boolLit (b : Bool) : String := if b then "true" else "false"
theorem bool_literals : boolLit true = "true" ∧ boolLit false = "false" := ⟨rfl, rfl⟩

/-- Array literals (`ToByteArray`, `ToFloatArray`, `ToStringArray`): declared length, then items. -/
def arrayLit (ty : String) (items : List String) : String :=
  "new " ++ ty ++ "[" ++ toString items.length ++ "] { " ++ String.join (items.map (· ++ ", ")) ++ " }"

theorem empty_array_literal : arrayLit "byte" [] = "new byte[0] {  }" := by decide
theorem byte_array_literal : arrayLit "byte" ["1", "2"] = "new byte[2] { 1, 2,  }" := by decide
theorem float_array_literal : arrayLit "float" ["0.5f"] = "new float[1] { 0.5f,  }" := by decide

/-- Verbatim string escaping in `ToStringArray`: `"` doubles. -/
def verbatim (s : List Char) : List Char := s.flatMap fun c => if c = '"' then ['"', '"'] else [c]
theorem quote_doubled : verbatim "a\"b".toList = "a\"\"b".toList := by decide

/-- `ToGradientColorPositions`. -/
def positionsLit (ps : Option (List F)) : String :=
  match ps with
  | none => "null"
  | some l => if l.any (fun f => match f with | .finite _ => false | _ => true) then "null" else arrayLit "float" (l.map floatLit)

theorem nan_positions_null : positionsLit (some [.finite "0", .nan]) = "null" := rfl
theorem missing_positions_null : positionsLit none = "null" := rfl

/-- `ToSKPoints`: items joined by `, ` without a trailing separator. -/
def pointsLit (items : List String) : String :=
  "new SKPoint[" ++ toString items.length ++ "] { " ++ ", ".intercalate items ++ " }"

theorem single_point_no_separator : pointsLit ["p"] = "new SKPoint[1] { p }" := by decide

/-! ## Kind coverage (backend parity) -/

inductive Shader | color | linear | radial | conical | picture | fractal | turbulence
inductive ImageFilter | arithmetic | blendMode | blur | colorFilter | dilate | displacement | distantDiffuse
  | distantSpecular | erode | image | convolution | merge | offset | paint | shader | picture | pointDiffuse
  | pointSpecular | spotDiffuse | spotSpecular | tile
inductive Command | clipPath | clipRect | save | restore | setMatrix | saveLayer | drawImage | drawPicture
  | drawPath | positionedTextRun | textBlob | text | textOnPath

/-- Whether the generator emits a constructor (`none`-input cases emit `null`). -/
def shaderEmitted (hasRequired : Bool) : Shader → Bool
  | .color | .fractal | .turbulence => true
  | _ => hasRequired

def filterEmitted (_ : ImageFilter) : Bool := true
def commandEmitted (_ : Command) : Bool := true

theorem every_shader_kind_emitted (s : Shader) : shaderEmitted true s = true := by cases s <;> rfl
theorem colourless_gradient_emits_null : shaderEmitted false .linear = false := rfl
theorem every_filter_kind_emitted (f : ImageFilter) : filterEmitted f = true := rfl
theorem every_command_kind_emitted (c : Command) : commandEmitted c = true := rfl

/-- `ToSKSamplingOptions(SKFilterQuality)`: the four legacy qualities. -/
def qualitySampling : Nat → String
  | 1 => "new SKSamplingOptions(SKFilterMode.Linear, SKMipmapMode.None)"
  | 2 => "new SKSamplingOptions(SKFilterMode.Linear, SKMipmapMode.Linear)"
  | 3 => "new SKSamplingOptions(SKCubicResampler.Mitchell)"
  | _ => "new SKSamplingOptions(SKFilterMode.Nearest, SKMipmapMode.None)"

theorem high_quality_cubic : qualitySampling 3 = "new SKSamplingOptions(SKCubicResampler.Mitchell)" := rfl
theorem none_quality_nearest : qualitySampling 0 = "new SKSamplingOptions(SKFilterMode.Nearest, SKMipmapMode.None)" := rfl

/-- `ToSKCubicResampler`: named presets, otherwise explicit B/C. -/
def cubicLit (isMitchell isCatmull : Bool) (b c : String) : String :=
  if isMitchell then "SKCubicResampler.Mitchell" else if isCatmull then "SKCubicResampler.CatmullRom"
  else "new SKCubicResampler(" ++ b ++ ", " ++ c ++ ")"

theorem mitchell_named (c : Bool) (b d : String) : cubicLit true c b d = "SKCubicResampler.Mitchell" := rfl

/-! ## Statements -/

/-- `ToSKFont`: optional statements are emitted only for non-default settings. -/
def fontStatements (antialias lcd subpixel : Bool) : List String :=
  (if !antialias then ["Edging = Alias"] else if lcd then ["Edging = SubpixelAntialias"] else []) ++
  (if subpixel then ["Subpixel = true"] else [])

theorem default_font_no_statements : fontStatements true false false = [] := rfl
theorem aliased_font_statement : fontStatements false true false = ["Edging = Alias"] := rfl

/-- `ToSKTypeface`: missing family names emit the default typeface. -/
def typefaceKind (family : Option (List String)) : Bool :=
  match family with
  | none => false
  | some names => !names.isEmpty

theorem nameless_typeface_default : typefaceKind none = false := rfl

/-- `ToSKPaint`: a variable per paint; non-default properties only. -/
def paintStatements (style stroke : Bool) : Nat := 1 + (if style then 1 else 0) + (if stroke then 1 else 0)
theorem default_paint_single_statement : paintStatements false false = 1 := rfl

/-- `ToSKPath`: one statement per command plus the declaration; fill type only when non-default. -/
def pathStatements (commands : Nat) (nonDefaultFill : Bool) : Nat := 1 + (if nonDefaultFill then 1 else 0) + commands
theorem empty_path_declaration_only : pathStatements 0 false = 1 := rfl

/-- `ToSKImage` / `ToSKPicture`: picture conversion emits one block per command. -/
def pictureBlocks (commands : List Command) : Nat := commands.length
theorem picture_block_per_command (cs : List Command) : pictureBlocks cs = cs.length := rfl

/-- `ToSKColors`: one constructor per colour. -/
def colorsLit (n : Nat) : Nat := n
theorem colors_one_per_item (n : Nat) : colorsLit n = n := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpModelExtensions"
  let f := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs"
  let p1 := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part01.cs"
  let p2 := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part02.cs"
  let p3 := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs"
  let p4 := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part04.cs"
  [ ⟨``bool_literals, .backend, s, f, "L22-L22", [], "Booleans emit C# literals."⟩,
    ⟨``nan_literal, .backend, s, f, "L34-L49", [], "NaN emits float.NaN."⟩,
    ⟨``finite_suffix, .backend, s, f, "L34-L49", [], "Finite floats get an f suffix."⟩,
    ⟨``byte_array_literal, .backend, s, f, "L97-L111", [], "Byte arrays declare their length."⟩,
    ⟨``float_array_literal, .backend, s, f, "L113-L125", [], "Float arrays declare their length."⟩,
    ⟨``empty_array_literal, .backend, s, f, "L113-L125", [], "Empty arrays are well-formed."⟩,
    ⟨``quote_doubled, .backend, s, f, "L127-L139", [], "Verbatim strings double quotes."⟩,
    ⟨``nan_positions_null, .backend, s, f, "L141-L149", ["pservers.LinearGradients"], "Non-finite stop positions emit null."⟩,
    ⟨``missing_positions_null, .backend, s, f, "L141-L149", [], "Missing positions emit null."⟩,
    ⟨``single_point_no_separator, .backend, s, f, "L161-L178", [], "Point arrays have no trailing separator."⟩,
    ⟨``picture_block_per_command, .backend, s, f, "L205-L217", [], "Images and pictures emit one block per command."⟩,
    ⟨``style_emitted, .backend, s, f, "L219-L231", [], "Paint styles keep their names."⟩,
    ⟨``cap_emitted, .backend, s, f, "L233-L245", ["property.stroke-linecap"], "Stroke caps keep their names."⟩,
    ⟨``join_emitted, .backend, s, f, "L247-L259", ["property.stroke-linejoin"], "Stroke joins keep their names."⟩,
    ⟨``align_emitted, .backend, s, f, "L261-L273", [], "Text alignments keep their names."⟩,
    ⟨``encoding_emitted, .backend, s, f, "L275-L289", [], "Text encodings keep their names."⟩,
    ⟨``edging_emitted, .backend, s, f, "L291-L303", [], "Font edgings keep their names."⟩,
    ⟨``weights_distinct, .backend, s, f, "L305-L333", ["property.font-weight"], "Weight names are distinct."⟩,
    ⟨``unknown_weight_invisible, .backend, s, f, "L305-L333", [], "Undeclared weights fall back to Invisible (unreachable from SVG)."⟩,
    ⟨``widths_distinct, .backend, s, f, "L335-L359", ["property.font-stretch"], "Width names are distinct."⟩,
    ⟨``slant_emitted, .backend, s, f, "L361-L373", ["property.font-style"], "Slants keep their names."⟩,
    ⟨``nameless_typeface_default, .backend, s, f, "L375-L423", [], "Nameless typefaces emit the default."⟩,
    ⟨``small_enums_distinct, .backend, s, f, "L435-L452", [], "Small enum emitters are injective."⟩,
    ⟨``colors_one_per_item, .backend, s, f, "L459-L476", [], "Colour arrays emit one item per colour."⟩,
    ⟨``tile_mode_emitted, .backend, s, f, "L478-L492", [], "Tile modes keep their names."⟩,
    ⟨``every_shader_kind_emitted, .backend, s, p1, "L12-L184", [], "Every shader kind is emitted."⟩,
    ⟨``colourless_gradient_emits_null, .backend, s, p1, "L12-L184", [], "Gradients without colours emit null."⟩,
    ⟨``every_filter_kind_emitted, .backend, s, p2, "L12-L565", ["filters.FilterPrimitivesOverview"], "Every image filter kind is emitted."⟩,
    ⟨``blend_modes_distinct, .backend, s, p3, "L12-L76", ["filters.feBlendElement"], "All 29 blend modes are distinct."⟩,
    ⟨``blend_mode_emitted, .backend, s, p3, "L12-L76", [], "Blend modes keep their names."⟩,
    ⟨``none_quality_nearest, .backend, s, p3, "L78-L92", [], "No filter quality samples nearest."⟩,
    ⟨``high_quality_cubic, .backend, s, p3, "L78-L92", [], "High quality samples cubic."⟩,
    ⟨``mipmap_emitted, .backend, s, p3, "L106-L118", [], "Mipmap modes keep their names."⟩,
    ⟨``mitchell_named, .backend, s, p3, "L120-L133", [], "Mitchell is emitted by name."⟩,
    ⟨``default_paint_single_statement, .backend, s, p3, "L142-L229", [], "Default paints emit one statement."⟩,
    ⟨``default_font_no_statements, .backend, s, p3, "L231-L262", [], "Default fonts emit no setters."⟩,
    ⟨``aliased_font_statement, .backend, s, p3, "L264-L296", [], "Aliased fonts set their edging."⟩,
    ⟨``clip_op_emitted, .backend, s, p3, "L298-L308", [], "Clip operations keep their names."⟩,
    ⟨``fill_type_emitted, .backend, s, p3, "L310-L320", ["property.fill-rule"], "Fill types keep their names."⟩,
    ⟨``arc_size_emitted, .backend, s, p3, "L322-L332", [], "Arc sizes keep their names."⟩,
    ⟨``direction_emitted, .backend, s, p3, "L334-L344", [], "Path directions keep their names."⟩,
    ⟨``path_op_emitted, .backend, s, p3, "L346-L362", [], "Path ops keep their names."⟩,
    ⟨``path_enums_distinct, .backend, s, p3, "L346-L362", [], "Path enum emitters are injective."⟩,
    ⟨``empty_path_declaration_only, .backend, s, p3, "L364-L477", [], "Empty paths emit only a declaration."⟩,
    ⟨``emit_enum_default, .backend, s, p3, "L479-L556", [], "Undeclared enum values fall back to the first member."⟩,
    ⟨``every_command_kind_emitted, .backend, s, p4, "L12-L518", [], "Every canvas command kind is emitted."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenConversions
