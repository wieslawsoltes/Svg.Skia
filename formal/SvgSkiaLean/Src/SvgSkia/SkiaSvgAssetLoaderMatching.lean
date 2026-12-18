import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.cs — per-character font fallback and asset caches

  * Font fallback (CSS Fonts 3 §5.3, per-character): custom and document providers are tried for
    the explicit family list first (a native provider only for the first listed family, so platform
    fallback can pick per-script faces); then the platform matches the character within each named,
    non-generic family that actually resolves; Latin/Greek text then tries the serif default; finally
    the platform's unrestricted character fallback.
  * A run typeface is the first candidate that renders every distinct visible code point.
  * Retained typefaces keep the requested weight/slant when the face needs synthesis.
  * Caches are dropped when the provider lists change, and native paints are reused only while
    their paint signature matches.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderMatching

/-! ## Character fallback -/

/-- `MatchPlatformCharacter` search order (abstract per-step results). -/
def platformMatch (named : List (Option Nat)) (serifEligible : Bool) (serif : List (Option Nat))
    (anyFamily : Option Nat) : Option Nat :=
  match named.findSome? id with
  | some t => some t
  | none =>
    match (if serifEligible then serif.findSome? id else none) with
    | some t => some t
    | none => anyFamily

theorem named_family_first (t : Nat) (rest : List (Option Nat)) (b : Bool) (s : List (Option Nat)) (a : Option Nat) :
    platformMatch (some t :: rest) b s a = some t := by simp [platformMatch]
theorem complex_script_skips_serif (s : List (Option Nat)) (a : Option Nat) : platformMatch [] false s a = a := by
  simp [platformMatch]
theorem serif_before_platform (t : Nat) (a : Option Nat) : platformMatch [] true [some t] a = some t := by
  simp [platformMatch]

/-- `ShouldUseSerifDefaultFallback`: Latin, Greek and Latin Extended Additional. -/
def serifEligible (cp : Nat) : Bool := cp ≤ 0x024F || (0x0370 ≤ cp && cp ≤ 0x03FF) || (0x1E00 ≤ cp && cp ≤ 0x1EFF)

theorem latin_serif_eligible : serifEligible 0x41 = true ∧ serifEligible 0x3B1 = true := by decide
theorem arabic_not_serif_eligible : serifEligible 0x0627 = false := by decide

/-- `IsGenericFamilyName`. -/
def isGeneric (n : String) : Bool := ["serif", "sans-serif", "monospace", "cursive", "fantasy"].contains n
theorem generic_names_skipped : isGeneric "monospace" = true ∧ isGeneric "Arial" = false := by decide

/-- `MatchCharacter`: custom providers, then the shared cache, then the platform; zero handles
    become misses and every result (including misses) is cached. -/
def matchCharacter (cached : Option (Option Nat)) (custom shared : Option Nat) (platform : Option Nat) : Option Nat :=
  match cached with
  | some (some t) => some t
  | _ => match custom with
    | some t => some t
    | none => match shared with | some t => some t | none => platform

theorem cache_hit_first (t : Nat) (c s p : Option Nat) : matchCharacter (some (some t)) c s p = some t := rfl
theorem custom_provider_before_platform (t : Nat) (s p : Option Nat) : matchCharacter none (some t) s p = some t := rfl

/-- `MatchCharacterForTypefaceSpan`: a custom match also overrides the span's family name. -/
def spanMatch (custom : Option (Nat × String)) (fallback : Option Nat) : Option Nat × Option String :=
  match custom with
  | some (t, fam) => (some t, some fam)
  | none => (fallback, none)

theorem custom_span_overrides_family (t : Nat) (f : String) (b : Option Nat) : (spanMatch (some (t, f)) b).2 = some f := rfl

/-- `TryMatchCharacterFromCustomProviders`: explicit candidates in order, nothing for `null`. -/
def customMatch (candidates : List String) (matchFamily : String → Option Nat) : Option (Nat × String) :=
  candidates.findSome? fun c => (matchFamily c).map fun t => (t, c)

theorem first_candidate_with_glyph (m : String → Option Nat) (c : String) (t : Nat) (cs : List String)
    (h : m c = some t) : customMatch (c :: cs) m = some (t, c) := by simp [customMatch, List.findSome?, h]

/-- Inner `MatchFamily`: native providers answer only for the first listed family (or when that
    family has the glyph). -/
def nativeProviderEligible (isNative : Bool) (firstFamily : Bool) (firstHasGlyph : Bool) : Bool :=
  !isNative || firstFamily || firstHasGlyph

theorem native_later_family_skipped : nativeProviderEligible true false false = false := rfl
theorem custom_provider_always_eligible (f g : Bool) : nativeProviderEligible false f g = true := rfl

/-- `ContainsGlyph` / `CanRenderAllCodepoints`. -/
def renderAll (hasGlyph : Nat → Bool) (live : Bool) (cps : List Nat) : Bool := live && cps.all hasGlyph

theorem dead_typeface_renders_nothing (g : Nat → Bool) (cps : List Nat) : renderAll g false cps = false := rfl
theorem empty_set_renderable (g : Nat → Bool) : renderAll g true [] = true := rfl
theorem glyph_check_needs_live_face (g : Nat → Bool) (c : Nat) : renderAll g false [c] = false := rfl

/-! ## Runs -/

/-- `CollectDistinctRenderableCodepoints` (glue/controls removed by `keep`). -/
def distinctVisible (keep : Nat → Bool) (cps : List Nat) : List Nat :=
  cps.foldl (fun acc c => if keep c && !acc.contains c then acc ++ [c] else acc) []

theorem duplicates_collapsed : distinctVisible (fun _ => true) [65, 66, 65] = [65, 66] := by decide
theorem glue_ignored : distinctVisible (fun c => c != 0x200D) [65, 0x200D] = [65] := by decide

/-- `FindRunTypeface`: the first candidate that renders all code points; without visible code
    points the preferred typeface is kept. -/
def runTypeface (preferred : Option Nat) (cps : List Nat) (candidates : List (Nat × Bool)) : Option Nat :=
  if cps.isEmpty then preferred else (candidates.find? (·.2)).map (·.1)

theorem whitespace_keeps_preferred (p : Option Nat) (cs : List (Nat × Bool)) : runTypeface p [] cs = p := rfl
theorem first_complete_candidate (t : Nat) (cs : List (Nat × Bool)) (cps : List Nat) (h : cps ≠ []) :
    runTypeface none cps ((t, true) :: cs) = some t := by simp [runTypeface, h]

/-- `AddCandidate`: duplicates (same face and same return face) are skipped. -/
def addCandidate (cands : List (Nat × Nat)) (c : Option (Nat × Nat)) : List (Nat × Nat) :=
  match c with
  | none => cands
  | some x => if x ∈ cands then cands else cands ++ [x]

theorem duplicate_candidate_skipped (cs : List (Nat × Nat)) (x : Nat × Nat) (h : x ∈ cs) :
    addCandidate cs (some x) = cs := by simp [addCandidate, h]

/-- `GetRunReturnTypeface`: list families resolve to the entry the native face came from. -/
def runReturn (hasList : Bool) (entries : List (String × Bool)) (span : String) : String :=
  if !hasList then span else ((entries.find? (·.2)).map (·.1)).getD span

theorem single_family_span_kept (e : List (String × Bool)) (s : String) : runReturn false e s = s := rfl

/-- `FindTypefaces.YieldCurrentTypefaceText`: a span per typeface change. -/
def spans (faces : List Nat) : Nat := (faces.zip (faces.drop 1)).countP (fun p => p.1 != p.2) + (if faces.isEmpty then 0 else 1)

theorem single_face_single_span : spans [1, 1, 1] = 1 := by decide
theorem alternating_faces_spans : spans [1, 2, 1] = 3 := by decide

/-- `ToShimTypeface`: requested weight when the face is lighter; requested slant for upright faces. -/
def shimWeight (resolved : Nat) (requested : Option Nat) : Nat :=
  match requested with
  | some w => if resolved < w then w else resolved
  | none => resolved

theorem synthetic_bold_kept : shimWeight 400 (some 700) = 700 := rfl
theorem heavier_face_kept : shimWeight 900 (some 700) = 900 := rfl
def shimSlant (faceUpright : Bool) (requested : Nat) (face : Nat) : Nat :=
  if faceUpright && (requested = 1 || requested = 2) then requested else face
theorem synthetic_italic_kept : shimSlant true 1 0 = 1 := rfl

/-! ## Measurement and caches -/

/-- `TryGetImageAlpha`: decodable images with positive size give width·height alpha bytes. -/
def alphaLength (decoded : Option (Nat × Nat)) : Option Nat :=
  match decoded with
  | some (w, h) => if w > 0 ∧ h > 0 then some (w * h) else none
  | none => none

theorem alpha_per_pixel : alphaLength (some (4, 3)) = some 12 := rfl
theorem undecodable_no_alpha : alphaLength none = none := rfl

/-- `RequiresPaintForTextMeasureBounds`. -/
def needsPaint (fill hasPathEffect : Bool) : Bool := !fill || hasPathEffect
theorem stroke_bounds_need_paint (e : Bool) : needsPaint false e = true := rfl

/-- `MeasureText` / `GetTextPath`: null text measures 0 and has no path. -/
def measure (text : Option Nat) (advance : Nat → Nat) : Nat := match text with | none => 0 | some t => advance t
theorem null_text_zero (a : Nat → Nat) : measure none a = 0 := rfl

/-- `EnsureTypefaceProviderCaches` / `ClearPaintCache` / trims. -/
def clearOnChange (sameList : Bool) (oldHash newHash : Int) : Bool := !sameList || oldHash != newHash
theorem stable_providers_keep_caches (h : Int) : clearOnChange true h h = false := by simp [clearOnChange]
def trim (count limit : Nat) : Bool := count > limit
theorem under_limit_kept (c l : Nat) (h : c ≤ l) : trim c l = false := by simp [trim]; omega
def hashList (mix : Int → Int → Int) (l : Option (List Int)) (h : Int) : Int :=
  match l with | none => mix h (-1) | some xs => xs.foldl mix (mix h xs.length)
theorem null_list_marker (m : Int → Int → Int) (h : Int) : hashList m none h = m h (-1) := rfl

/-- `GetTextPath`: null text has no path. -/
def textPath (text : Option Nat) : Option Nat := text
theorem null_text_no_path : textPath none = none := rfl

/-- `TrimPaintCacheRefsIfNeeded`: dead references are pruned once over the threshold. -/
def pruneRefs (threshold : Nat) (refs : List Bool) : List Bool :=
  if refs.length ≤ threshold then refs else refs.filter id
theorem prune_keeps_live (t : Nat) (r : List Bool) : ∀ x ∈ pruneRefs t r, x = true ∨ x ∈ r := by
  intro x hx; unfold pruneRefs at hx; split at hx
  · exact Or.inr hx
  · simp at hx; exact Or.inl hx.2

/-- `TrimCachesIfNeeded`: each cache is cleared independently when over its limit. -/
def trimBoth (a la b lb : Nat) : Nat × Nat := (if a > la then 0 else a, if b > lb then 0 else b)
theorem trims_independent : trimBoth 10 5 3 5 = (0, 3) := rfl

/-- `GetCachedPaint`: reuse only a live paint with an equal signature. -/
def paintCache (entry : Option (Bool × Bool)) : Bool :=
  match entry with | some (live, sameSig) => live && sameSig | none => false

theorem changed_paint_rebuilt : paintCache (some (true, false)) = false := rfl
theorem disposed_paint_rebuilt : paintCache (some (false, true)) = false := rfl

/-- `GetProviderTypeface`: cache, shared cache, provider; zero handles are misses. -/
def providerTypeface (cached : Option (Option Nat)) (shared : Option Nat) (fresh : Option Nat) : Option Nat :=
  match cached with
  | some (some t) => some t
  | _ => match shared with | some t => some t | none => fresh

theorem provider_cache_hit (t : Nat) (s f : Option Nat) : providerTypeface (some (some t)) s f = some t := rfl

/-- `NormalizeFontLanguage`: blank → none; `_` → `-`. -/
def normalizeLang (l : List Char) : Option (List Char) :=
  if l.all Char.isWhitespace then none else some ((l.filter (!·.isWhitespace)).map fun c => if c = '_' then '-' else c)

theorem underscore_tag_normalized : normalizeLang "zh_Hant".toList = some "zh-Hant".toList := by decide
theorem blank_language_none : normalizeLang "  ".toList = none := by decide

/-- `GetExplicitFamilyName` / `GetCodepoint` / `CanKeepGlueInCurrentFont` / `IsNonAsciiTypefaceSpanGlue`. -/
def explicitFamily (f : Option String) : Option String := f.filter (!·.isEmpty)
theorem empty_family_not_explicit : explicitFamily (some "") = none := rfl
def surrogatePair (hi lo : Nat) : Nat := 0x10000 + (hi - 0xD800) * 0x400 + (lo - 0xDC00)
theorem emoji_codepoint : surrogatePair 0xD83D 0xDE00 = 0x1F600 := by decide
def keepGlue (isSpace hasGlyph : Bool) : Bool := !isSpace || hasGlyph
theorem non_space_glue_kept (g : Bool) : keepGlue false g = true := rfl
def isGlue (cp : Nat) (mark ws : Bool) : Bool :=
  (0x0300 ≤ cp && cp ≤ 0x036F) || (0xFE00 ≤ cp && cp ≤ 0xFE0F) || (0xE0100 ≤ cp && cp ≤ 0xE01EF) ||
  (0x200B ≤ cp && cp ≤ 0x200F) || (0x202A ≤ cp && cp ≤ 0x202E) || (0x2060 ≤ cp && cp ≤ 0x206F) || cp = 0xFEFF || ws || mark
theorem combining_acute_glue : isGlue 0x0301 false false = true := by decide
theorem letter_not_glue : isGlue 0x41 false false = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.cs"
  [ ⟨``alpha_per_pixel, .impl, s, f, "L48-L82", ["masking.Masking"], "Image alpha has one byte per pixel."⟩,
    ⟨``undecodable_no_alpha, .impl, s, f, "L48-L82", [], "Undecodable images have no alpha."⟩,
    ⟨``single_face_single_span, .impl, s, f, "L124-L138", [], "One face yields one span."⟩,
    ⟨``alternating_faces_spans, .impl, s, f, "L124-L138", [], "Each face change starts a span."⟩,
    ⟨``whitespace_keeps_preferred, .impl, s, f, "L209-L320", [], "Invisible runs keep the preferred typeface."⟩,
    ⟨``first_complete_candidate, .impl, s, f, "L209-L320", ["text.FontPropertiesUsedBySVG"], "The first candidate covering every code point wins."⟩,
    ⟨``duplicate_candidate_skipped, .perf, s, f, "L235-L256", [], "Duplicate candidates are skipped."⟩,
    ⟨``single_family_span_kept, .impl, s, f, "L287-L319", [], "Single-family spans keep their typeface."⟩,
    ⟨``null_text_zero, .impl, s, f, "L343-L373", [], "Null text measures zero."⟩,
    ⟨``stroke_bounds_need_paint, .impl, s, f, "L375-L379", [], "Stroked text bounds need the paint."⟩,
    ⟨``stable_providers_keep_caches, .perf, s, f, "L418-L432", [], "Stable providers keep the caches."⟩,
    ⟨``under_limit_kept, .memory, s, f, "L434-L440", [], "Caches under the limit are kept."⟩,
    ⟨``null_list_marker, .impl, s, f, "L442-L481", [], "Missing provider lists hash to a marker."⟩,
    ⟨``null_text_no_path, .impl, s, f, "L406-L416", [], "Null text has no path."⟩,
    ⟨``prune_keeps_live, .memory, s, f, "L500-L515", [], "Pruning keeps live paint references."⟩,
    ⟨``trims_independent, .memory, s, f, "L548-L559", [], "Caches are trimmed independently."⟩,
    ⟨``disposed_paint_rebuilt, .memory, s, f, "L483-L498", [], "Disposed paints are not reused."⟩,
    ⟨``changed_paint_rebuilt, .impl, s, f, "L517-L546", [], "Changed paints are rebuilt."⟩,
    ⟨``cache_hit_first, .perf, s, f, "L561-L600", [], "Matched characters are cached."⟩,
    ⟨``custom_provider_before_platform, .impl, s, f, "L561-L600", [], "Custom providers win over the platform."⟩,
    ⟨``custom_span_overrides_family, .impl, s, f, "L602-L620", [], "Custom matches override the span family."⟩,
    ⟨``empty_family_not_explicit, .impl, s, f, "L622-L625", [], "Empty families are not explicit."⟩,
    ⟨``underscore_tag_normalized, .impl, s, f, "L627-L632", ["struct.LangSpaceAttrs"], "Language tags use hyphens."⟩,
    ⟨``blank_language_none, .impl, s, f, "L627-L632", [], "Blank languages are ignored."⟩,
    ⟨``named_family_first, .impl, s, f, "L634-L738", ["property.font-family"], "Named families are searched first."⟩,
    ⟨``complex_script_skips_serif, .impl, s, f, "L634-L738", [], "Complex scripts skip the serif default."⟩,
    ⟨``serif_before_platform, .impl, s, f, "L634-L738", [], "Latin text tries serif before platform fallback."⟩,
    ⟨``generic_names_skipped, .impl, s, f, "L740-L747", [], "Generic names are not matched as families."⟩,
    ⟨``latin_serif_eligible, .impl, s, f, "L749-L758", [], "Latin and Greek use the serif default."⟩,
    ⟨``arabic_not_serif_eligible, .impl, s, f, "L749-L758", [], "Arabic keeps platform fallback."⟩,
    ⟨``duplicates_collapsed, .perf, s, f, "L760-L791", [], "Code points are collected once."⟩,
    ⟨``glue_ignored, .impl, s, f, "L760-L791", [], "Glue code points do not choose fonts."⟩,
    ⟨``emoji_codepoint, .impl, s, f, "L793-L796", [], "Surrogate pairs combine."⟩,
    ⟨``non_space_glue_kept, .impl, s, f, "L798-L802", [], "Non-space glue stays in the current font."⟩,
    ⟨``combining_acute_glue, .impl, s, f, "L804-L832", [], "Combining marks are glue."⟩,
    ⟨``letter_not_glue, .impl, s, f, "L804-L832", [], "Letters are not glue."⟩,
    ⟨``dead_typeface_renders_nothing, .impl, s, f, "L834-L851", [], "Dead typefaces render nothing."⟩,
    ⟨``empty_set_renderable, .impl, s, f, "L834-L851", [], "Empty code point sets are renderable."⟩,
    ⟨``synthetic_bold_kept, .impl, s, f, "L853-L881", ["property.font-weight"], "Requested weight is kept for synthesis."⟩,
    ⟨``heavier_face_kept, .impl, s, f, "L853-L881", [], "Heavier faces keep their weight."⟩,
    ⟨``synthetic_italic_kept, .impl, s, f, "L853-L881", ["property.font-style"], "Requested slant is kept for synthesis."⟩,
    ⟨``provider_cache_hit, .perf, s, f, "L883-L911", [], "Provider typefaces are cached."⟩,
    ⟨``first_candidate_with_glyph, .impl, s, f, "L927-L986", [], "The first family with the glyph wins."⟩,
    ⟨``native_later_family_skipped, .impl, s, f, "L959-L985", [], "Native providers only answer the first family."⟩,
    ⟨``custom_provider_always_eligible, .impl, s, f, "L959-L985", [], "Custom providers answer every family."⟩,
    ⟨``glyph_check_needs_live_face, .impl, s, f, "L988-L997", [], "Glyph checks need a live typeface."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderMatching
