import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs — aligned placements, natural advances, font size

  `TryCreateAlignedCodepointPlacements` (guard and per-cluster advance: natural advance,
  letter-spacing where supported and clamped at 0, word-spacing on white space, the textLength gap),
  `GetVerticalInlineStartCoordinate` (bottom-to-top inline direction mirrors the alignment),
  `MeasureSequentialTextRuns` (prepared total, else the sum of run advances),
  `MeasureTextAdvanceCached` (memo keyed by style and text), `MeasureNaturalTextAdvanceHorizontal`
  (simple cache, full cache, measurement), `TryGetCachedSimpleNaturalCodepointAdvances`, the
  cache keys `TryCreateSimpleNaturalCodepointAdvanceCacheKey` /
  `TryCreateSimpleNaturalTextAdvanceCacheKey`, both `HasCustomTextOpenTypePaintProperty`
  overloads, the simple font-size resolution (`TryResolveSimpleTextMetricsFontSize`,
  `TryResolveSimpleSpecifiedFontSize`, `TryResolveSimpleFontSizeUnit`: relative units are
  unsupported, unspecified sizes inherit, default 12, depth limit 256) and the cache trims.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerNaturalAdvances

/-- `TryCreateAlignedCodepointPlacements` guard. -/
def alignedApplies (empty explicitRotations perGlyph vertical : Bool) : Bool :=
  !(empty || (!explicitRotations && !perGlyph && !vertical))

theorem aligned_plain_text_skipped : alignedApplies false false false false = false ∧
    alignedApplies false false false true = true ∧ alignedApplies true true true true = false := by decide

/-- The per-cluster advance of `TryCreateAlignedCodepointPlacements`. -/
def clusterAdvance (natural letter word gap : Rat) (letterOn wordOn scaleFromStart : Bool) : Rat :=
  let a := if letterOn then (if 0 < natural + letter then natural + letter else 0) else natural
  let b := if wordOn then a + word else a
  if scaleFromStart then b else b + gap

theorem cluster_advance_plain (n g : Rat) : clusterAdvance n 0 0 g false false true = n := rfl

/-- Negative letter-spacing never makes a glyph step backwards. -/
theorem cluster_letter_clamped (n l : Rat) : 0 ≤ clusterAdvance n l 0 0 true false true := by
  simp only [clusterAdvance]; split <;> grind

/-- `GetVerticalInlineStartCoordinate`. -/
inductive Align | left | center | right
  deriving DecidableEq, Repr

def verticalStart (downward : Bool) (anchor total : Rat) : Align → Rat
  | .center => if downward then anchor - total / 2 else anchor + total / 2
  | .left => if downward then anchor else anchor + total
  | .right => if downward then anchor - total else anchor

/-- Upward vertical text starts on the other side of the anchor. -/
theorem vertical_start_mirror (a t : Rat) (al : Align) :
    verticalStart true a t al + verticalStart false a t al = 2 * a + (if al = .center then 0 else if al = .left then t else -t) := by
  cases al <;> simp [verticalStart] <;> grind

/-- `MeasureSequentialTextRuns`. -/
def sequentialAdvance (prepared : Option Rat) (runs : List Rat) : Rat := prepared.getD runs.sum

theorem sequential_advance_fallback (rs : List Rat) : sequentialAdvance none rs = rs.sum := rfl

/-- `MeasureTextAdvanceCached` over a memo `cache : K → Option Rat`. -/
def cachedAdvance {K : Type} (empty : Bool) (cache : Option (K → Option Rat)) (k : K) (measure : Rat) : Rat :=
  if empty then 0 else match cache with
    | none => measure
    | some c => (c k).getD measure

theorem cached_advance_consistent {K : Type} (c : K → Option Rat) (k : K) (m : Rat) (h : c k = none ∨ c k = some m) :
    cachedAdvance false (some c) k m = m := by
  rcases h with h | h <;> simp [cachedAdvance, h]

