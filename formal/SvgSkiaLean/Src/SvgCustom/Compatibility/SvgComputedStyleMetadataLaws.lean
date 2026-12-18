import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.cs — property metadata and font validators

  `SvgComputedStyleMetadata.For` maps known property names (case-insensitively) to their metadata;
  unknown properties get non-inherited metadata that accepts any non-blank value and is never
  treated as invalid. Validators for `text-overflow` (`clip`/`ellipsis`/a string),
  `inline-size` (`auto`/length/`calc()`-family), `font-feature-settings` (CSS Fonts 4 §6.12:
  `normal` or comma-separated 4-character printable-ASCII tags with an optional `on`/`off`/integer
  value) and `font-variant-ligatures` (§6.4), and the quote-aware comma splitter.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleMetadataLaws

/-! ## Metadata lookup -/

def knownProperties : List String :=
  ["paint-order", "white-space", "white-space-collapse", "text-wrap-mode", "white-space-trim", "text-overflow",
   "overflow-wrap", "word-break", "line-break", "line-height", "mix-blend-mode"]

structure Meta where
  name : String
  known : Bool
  inherited : Bool
  deriving DecidableEq, Repr

/-- `For` on a lower-cased name. -/
def metaFor (lower : String) (knownMeta : String → Meta) : Meta :=
  if lower ∈ knownProperties then knownMeta lower else ⟨lower, false, false⟩

theorem unknown_property_metadata (n : String) (k : String → Meta) (h : n ∉ knownProperties) :
    metaFor n k = ⟨n, false, false⟩ := by simp [metaFor, h]

theorem known_property_metadata (k : String → Meta) : metaFor "paint-order" k = k "paint-order" := by
  simp [metaFor, knownProperties]

theorem known_properties_distinct : knownProperties.Nodup := by decide

/-- `ShouldIgnoreInvalidDeclaration`: only known properties with a non-`var()`, non-CSS-wide,
    invalid value are ignored. -/
def ignoreInvalid (known hasVar cssWide blank valid : Bool) : Bool := known && !hasVar && !cssWide && (blank || !valid)

theorem unknown_never_ignored (v w b x : Bool) : ignoreInvalid false v w b x = false := rfl

theorem var_never_ignored (k w b x : Bool) : ignoreInvalid k true w b x = false := by cases k <;> rfl

/-! ## Simple validators -/

/-- `IsValidTextOverflow`. -/
def textOverflow (isClipOrEllipsis isQuoted : Bool) : Bool := isClipOrEllipsis || isQuoted

theorem text_overflow_string : textOverflow false true = true := rfl
theorem text_overflow_other_keyword : textOverflow false false = false := rfl

/-- `IsValidInlineSize`. -/
def inlineSize (isAuto isLength isLengthFunction : Bool) : Bool := isAuto || isLength || isLengthFunction

theorem inline_size_calc : inlineSize false false true = true := rfl

/-! ## font-feature-settings -/

def printable (c : Char) : Bool := 0x20 ≤ c.toNat && c.toNat ≤ 0x7E

/-- `IsOpenTypeFeatureTag`. -/
def featureTag (t : List Char) : Bool := t.length == 4 && t.all printable

theorem liga_tag : featureTag "liga".toList = true := by decide
theorem short_tag_rejected : featureTag "lig".toList = false := by decide
theorem control_char_tag_rejected : featureTag ['l', 'i', 'g', '\n'] = false := by decide

inductive Suffix | none | on | off | num (n : Nat) | other
  deriving DecidableEq, Repr

/-- `IsValidFontFeatureSetting` after splitting the tag (quoted tags must close right after 4 chars). -/
def featureSetting (tag : List Char) (quotedOk : Bool) (suffix : Suffix) : Bool :=
  quotedOk && featureTag tag && suffix != .other

theorem feature_without_value : featureSetting "liga".toList true .none = true := by decide
theorem feature_off : featureSetting "kern".toList true .off = true := by decide
theorem feature_bad_value : featureSetting "kern".toList true .other = false := by decide
theorem misquoted_tag_rejected (t : List Char) (s : Suffix) : featureSetting t false s = false := rfl

/-- `IsValidFontFeatureSettings`: `normal`, or a non-empty list of valid settings. -/
def featureSettings (isNormal : Bool) (settings : List Bool) : Bool := isNormal || (!settings.isEmpty && settings.all id)

theorem empty_feature_list_invalid : featureSettings false [] = false := rfl
theorem one_bad_feature_invalid (a b : List Bool) : featureSettings false (a ++ false :: b) = false := by simp [featureSettings]

/-! ## font-variant-ligatures -/

def ligatureKeywords : List String :=
  ["common-ligatures", "no-common-ligatures", "discretionary-ligatures", "no-discretionary-ligatures",
   "historical-ligatures", "no-historical-ligatures", "contextual", "no-contextual"]

def ligatures (isNormalOrNone : Bool) (tokens : List String) : Bool :=
  isNormalOrNone || (!tokens.isEmpty && tokens.all (· ∈ ligatureKeywords))

theorem ligature_keywords_valid : ligatures false ["no-common-ligatures", "contextual"] = true := by decide
theorem unknown_ligature_keyword : ligatures false ["small-caps"] = false := by decide
theorem empty_ligatures_invalid : ligatures false [] = false := rfl

/-! ## Comma lists -/

/-- `SplitCssCommaList`: commas inside quotes do not split; empty parts are dropped. -/
def splitCommas : List Char → Option Char → List Char → List (List Char)
  | [], _, cur => if cur.isEmpty then [] else [cur]
  | c :: cs, some q, cur => splitCommas cs (if c = q then none else some q) (cur ++ [c])
  | c :: cs, none, cur =>
    if c = '\'' ∨ c = '"' then splitCommas cs (some c) (cur ++ [c])
    else if c = ',' then (if cur.isEmpty then [] else [cur]) ++ splitCommas cs none []
    else splitCommas cs none (cur ++ [c])

theorem quoted_comma_kept : (splitCommas "\"a,b\" 1,\"c\"".toList none []).length = 2 := by decide
theorem empty_parts_dropped : (splitCommas ",,a,".toList none []).length = 1 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.cs"
  [ ⟨``unknown_property_metadata, .impl, s, f, "L612-L678", [], "Unknown properties get permissive non-inherited metadata."⟩,
    ⟨``known_property_metadata, .impl, s, f, "L612-L678", [], "Known properties get their own metadata."⟩,
    ⟨``known_properties_distinct, .impl, s, f, "L612-L678", [], "Known property names are distinct."⟩,
    ⟨``unknown_never_ignored, .impl, s, f, "L680-L692", [], "Unknown properties are never dropped as invalid."⟩,
    ⟨``var_never_ignored, .impl, s, f, "L680-L692", [], "Declarations using var() are not dropped."⟩,
    ⟨``text_overflow_string, .impl, s, f, "L699-L707", [], "text-overflow accepts a string."⟩,
    ⟨``text_overflow_other_keyword, .impl, s, f, "L699-L707", [], "text-overflow rejects other keywords."⟩,
    ⟨``inline_size_calc, .impl, s, f, "L709-L714", [], "inline-size accepts calc()."⟩,
    ⟨``empty_feature_list_invalid, .impl, s, f, "L731-L753", [], "An empty font-feature-settings list is invalid."⟩,
    ⟨``one_bad_feature_invalid, .impl, s, f, "L731-L753", [], "One invalid feature invalidates the list."⟩,
    ⟨``feature_without_value, .impl, s, f, "L755-L807", [], "A feature tag without a value is valid."⟩,
    ⟨``feature_off, .impl, s, f, "L755-L807", [], "on/off feature values are valid."⟩,
    ⟨``feature_bad_value, .impl, s, f, "L755-L807", [], "Other feature values are invalid."⟩,
    ⟨``misquoted_tag_rejected, .impl, s, f, "L755-L807", [], "Mis-quoted feature tags are invalid."⟩,
    ⟨``liga_tag, .impl, s, f, "L809-L825", [], "Four printable ASCII characters form a tag."⟩,
    ⟨``short_tag_rejected, .impl, s, f, "L809-L825", [], "Tags must be four characters."⟩,
    ⟨``control_char_tag_rejected, .impl, s, f, "L809-L825", [], "Tags must be printable ASCII."⟩,
    ⟨``ligature_keywords_valid, .impl, s, f, "L827-L858", [], "Ligature keywords combine."⟩,
    ⟨``unknown_ligature_keyword, .impl, s, f, "L827-L858", [], "Unknown ligature keywords are invalid."⟩,
    ⟨``empty_ligatures_invalid, .impl, s, f, "L827-L858", [], "An empty ligature list is invalid."⟩,
    ⟨``quoted_comma_kept, .impl, s, f, "L860-L905", [], "Commas inside quotes do not split."⟩,
    ⟨``empty_parts_dropped, .impl, s, f, "L860-L905", [], "Empty comma-list parts are dropped."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleMetadataLaws
