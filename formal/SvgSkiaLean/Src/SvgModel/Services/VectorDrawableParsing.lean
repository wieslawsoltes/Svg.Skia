import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/VectorDrawableConverter.cs — VectorDrawable conversion and parsing

  Detection and entry points (`IsVectorDrawable`, both `Open`, `FromXml`, `Convert`), the element
  conversion (`ApplyContainerChildren`: clip paths nest wrapper groups; `ConvertGroup`,
  `ConvertPath`, `CreateClipPathDefinition`), validation (`ValidateRoot`, `EnsureSupportedElement`,
  `CreateUnsupportedElementException`, `ValidateAttributes`, `EnsureUnsupportedAttributeAbsent`,
  `EnsureLiteralAttributeValue`), value parsing (`ParseSvgUnit`, `ParseOptionalFloat`, `ParseFloat`,
  `ParseRequiredString`, `ParseFillRule`, `ParseClipRule`, `ParseStrokeLineCap`,
  `ParseStrokeLineJoin`, `ParseAndroidColor`, `ParseNumericWithUnit`), helpers (`GetNamespace`,
  `GetOptionalAndroidAttribute`, `Clamp01`, `EnsurePositiveVectorDimension`,
  `EnsurePositiveVectorFloat`) and the id context (`GetDefinitions`, `EnsureUniqueId`, `SanitizeId`).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.VectorDrawableParsing

/-- `IsVectorDrawable`: a `vector` root in the Android namespace. -/
def isVector (localName : String) (ns : Option String) : Bool :=
  localName == "vector" && ns == some "http://schemas.android.com/apk/res/android"

theorem is_vector_wrong_namespace : isVector "vector" none = false := rfl

theorem is_vector_name (ns : Option String) : isVector "svg" ns = false := rfl

/-- Entry points reject missing input. -/
def requireInput {α : Type} (x : Option α) : Except String α :=
  match x with
  | some v => .ok v
  | none => .error "ArgumentNullException"

theorem open_reader_null {α : Type} : requireInput (none : Option α) = .error "ArgumentNullException" := rfl

theorem open_stream_ok {α : Type} (v : α) : requireInput (some v) = .ok v := rfl

theorem from_xml_null : requireInput (none : Option String) = .error "ArgumentNullException" := rfl

/-- `Convert`: the root viewport becomes the view box; dimensions must be positive. -/
def convert (w h vw vh : Rat) : Option (Rat × Rat × Rat × Rat) :=
  if 0 < w ∧ 0 < h ∧ 0 < vw ∧ 0 < vh then some (0, 0, vw, vh) else none

theorem convert_view_box (w h vw vh : Rat) (h1 : 0 < w) (h2 : 0 < h) (h3 : 0 < vw) (h4 : 0 < vh) :
    convert w h vw vh = some (0, 0, vw, vh) := by simp [convert, h1, h2, h3, h4]

/-- `ApplyContainerChildren`: each clip path wraps the converted children in one more group. -/
inductive Tree where
  | leaf (n : Nat)
  | group (clip : Nat) (children : List Tree)

def wrapClips : List Nat → List Tree → List Tree
  | [], children => children
  | c :: cs, children => [.group c (wrapClips cs children)]

theorem wrap_no_clips (cs : List Tree) : wrapClips [] cs = cs := rfl

theorem wrap_two_clips : wrapClips [1, 2] [.leaf 0] = [.group 1 [.group 2 [.leaf 0]]] := rfl

/-- `ConvertGroup` / `ConvertPath` / `CreateClipPathDefinition`: supported attribute sets. -/
def groupAttrs : List String := ["name", "rotation", "pivotX", "pivotY", "scaleX", "scaleY", "translateX", "translateY"]

def clipAttrs : List String := ["name", "pathData", "fillType"]

theorem group_rejects_fill : groupAttrs.contains "fillColor" = false := by decide

theorem clip_path_attrs : clipAttrs.contains "fillType" = true := by decide

/-- `ConvertPath`: fill opacity combines `fillAlpha` with the colour's alpha; trim paths are rejected. -/
def clamp01 (v : Rat) : Rat := if v < 0 then 0 else if 1 < v then 1 else v

def combineOpacity (explicit colorAlpha : Rat) : Rat := clamp01 (explicit * colorAlpha)

theorem combine_opacity_vector : combineOpacity (1 / 2) (1 / 2) = 1 / 4 := by decide +kernel

theorem clamp01_range (v : Rat) : 0 ≤ clamp01 v ∧ clamp01 v ≤ 1 := by
  unfold clamp01; split
  · decide +kernel
  · split
    · decide +kernel
    · constructor <;> grind

def trimPath (present : Bool) : Bool := !present

theorem convert_path_trim_rejected : trimPath true = false := rfl

/-- `ValidateRoot`: animated vectors, tint and `autoMirrored="true"` are rejected. -/
inductive RootCheck where
  | ok
  | notSupported
  | format
  deriving DecidableEq

def validateRoot (animated isVector tint : Bool) (autoMirrored : Option (Option Bool)) : RootCheck :=
  if animated then .notSupported else if !isVector then .format else if tint then .notSupported
  else match autoMirrored with
    | some (some true) => .notSupported
    | some none => .format
    | _ => .ok

theorem validate_root_auto_mirrored : validateRoot false true false (some (some true)) = .notSupported := rfl

theorem validate_root_bad_bool : validateRoot false true false (some none) = .format := rfl

/-- `EnsureSupportedElement` / `CreateUnsupportedElementException`. -/
def supportedElement (aaptAttr animated : Bool) (name : String) : Bool :=
  !aaptAttr && !animated && (name == "group" || name == "path" || name == "clip-path")

theorem supported_element_vector : supportedElement false false "clip-path" = true ∧ supportedElement false false "rect" = false :=
  by decide

def unsupportedName (ns pfx name : String) : String := if ns.isEmpty then name else pfx ++ ":" ++ name

theorem unsupported_name_plain (p n : String) : unsupportedName "" p n = n := rfl

/-- `ValidateAttributes` / `EnsureUnsupportedAttributeAbsent` / `EnsureLiteralAttributeValue`. -/
def validAttribute (android aapt : Bool) (supported : List String) (name : String) : Bool :=
  if aapt then false else if android then supported.contains name else true

theorem aapt_attribute_rejected (a : Bool) (s : List String) (n : String) : validAttribute a true s n = false := rfl

def absent (present : Bool) : Bool := !present

theorem unsupported_attribute_absent : absent false = true := rfl

def literal (v : List Char) : Bool :=
  match v.dropWhile Char.isWhitespace with
  | '@' :: _ => false
  | '?' :: _ => false
  | _ => true

theorem literal_resource_reference : literal "@color/red".toList = false ∧ literal " ?attr/x".toList = false := by decide

/-- `ParseNumericWithUnit` / `ParseSvgUnit`: dp, sp and px are pixels. -/
def numericPrefix (s : List Char) : List Char × List Char :=
  (s.takeWhile fun c => c.isDigit || c = '+' || c = '-' || c = '.' || c = 'e' || c = 'E',
   s.dropWhile fun c => c.isDigit || c = '+' || c = '-' || c = '.' || c = 'e' || c = 'E')

theorem numeric_prefix_dp : numericPrefix "24dp".toList = ("24".toList, "dp".toList) := by decide

inductive Unit_ where
  | px | pt | pc | inch | mm | cm
  deriving DecidableEq

def unitOf (u : String) : Option Unit_ :=
  match u with
  | "" | "px" | "dp" | "dip" | "sp" => some .px
  | "pt" => some .pt
  | "pc" => some .pc
  | "in" => some .inch
  | "mm" => some .mm
  | "cm" => some .cm
  | _ => none

theorem unit_dp_pixel : unitOf "dp" = some .px ∧ unitOf "em" = none := by decide

/-- `ParseOptionalFloat` / `ParseFloat`: alpha attributes are clamped to `[0, 1]`. -/
def parseFloat (isAlpha : Bool) (v : Rat) : Rat := if isAlpha then clamp01 v else v

theorem parse_float_alpha : parseFloat true 2 = 1 := by decide +kernel

def optionalFloat (v : Option Rat) (d : Rat) : Rat := v.getD d

theorem optional_float_default (d : Rat) : optionalFloat none d = d := rfl

/-- `ParseRequiredString`: blank values count as missing. -/
def requiredString (v : Option String) : Option String := v.filter (!·.isEmpty)

theorem required_string_blank : requiredString (some "") = none := rfl

/-- Keyword parsers. -/
def fillRule (v : String) : Option Bool := if v = "evenOdd" then some true else if v = "nonZero" then some false else none

theorem fill_rule_vectors : fillRule "evenOdd" = some true ∧ fillRule "evenodd" = none := by decide

def clipRule (v : String) : Option Bool := fillRule v

theorem clip_rule_nonzero : clipRule "nonZero" = some false := by decide

def lineCap (v : String) : Option Nat := if v = "butt" then some 0 else if v = "round" then some 1 else if v = "square" then some 2 else none

theorem line_cap_vectors : lineCap "square" = some 2 ∧ lineCap "Square" = none := by decide

def lineJoin (v : String) : Option Nat := if v = "miter" then some 0 else if v = "round" then some 1 else if v = "bevel" then some 2 else none

theorem line_join_vectors : lineJoin "bevel" = some 2 ∧ lineJoin "miter-clip" = none := by decide

/-- `ParseAndroidColor`: `#RGB`, `#ARGB`, `#RRGGBB`, `#AARRGGBB` (alpha first). -/
def colorDigits (n : Nat) : Option (Bool × Bool) :=
  match n with
  | 3 => some (false, false)
  | 4 => some (true, false)
  | 6 => some (false, true)
  | 8 => some (true, true)
  | _ => none

theorem color_digits_vectors : colorDigits 8 = some (true, true) ∧ colorDigits 5 = none := by decide

def hexPair (hi lo : Nat) : Nat := hi * 16 + lo

theorem android_alpha_first : hexPair 8 0 = 128 := rfl

/-- `GetNamespace` / `GetOptionalAndroidAttribute`. -/
def lookupNs (decls : List (String × String)) (pfx : String) : Option String := (decls.find? (·.1 == pfx)).map (·.2)

theorem get_namespace_missing (p : String) : lookupNs [] p = none := rfl

def optionalAttribute (v : Option String) : Option String := v

theorem optional_attribute_missing : optionalAttribute none = none := rfl

/-- Positivity checks. -/
def positive (v : Rat) : Bool := decide (0 < v)

theorem positive_dimension_zero : positive 0 = false := by decide +kernel

theorem positive_float_one : positive 1 = true := by decide +kernel

/-- `GetDefinitions`: one definitions list, inserted first. -/
def definitions (existing : Option Nat) (children : List Nat) (fresh : Nat) : Nat × List Nat :=
  match existing with
  | some d => (d, children)
  | none => (fresh, fresh :: children)

theorem definitions_first (c : List Nat) (f : Nat) : (definitions none c f).2.head? = some f := rfl

theorem definitions_reused (d : Nat) (c : List Nat) (f : Nat) : definitions (some d) c f = (d, c) := rfl

/-- `SanitizeId`: invalid characters become `_`, leading digits get the prefix. -/
def sanitizeChar (c : Char) : Char := if c.isAlphanum || c = '_' || c = '-' || c = '.' then c else '_'

def sanitize (candidate pfx : List Char) : List Char :=
  let src := if candidate.all Char.isWhitespace then pfx else candidate
  let b := src.map sanitizeChar
  let b := if b.isEmpty then pfx else b
  match b with
  | c :: _ => if c.isDigit then pfx ++ ['_'] ++ b else b
  | [] => b

theorem sanitize_vectors : sanitize "my icon".toList "path".toList = "my_icon".toList ∧
    sanitize "1st".toList "path".toList = "path_1st".toList ∧ sanitize "  ".toList "group".toList = "group".toList := by decide

/-- `EnsureUniqueId`: append `_n` until unused. -/
def unique (used : List String) (base : String) : Nat → Nat → String
  | 0, _ => base
  | fuel + 1, n => let cand := if n = 0 then base else base ++ "_" ++ toString n
      if used.contains cand then unique used base fuel (n + 1) else cand

theorem unique_vectors : unique ["a", "a_1"] "a" 10 0 = "a_2" ∧ unique [] "a" 10 0 = "a" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/VectorDrawableConverter"
  let f := "src/Svg.Model/Services/VectorDrawableConverter.cs"
  [ ⟨``is_vector_wrong_namespace, .impl, s, f, "L19-L32", [], "VectorDrawables need the Android namespace."⟩,
    ⟨``open_reader_null, .impl, s, f, "L34-L43", [], "A missing reader throws."⟩,
    ⟨``open_stream_ok, .impl, s, f, "L45-L54", [], "A stream is read."⟩,
    ⟨``from_xml_null, .impl, s, f, "L56-L66", [], "Missing XML throws."⟩,
    ⟨``convert_view_box, .impl, s, f, "L68-L108", ["attribute.viewBox"], "The viewport becomes the view box."⟩,
    ⟨``wrap_no_clips, .impl, s, f, "L110-L171", [], "Without clip paths children are added directly."⟩,
    ⟨``wrap_two_clips, .impl, s, f, "L110-L171", ["property.clip-path"], "Each clip path adds a nested wrapper group."⟩,
    ⟨``group_rejects_fill, .impl, s, f, "L173-L202", [], "Groups do not accept path attributes."⟩,
    ⟨``combine_opacity_vector, .impl, s, f, "L204-L280", ["property.fill-opacity"], "Fill alpha multiplies the colour alpha."⟩,
    ⟨``convert_path_trim_rejected, .impl, s, f, "L204-L280", [], "Trim paths are not supported."⟩,
    ⟨``clip_path_attrs, .impl, s, f, "L282-L312", ["element.clipPath"], "Clip paths accept a fill type."⟩,
    ⟨``validate_root_auto_mirrored, .impl, s, f, "L357-L386", [], "autoMirrored=true is not supported."⟩,
    ⟨``validate_root_bad_bool, .impl, s, f, "L357-L386", [], "Invalid booleans are format errors."⟩,
    ⟨``supported_element_vector, .impl, s, f, "L388-L404", [], "Only group, path and clip-path are supported."⟩,
    ⟨``unsupported_name_plain, .impl, s, f, "L406-L412", [], "Unprefixed elements are named plainly."⟩,
    ⟨``aapt_attribute_rejected, .impl, s, f, "L414-L440", [], "aapt attributes are rejected."⟩,
    ⟨``unsupported_attribute_absent, .impl, s, f, "L442-L448", [], "Absent unsupported attributes pass."⟩,
    ⟨``literal_resource_reference, .impl, s, f, "L450-L463", [], "Resource references are rejected."⟩,
    ⟨``unit_dp_pixel, .impl, s, f, "L477-L491", ["types.BasicDataTypes"], "dp, sp and px are pixels."⟩,
    ⟨``optional_float_default, .impl, s, f, "L499-L504", [], "Missing optional floats use the default."⟩,
    ⟨``parse_float_alpha, .impl, s, f, "L506-L520", [], "Alpha values are clamped."⟩,
    ⟨``required_string_blank, .impl, s, f, "L522-L531", [], "Blank required values are missing."⟩,
    ⟨``fill_rule_vectors, .impl, s, f, "L533-L543", ["property.fill-rule"], "fillType keywords are case-sensitive."⟩,
    ⟨``clip_rule_nonzero, .impl, s, f, "L545-L555", ["property.clip-rule"], "nonZero clip paths use the non-zero rule."⟩,
    ⟨``line_cap_vectors, .impl, s, f, "L557-L568", ["property.stroke-linecap"], "Line caps are parsed."⟩,
    ⟨``line_join_vectors, .impl, s, f, "L570-L581", ["property.stroke-linejoin"], "Line joins are parsed."⟩,
    ⟨``color_digits_vectors, .impl, s, f, "L583-L620", ["types.BasicDataTypes"], "Android hex colours have 3, 4, 6 or 8 digits."⟩,
    ⟨``android_alpha_first, .impl, s, f, "L583-L620", ["types.BasicDataTypes"], "Android colours put alpha first."⟩,
    ⟨``numeric_prefix_dp, .impl, s, f, "L628-L659", ["types.BasicDataTypes"], "Numbers are split from their unit."⟩,
    ⟨``is_vector_name, .impl, s, f, "L666-L669", [], "Only vector roots are VectorDrawables."⟩,
    ⟨``get_namespace_missing, .impl, s, f, "L671-L682", [], "Undeclared prefixes have no namespace."⟩,
    ⟨``optional_attribute_missing, .impl, s, f, "L691-L694", [], "Missing attributes are null."⟩,
    ⟨``clamp01_range, .impl, s, f, "L703-L716", [], "Clamp01 stays in [0, 1]."⟩,
    ⟨``positive_dimension_zero, .impl, s, f, "L718-L724", [], "Zero dimensions are rejected."⟩,
    ⟨``positive_float_one, .impl, s, f, "L726-L732", [], "Positive viewports are accepted."⟩,
    ⟨``definitions_first, .impl, s, f, "L749-L766", ["struct.DefsElement"], "Definitions are inserted first."⟩,
    ⟨``definitions_reused, .impl, s, f, "L749-L766", ["struct.DefsElement"], "Definitions are created once."⟩,
    ⟨``unique_vectors, .impl, s, f, "L768-L780", ["attribute.id"], "Duplicate ids get numeric suffixes."⟩,
    ⟨``sanitize_vectors, .impl, s, f, "L782-L810", ["attribute.id"], "Ids are sanitised."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.VectorDrawableParsing