/-- `MeasureNaturalTextAdvanceHorizontal`: simple cache, then full cache, then measurement. -/
def naturalHorizontal (simple full : Option Rat) (measure : Rat) : Rat := (simple.or full).getD measure

theorem natural_horizontal_priority (s f m : Rat) : naturalHorizontal (some s) (some f) m = s ∧
    naturalHorizontal none (some f) m = f ∧ naturalHorizontal none none m = m := ⟨rfl, rfl, rfl⟩

/-- `TryGetCachedSimpleNaturalCodepointAdvances`. -/
def cachedCodepointAdvances (hit : Option (List Rat)) : Bool × List Rat := (hit.isSome, hit.getD [])

theorem cached_codepoint_miss : cachedCodepointAdvances none = (false, []) := rfl

/-- The simple cache keys: (alt glyph, custom OpenType, resolved size) gate; the key carries the
    text and size, plus the direction flags for the text key. -/
def simpleKey (altGlyph custom : Bool) (size : Option Rat) (text : String) : Option (String × Rat) :=
  if altGlyph || custom then none else size.map (text, ·)

theorem simple_key_distinguishes (t u : String) (s r : Rat) (h : simpleKey false false (some s) t = simpleKey false false (some r) u) :
    t = u ∧ s = r := by simp [simpleKey] at h; exact h

theorem simple_key_alt_glyph (c : Bool) (s : Option Rat) (t : String) : simpleKey true c s t = none := by simp [simpleKey]

def textKey (altGlyph custom : Bool) (size : Option Rat) (text : String) (rtl smallCaps browser : Bool) :
    Option (String × Rat × Bool × Bool × Bool) :=
  (simpleKey altGlyph custom size text).map fun k => (k.1, k.2, rtl, smallCaps, browser)

theorem text_key_direction (t : String) (s : Rat) :
    textKey false false (some s) t true false false ≠ textKey false false (some s) t false false false := by
  simp [textKey, simpleKey]

/-- `HasCustomTextOpenTypePaintProperty(element, name, default)` over the trimmed, lower-cased value. -/
def customValue (v : Option String) (default : String) : Bool :=
  match v with
  | some t => !(t.toList.all Char.isWhitespace) && t != "inherit" && t != "unset" && t != "initial" && t != default
  | none => false

theorem custom_value_vectors : customValue (some "normal") "normal" = false ∧ customValue (some "none") "auto" = true ∧
    customValue (some "inherit") "auto" = false := by decide

/-- The ancestor scan of `HasCustomTextOpenTypePaintProperty(element)`. -/
def customChain (mayHave : Bool) (chain : List (Option String × Option String × Option String)) : Bool :=
  mayHave && chain.any fun (f, k, l) => customValue f "normal" || customValue k "auto" || customValue l "normal"

theorem custom_chain_fast_exit (c : List (Option String × Option String × Option String)) : customChain false c = false := rfl

inductive Status | resolved (v : Rat) | notSpecified | unsupported
  deriving DecidableEq, Repr

/-- `TryResolveSimpleFontSizeUnit`: percentages, `em` and `ex` are unsupported. -/
inductive Unit | px | pt | percent | em | ex
  deriving DecidableEq, Repr

def sizeUnit (u : Unit) (device : Rat) : Status :=
  if u = .percent ∨ u = .em ∨ u = .ex then .unsupported else .resolved device

theorem size_unit_relative : sizeUnit .em 3 = .unsupported ∧ sizeUnit .px 3 = .resolved 3 := by decide

/-- `TryResolveSimpleSpecifiedFontSize`: attribute, then computed value, else not specified. -/
def specifiedSize (attr : Option (Unit × Rat)) (computed : Option (Option (Unit × Rat))) : Status :=
  match attr with
  | some (u, v) => sizeUnit u v
  | none => match computed with
    | some (some (u, v)) => sizeUnit u v
    | some none => .unsupported
    | none => .notSpecified

theorem specified_size_parse_error : specifiedSize none (some none) = .unsupported := rfl

/-- `TryResolveSimpleTextMetricsFontSize`: the nearest resolved size, 12 by default. -/
def metricsSize : Nat → List Status → Option Rat
  | _, [] => some 12
  | 0, _ => some 12
  | d + 1, s :: ss => match s with
    | .resolved v => some v
    | .unsupported => none
    | .notSpecified => metricsSize d ss

theorem metrics_size_default : metricsSize 256 [.notSpecified, .notSpecified] = some 12 ∧
    metricsSize 256 [.notSpecified, .resolved 20] = some 20 ∧ metricsSize 256 [.unsupported, .resolved 20] = none := by
  decide

/-- The cache trims. -/
def trim {E : Type} (c : List E) (limit : Nat) : List E := if c.length > limit then [] else c

theorem trim_text_bound {E : Type} (c : List E) (n : Nat) : (trim c n).length ≤ n := by
  unfold trim; split
  · simp
  · omega

theorem trim_codepoint_keeps {E : Type} (c : List E) (n : Nat) (h : c.length ≤ n) : trim c n = c := by
  simp [trim]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs"
  [ ⟨``cluster_letter_clamped, .impl, s, f, "L21-L179", ["property.letter-spacing"], "Aligned placements clamp letter-spaced advances at 0."⟩,
    ⟨``vertical_start_mirror, .impl, s, f, "L181-L198", ["property.text-anchor", "property.writing-mode"], "Upward vertical text mirrors the anchor alignment."⟩,
    ⟨``sequential_advance_fallback, .impl, s, f, "L200-L218", [], "Unprepared sequential runs add their advances."⟩,
    ⟨``cached_advance_consistent, .impl, s, f, "L229-L255", [], "The run advance memo is transparent."⟩,
    ⟨``natural_horizontal_priority, .impl, s, f, "L266-L317", [], "Natural advances use the simple cache, the full cache, then measurement."⟩,
    ⟨``cached_codepoint_miss, .impl, s, f, "L334-L346", [], "A codepoint advance cache miss yields no advances."⟩,
    ⟨``simple_key_distinguishes, .impl, s, f, "L356-L390", [], "Simple codepoint advance keys distinguish text and size."⟩,
    ⟨``text_key_direction, .impl, s, f, "L392-L432", ["property.direction"], "Simple text advance keys distinguish direction."⟩,
    ⟨``custom_chain_fast_exit, .impl, s, f, "L434-L453", [], "Without OpenType declarations no custom paint property is found."⟩,
    ⟨``custom_value_vectors, .impl, s, f, "L455-L472", ["property.kerning"], "Default, inherit, unset and initial values are not custom."⟩,
    ⟨``metrics_size_default, .impl, s, f, "L474-L503", ["property.font-size"], "Simple font size: nearest specified, 12 by default."⟩,
    ⟨``specified_size_parse_error, .impl, s, f, "L505-L541", ["property.font-size"], "Unparsable font sizes are unsupported."⟩,
    ⟨``size_unit_relative, .impl, s, f, "L543-L557", ["property.font-size"], "Relative font-size units are unsupported by the simple path."⟩,
    ⟨``trim_text_bound, .perf, s, f, "L559-L565", [], "The simple text advance cache is cleared past its limit."⟩,
    ⟨``trim_codepoint_keeps, .perf, s, f, "L567-L573", [], "The simple codepoint advance cache is kept under its limit."⟩,
    ⟨``aligned_plain_text_skipped, .impl, s, f, "L21-L179", [], "Plain horizontal text does not use aligned placements."⟩,
    ⟨``cluster_advance_plain, .impl, s, f, "L21-L179", [], "Without spacing a cluster advances by its natural advance."⟩,
    ⟨``simple_key_alt_glyph, .impl, s, f, "L356-L390", ["element.altGlyph"], "altGlyph text has no simple cache key."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerNaturalAdvances
