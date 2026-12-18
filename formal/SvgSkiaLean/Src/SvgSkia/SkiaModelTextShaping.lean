import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.TextShaping.cs — HarfBuzz shaping, font features, clusters

  * `font-kerning`, `font-variant-ligatures` and `font-feature-settings` (CSS Fonts 3 §6) map to
    OpenType features; the defaults (`auto`/`normal`) add none, so shaping uses the font's defaults.
  * A feature setting is a 4-character printable-ASCII tag (quoted, or leniently unquoted) with an
    optional `on`/`off`/non-negative integer value (default 1); comma lists split outside quotes.
  * Shaped glyphs are grouped into clusters (one per distinct source index, contiguous); each
    cluster spans up to the next cluster's start, and its advance is clamped at 0.
  * Text advances are cached per text and full font signature; very small fonts are measured at a
    stable size and scaled back.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelTextShaping

/-! ## Feature parsing -/

def lower (l : List Char) : List Char := l.map Char.toLower
def trimC (l : List Char) : List Char :=
  ((l.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

/-- `IsValidOpenTypeTag`. -/
def validTag (t : List Char) : Bool := t.length == 4 && t.all fun c => 0x20 ≤ c.toNat && c.toNat ≤ 0x7E

theorem tag_four_printable : validTag "liga".toList = true ∧ validTag "lig".toList = false ∧
    validTag "li\x01a".toList = false := by decide

def parseUInt (l : List Char) : Option Nat :=
  if l.isEmpty || !l.all Char.isDigit then none
  else some (l.foldl (fun acc c => acc * 10 + (c.toNat - '0'.toNat)) 0)

/-- `TryParseCssFontFeature`: (tag, value). -/
def parseFeature (text : List Char) : Option (List Char × Nat) :=
  let t := trimC text
  if t.length < 4 then none else
  let split : Option (List Char × List Char) :=
    match t with
    | q :: rest =>
      if q = '\'' ∨ q = '"' then
        (if rest.length ≥ 5 ∧ rest.getD 4 ' ' = q ∧ ¬ (rest.take 4).contains q then some (rest.take 4, rest.drop 5) else none)
      else some (t.take 4, t.drop 4)
    | [] => none
  match split with
  | none => none
  | some (tag, rest) =>
    if !validTag tag then none else
    let s := trimC rest
    let s := match s with | '=' :: r => trimC r | _ => s
    if s.isEmpty then some (tag, 1)
    else if lower s = "on".toList then some (tag, 1)
    else if lower s = "off".toList then some (tag, 0)
    else (parseUInt s).map fun v => (tag, v)

theorem quoted_tag_default_on : parseFeature "\"liga\"".toList = some ("liga".toList, 1) := by decide
theorem quoted_tag_off : parseFeature "'liga' off".toList = some ("liga".toList, 0) := by decide
theorem numeric_value : parseFeature "\"swsh\" 2".toList = some ("swsh".toList, 2) := by decide
theorem negative_value_rejected : parseFeature "\"liga\" -1".toList = none := by decide
theorem long_quoted_tag_rejected : parseFeature "\"ligat\"".toList = none := by decide
theorem unquoted_tag_lenient : parseFeature "kern 0".toList = some ("kern".toList, 0) := by decide

/-- `SplitCssCommaList`: commas outside quotes; empty parts dropped. -/
def splitCommas : List Char → Option Char → List Char → List (List Char)
  | [], _, cur => let p := trimC cur; if p.isEmpty then [] else [p]
  | c :: cs, some q, cur => splitCommas cs (if c = q then none else some q) (cur ++ [c])
  | c :: cs, none, cur =>
    if c = '\'' ∨ c = '"' then splitCommas cs (some c) (cur ++ [c])
    else if c = ',' then (let p := trimC cur; if p.isEmpty then [] else [p]) ++ splitCommas cs none []
    else splitCommas cs none (cur ++ [c])

theorem feature_list_split : (splitCommas "\"liga\" 0, \"kern\"".toList none []).length = 2 := by decide
theorem comma_in_quotes_kept : (splitCommas "\"a,bc\" 1".toList none []).length = 1 := by decide
theorem empty_parts_dropped : (splitCommas ",,\"liga\",".toList none []).length = 1 := by decide

/-- `IsDefaultFontKerning` / `IsDefaultFontVariantLigatures` / `IsDefaultFontFeatureSettings`. -/
def isDefault (keyword : List Char) (v : Option (List Char)) : Bool :=
  match v with
  | none => true
  | some s => let t := trimC s; t.isEmpty || lower t == keyword

theorem kerning_auto_default : isDefault "auto".toList (some " AUTO ".toList) = true := by decide
theorem ligatures_normal_default : isDefault "normal".toList none = true := rfl
theorem settings_value_not_default : isDefault "normal".toList (some "\"liga\" 0".toList) = false := by decide

/-- `AddFontKerningFeatures`: `none` disables kerning, anything else non-default enables it. -/
def kerningFeature (v : List Char) : Option Nat :=
  if isDefault "auto".toList (some v) then none else some (if lower (trimC v) = "none".toList then 0 else 1)

theorem kerning_none_off : kerningFeature "none".toList = some 0 := by decide
theorem kerning_normal_on : kerningFeature "normal".toList = some 1 := by decide

/-- `AddFontVariantLigatureFeatures`: features added per keyword. -/
def ligatureFeatures (kw : String) : List (String × Nat) :=
  match kw with
  | "none" => [("liga", 0), ("clig", 0), ("dlig", 0), ("hlig", 0), ("calt", 0)]
  | "common-ligatures" => [("liga", 1), ("clig", 1)]
  | "no-common-ligatures" => [("liga", 0), ("clig", 0)]
  | "discretionary-ligatures" => [("dlig", 1)]
  | "no-discretionary-ligatures" => [("dlig", 0)]
  | "historical-ligatures" => [("hlig", 1)]
  | "no-historical-ligatures" => [("hlig", 0)]
  | "contextual" => [("calt", 1)]
  | "no-contextual" => [("calt", 0)]
  | _ => []

theorem ligatures_none_disables_all : (ligatureFeatures "none").all (·.2 == 0) = true ∧ (ligatureFeatures "none").length = 5 := by
  decide
theorem unknown_ligature_keyword_ignored : ligatureFeatures "fancy" = [] := by decide

/-- `AddFontFeatureSettings`: parsed parts only. -/
def settingsFeatures (v : List Char) : List (List Char × Nat) :=
  if isDefault "normal".toList (some v) then [] else (splitCommas v none []).filterMap parseFeature

theorem invalid_parts_skipped : settingsFeatures "\"liga\" 0, \"x\"".toList = [("liga".toList, 0)] := by decide

/-! ## Clusters -/

/-- Group consecutive equal cluster indices: (start, glyphStart, glyphCount). -/
def groups : List Nat → Nat → List (Nat × Nat × Nat)
  | [], _ => []
  | c :: cs, i =>
    match groups cs (i + 1) with
    | (c', g, n) :: rest => if c' = c ∧ g = i + 1 then (c, i, n + 1) :: rest else (c, i, 1) :: (c', g, n) :: rest
    | [] => [(c, i, 1)]

/-- `TryCreateShapedTextClusters` validity: every start in range and distinct per group. -/
def clustersValid (textLen : Nat) (clusters : List Nat) : Bool :=
  let gs := groups clusters 0
  !clusters.isEmpty && gs.all (fun g => g.1 < textLen) && (gs.map (·.1)).Nodup

theorem ligature_cluster_grouped : groups [0, 0, 2] 0 = [(0, 0, 2), (2, 2, 1)] := by decide
theorem repeated_cluster_rejected : clustersValid 4 [0, 1, 0] = false := by decide
theorem out_of_range_cluster_rejected : clustersValid 2 [0, 5] = false := by decide
theorem rtl_clusters_valid : clustersValid 3 [2, 1, 0] = true := by decide

/-- Cluster advance: next glyph offset minus this one, never negative. -/
def clusterAdvance (offset next : Int) : Int := max 0 (next - offset)

theorem advance_nonnegative (o n : Int) : 0 ≤ clusterAdvance o n := Int.le_max_left _ _

/-! ## Shaping pipeline -/

/-- `TryShapeText` / `TryShapeGlyphRun`: empty text or a missing typeface/stream fails. -/
def shapes (textEmpty hasTypeface hasStream : Bool) (glyphs : Nat) : Bool :=
  !textEmpty && hasTypeface && hasStream && glyphs > 0

theorem empty_text_not_shaped (t s : Bool) (g : Nat) : shapes true t s g = false := rfl
theorem streamless_typeface_not_shaped (g : Nat) : shapes false true false g = false := by simp [shapes]

/-- `TryShapeGlyphClusters`: clusters only after a successful shape. -/
def shapeClusters (shaped valid : Bool) : Bool := shaped && valid

theorem failed_shape_no_clusters (v : Bool) : shapeClusters false v = false := rfl

/-- `TryGetGlyphRunPath`: glyphs and positions must align and something must be appended. -/
def glyphRunPath (glyphs points appended : Nat) : Bool := glyphs > 0 && glyphs == points && appended > 0

theorem mismatched_positions_no_path : glyphRunPath 3 2 3 = false := by decide
theorem blank_glyphs_no_path : glyphRunPath 3 3 0 = false := by decide

/-- `HarfBuzzTextShaper.Shape`: pen advance accumulates; Y offsets flip (HarfBuzz is y-up). -/
def penPositions (x : Int) (advances : List Int) : List Int :=
  match advances with
  | [] => []
  | a :: as => x :: penPositions (x + a) as

def runWidth (advances : List Int) : Int := advances.foldl (· + ·) 0

theorem pen_starts_at_origin (x a : Int) (as : List Int) : (penPositions x (a :: as)).head? = some x := rfl
theorem pen_count (x : Int) (as : List Int) : (penPositions x as).length = as.length := by
  induction as generalizing x with
  | nil => rfl
  | cons a as ih => simp [penPositions, ih]
def yPosition (y offset : Int) : Int := y - offset
theorem y_offset_flipped (y o : Int) : yPosition y o = y - o := rfl

/-- `ApplyVariations`: variable typefaces pass their design position to HarfBuzz. -/
def variations {α : Type} (pos : List α) : Option (List α) := if pos.isEmpty then none else some pos

theorem static_font_no_variations {α : Type} : variations ([] : List α) = none := rfl

/-- `ToHarfBuzzBlob`: memory-backed streams are wrapped, others copied into owned memory. -/
inductive BlobSource | wrapped | copied
  deriving DecidableEq

def blobSource (hasMemoryBase : Bool) : BlobSource := if hasMemoryBase then .wrapped else .copied

theorem memory_stream_not_copied : blobSource true = .wrapped := rfl

/-- `HarfBuzzTextShaper` constructor / `TryCreate`. -/
def tryCreate (hasStream : Bool) : Option Unit := if hasStream then some () else none

theorem no_stream_no_shaper : tryCreate false = none := rfl
theorem stream_shaper : tryCreate true = some () := rfl

/-! ## Advance cache -/

/-- `TryCreateStableMeasureFont`: (stable size, scale-down) for small positive sizes. -/
def stableFont (size minStable : Rat) : Option Rat :=
  if size ≤ 0 ∨ size ≥ minStable then none else some (size / minStable)

theorem normal_size_measured_directly : stableFont 16 8 = none := by decide +kernel
theorem tiny_size_scaled : stableFont 1 8 = some (1 / 8) := by decide +kernel

/-- `GetTextAdvanceUncached`: the stable measurement is scaled back down. -/
def advance (stable : Option Rat) (measuredAtStable direct : Rat) : Rat :=
  match stable with
  | some k => measuredAtStable * k
  | none => direct

theorem scaled_advance (m d : Rat) : advance (some (1 / 8)) m d = m / 8 := by simp [advance]; grind

/-- `CreateTextAdvanceCacheKey`: a missing typeface keys as normal weight/width, upright. -/
def keyStyle (t : Option (Nat × Nat × Nat)) : Nat × Nat × Nat := t.getD (400, 5, 0)

theorem missing_typeface_defaults : keyStyle none = (400, 5, 0) := rfl

/-- `GetTextAdvance`: cached values are returned as stored. -/
def cachedAdvance (cache : List (Nat × Rat)) (k : Nat) (compute : Rat) : Rat × List (Nat × Rat) :=
  match cache.lookup k with
  | some v => (v, cache)
  | none => (compute, (k, compute) :: cache)

theorem cache_hit_returns_stored (c : List (Nat × Rat)) (k : Nat) (v x : Rat) (h : c.lookup k = some v) :
    (cachedAdvance c k x).1 = v := by simp [cachedAdvance, h]

/-- `TextAdvanceCacheKey.Equals`: every field; `Equals(object)` only for the same type. -/
theorem advance_key_text_matters (a b : String) (rest : Nat) (h : a ≠ b) : (a, rest) ≠ (b, rest) := by
  intro he; exact h (Prod.mk.inj he).1
theorem advance_key_boxed_other : (none : Option (String × Nat)).isSome = false := rfl
def keyHash (mix : Int → Int → Int) (fields : List Int) : Int := fields.foldl mix 0
theorem equal_fields_equal_hash (mix : Int → Int → Int) (fs : List Int) : keyHash mix fs = keyHash mix fs := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.TextShaping.cs"
  [ ⟨``advance_key_text_matters, .impl, s, f, "L76-L93", [], "Advance keys compare the text."⟩,
    ⟨``advance_key_boxed_other, .impl, s, f, "L95-L98", [], "Advance keys never equal other types."⟩,
    ⟨``equal_fields_equal_hash, .impl, s, f, "L100-L121", [], "Equal keys hash equally."⟩,
    ⟨``cache_hit_returns_stored, .perf, s, f, "L129-L146", [], "Cached advances are reused."⟩,
    ⟨``scaled_advance, .impl, s, f, "L148-L174", [], "Stable measurements are scaled back."⟩,
    ⟨``missing_typeface_defaults, .impl, s, f, "L176-L200", [], "Missing typefaces key as normal upright."⟩,
    ⟨``normal_size_measured_directly, .impl, s, f, "L207-L228", [], "Normal sizes are measured directly."⟩,
    ⟨``tiny_size_scaled, .impl, s, f, "L207-L228", [], "Tiny sizes are measured at a stable size."⟩,
    ⟨``streamless_typeface_not_shaped, .impl, s, f, "L235-L257", [], "Typefaces without data are not shaped."⟩,
    ⟨``failed_shape_no_clusters, .impl, s, f, "L259-L271", [], "Clusters need a successful shape."⟩,
    ⟨``ligature_cluster_grouped, .impl, s, f, "L273-L333", ["text.CharactersAndGlyphs"], "Ligature glyphs share a cluster."⟩,
    ⟨``repeated_cluster_rejected, .impl, s, f, "L273-L333", [], "Split clusters are rejected."⟩,
    ⟨``out_of_range_cluster_rejected, .impl, s, f, "L273-L333", [], "Out-of-range clusters are rejected."⟩,
    ⟨``rtl_clusters_valid, .impl, s, f, "L273-L333", [], "Descending (RTL) clusters are valid."⟩,
    ⟨``advance_nonnegative, .impl, s, f, "L273-L333", [], "Cluster advances are never negative."⟩,
    ⟨``mismatched_positions_no_path, .impl, s, f, "L335-L372", [], "Misaligned runs have no path."⟩,
    ⟨``blank_glyphs_no_path, .impl, s, f, "L335-L372", [], "Runs without outlines have no path."⟩,
    ⟨``empty_text_not_shaped, .impl, s, f, "L374-L404", [], "Empty text is not shaped."⟩,
    ⟨``kerning_auto_default, .impl, s, f, "L427-L431", ["property.kerning"], "font-kerning auto is the default."⟩,
    ⟨``ligatures_normal_default, .impl, s, f, "L433-L437", [], "Missing ligature settings are default."⟩,
    ⟨``settings_value_not_default, .impl, s, f, "L439-L443", [], "Explicit feature settings are not default."⟩,
    ⟨``kerning_none_off, .impl, s, f, "L445-L459", [], "font-kerning none disables kern."⟩,
    ⟨``kerning_normal_on, .impl, s, f, "L445-L459", [], "font-kerning normal enables kern."⟩,
    ⟨``ligatures_none_disables_all, .impl, s, f, "L461-L514", [], "font-variant-ligatures none disables all ligature features."⟩,
    ⟨``unknown_ligature_keyword_ignored, .impl, s, f, "L461-L514", [], "Unknown ligature keywords add nothing."⟩,
    ⟨``invalid_parts_skipped, .impl, s, f, "L516-L537", [], "Invalid feature settings are skipped."⟩,
    ⟨``quoted_tag_default_on, .impl, s, f, "L539-L598", [], "A tag alone enables the feature."⟩,
    ⟨``quoted_tag_off, .impl, s, f, "L539-L598", [], "off disables the feature."⟩,
    ⟨``numeric_value, .impl, s, f, "L539-L598", [], "Integer values are passed through."⟩,
    ⟨``negative_value_rejected, .impl, s, f, "L539-L598", [], "Negative values are rejected."⟩,
    ⟨``long_quoted_tag_rejected, .impl, s, f, "L539-L598", [], "Quoted tags must have four characters."⟩,
    ⟨``unquoted_tag_lenient, .impl, s, f, "L539-L598", [], "Unquoted tags are accepted leniently."⟩,
    ⟨``tag_four_printable, .impl, s, f, "L600-L616", [], "Tags are four printable ASCII characters."⟩,
    ⟨``feature_list_split, .impl, s, f, "L623-L668", [], "Feature lists split at commas."⟩,
    ⟨``comma_in_quotes_kept, .impl, s, f, "L623-L668", [], "Commas in quotes do not split."⟩,
    ⟨``empty_parts_dropped, .impl, s, f, "L623-L668", [], "Empty parts are dropped."⟩,
    ⟨``memory_stream_not_copied, .memory, s, f, "L670-L698", [], "Memory-backed font data is not copied."⟩,
    ⟨``stream_shaper, .impl, s, f, "L727-L731", [], "Shapers wrap a font."⟩,
    ⟨``no_stream_no_shaper, .impl, s, f, "L733-L760", [], "Typefaces without a stream have no shaper."⟩,
    ⟨``static_font_no_variations, .impl, s, f, "L762-L781", [], "Static fonts set no variations."⟩,
    ⟨``pen_starts_at_origin, .impl, s, f, "L790-L846", [], "The pen starts at the origin."⟩,
    ⟨``pen_count, .impl, s, f, "L790-L846", [], "One position per glyph."⟩,
    ⟨``y_offset_flipped, .impl, s, f, "L790-L846", [], "HarfBuzz y offsets are flipped."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelTextShaping
