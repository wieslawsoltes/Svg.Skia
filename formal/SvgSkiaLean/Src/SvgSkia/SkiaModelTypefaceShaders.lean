import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Part01.cs — typeface resolution, shaders, colour filters

  * Typeface resolution (CSS Fonts 3 §5.2 font matching): each family candidate is tried against
    the typeface providers in order, then the system font manager (accepted only for generic
    families or a family-name match); a non-blank family falls back to `serif`; then the default
    family through the providers; then the platform default. Results are cached.
  * Variable fonts: the requested weight is clamped to the `wght` axis range.
  * Style matching ranks slant, then weight distance, then width distance.
  * Shaders map one-to-one onto SkiaSharp; gradients without colours produce no shader, and
    non-finite colour positions are dropped (even spacing).
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelTypefaceShaders

/-! ## Resolution order -/

/-- A provider answers a family candidate with a typeface id. -/
abbrev Provider := String → Option Nat

def viaProviders (ps : List Provider) (c : String) : Option Nat := ps.findSome? (· c)

/-- One candidate: providers first, then the accepted system typeface. -/
def tryCandidate (ps : List Provider) (system : String → Option Nat) (c : String) : Option Nat :=
  (viaProviders ps c).orElse fun _ => system c

/-- `ResolveSKTypeface` (after a cache miss). -/
def resolve (ps : List Provider) (system : String → Option Nat) (familyBlank : Bool)
    (cands serifCands : List String) (defaultFamily : String) (platformDefault : Nat) : Nat :=
  match cands.findSome? (tryCandidate ps system) with
  | some t => t
  | none =>
    match (if familyBlank then none else serifCands.findSome? (tryCandidate ps system)) with
    | some t => t
    | none => (viaProviders ps defaultFamily).getD platformDefault

theorem provider_wins_over_system (ps : List Provider) (sys : String → Option Nat) (c : String) (t : Nat)
    (h : viaProviders ps c = some t) : tryCandidate ps sys c = some t := by
  simp [tryCandidate, h]
theorem first_candidate_wins (ps : List Provider) (sys : String → Option Nat) (b : Bool) (c : String)
    (cs sc : List String) (d : String) (pd t : Nat) (h : tryCandidate ps sys c = some t) :
    resolve ps sys b (c :: cs) sc d pd = t := by
  simp [resolve, List.findSome?, h]
theorem blank_family_skips_serif (ps : List Provider) (sys : String → Option Nat) (sc : List String) (d : String)
    (pd : Nat) : resolve ps sys true [] sc d pd = (viaProviders ps d).getD pd := by
  simp [resolve]
theorem platform_default_last (b : Bool) (d : String) (pd : Nat) :
    resolve [] (fun _ => none) b [] [] d pd = pd := by
  cases b <;> simp [resolve, viaProviders]

/-- `IsAcceptableResolvedFamily`: generic names, or the resolved family equals the candidate. -/
def acceptable (generic : Bool) (resolvedLower candidateLower : String) : Bool :=
  generic || resolvedLower == candidateLower

theorem substituted_family_rejected : acceptable false "dejavu sans" "arial" = false := by decide

/-! ## Style matching -/

structure Style where
  weight : Int
  width : Int
  italic : Bool
  deriving DecidableEq

/-- `IsExactStyleMatch`. -/
def exactMatch (t r : Style) : Bool := t == r

/-- `SlantMismatch`. -/
def slantMismatch (t r : Style) : Nat := if t.italic = r.italic then 0 else 1

theorem slant_mismatch_zero_iff (t r : Style) : slantMismatch t r = 0 ↔ t.italic = r.italic := by
  unfold slantMismatch; split <;> simp_all

/-- `CompareStyleMatch` key: slant, then weight distance, then width distance. -/
def key (t r : Style) : Nat × Nat × Nat := (slantMismatch t r, (t.weight - r.weight).natAbs, (t.width - r.width).natAbs)

theorem exact_match_key_zero (r : Style) : key r r = (0, 0, 0) := by simp [key, slantMismatch]

/-- `RecoverRequestedStyle`: keep exact matches; otherwise prefer a strictly better restyled face,
    then a weight-varied face. -/
def recover (resolved : Style) (familyEmpty : Bool) (restyled : Option Style) (better : Style → Bool)
    (varied : Option Style) (req : Style) : Style :=
  if exactMatch resolved req then resolved
  else if familyEmpty then resolved
  else match restyled with
    | some s => if better s then s else varied.getD resolved
    | none => varied.getD resolved

theorem exact_style_kept (r : Style) (e : Bool) (rs : Option Style) (b : Style → Bool) (v : Option Style) :
    recover r e rs b v r = r := by simp [recover, exactMatch]
theorem nameless_face_kept (r q : Style) (rs : Option Style) (b : Style → Bool) (v : Option Style)
    (h : exactMatch r q = false) : recover r true rs b v q = r := by simp [recover, h]

/-! ## Variable weight -/

/-- `ApplyVariableFontWeight`: the weight requested from a `wght` axis is clamped to its range;
    `none` means the typeface is returned unchanged. -/
def variableWeight (axis : Option (Int × Int)) (current : Option Int) (requested : Int) : Option Int :=
  match axis with
  | none => none
  | some (lo, hi) =>
    let w := min (max requested lo) hi
    if current = some w then none else some w

theorem no_axis_unchanged (c : Option Int) (r : Int) : variableWeight none c r = none := rfl
theorem weight_clamped (lo hi r w : Int) (c : Option Int) (hl : lo ≤ hi) (h : variableWeight (some (lo, hi)) c r = some w) :
    lo ≤ w ∧ w ≤ hi := by
  simp only [variableWeight] at h
  split at h
  · simp at h
  · simp only [Option.some.injEq] at h; omega
theorem same_weight_unchanged : variableWeight (some (100, 900)) (some 700) 700 = none := by decide
theorem heavy_request_clamped : variableWeight (some (100, 900)) none 1000 = some 900 := by decide

/-! ## Providers, names, conversions -/

inductive ProviderKind | fontManager | default | documentFont | custom
  deriving DecidableEq

/-- `ShouldSuppressSyntheticBold`: only custom providers that substituted the family. -/
def suppressSyntheticBold (k : ProviderKind) (familyMatches : Bool) : Bool :=
  if k = .fontManager ∨ k = .default ∨ k = .documentFont then false else !familyMatches

theorem builtin_providers_keep_bold (m : Bool) :
    suppressSyntheticBold .fontManager m = false ∧ suppressSyntheticBold .documentFont m = false := by
  cases m <;> decide
theorem substituted_custom_face_suppresses : suppressSyntheticBold .custom false = true := by decide

/-- `IsGenericFontFamilyName` (lower-cased). -/
def isGeneric (n : String) : Bool := ["serif", "sans-serif", "monospace", "cursive", "fantasy"].contains n

theorem css_generic_families : isGeneric "serif" = true ∧ isGeneric "fantasy" = true ∧ isGeneric "system-ui" = false := by
  decide

/-- `ResolveExplicitTypeface`: only non-blank family names resolve explicitly. -/
def explicitTypeface (familyBlank : Bool) (resolve : Unit → Nat) : Option Nat :=
  if familyBlank then none else some (resolve ())

theorem blank_family_not_explicit (r : Unit → Nat) : explicitTypeface true r = none := rfl

/-- `ToSKTextPaint`. -/
def textPaint {α β : Type} (create : α → β) : Option α → Option β
  | none => none
  | some p => some (create p)

theorem null_text_paint {α β : Type} (c : α → β) : textPaint c none = none := rfl

/-- `ToSKColors` (both overloads): element-wise, length-preserving. -/
def toColors {α β : Type} (f : α → β) (cs : List α) : List β := cs.map f

theorem colors_length {α β : Type} (f : α → β) (cs : List α) : (toColors f cs).length = cs.length := by
  simp [toColors]
theorem colors_pointwise {α β : Type} (f : α → β) (cs : List α) (i : Nat) (h : i < cs.length) :
    (toColors f cs)[i]'(by simp [toColors, h]) = f cs[i] := by simp [toColors]

/-- `GetGradientColorPositions`: any non-finite position drops them all. -/
def colorPositions (finite : Float → Bool) : Option (List Float) → Option (List Float)
  | none => none
  | some ps => if ps.all finite then some ps else none

theorem non_finite_positions_dropped (fin : Float → Bool) (p : Float) (ps : List Float) (h : fin p = false) :
    colorPositions fin (some (p :: ps)) = none := by simp [colorPositions, h]
theorem missing_positions_stay_missing (fin : Float → Bool) : colorPositions fin none = none := rfl

/-! ## Shaders and colour filters -/

inductive Shader | color | linear (hasColors : Bool) | radial (hasColors : Bool) | conical (hasColors : Bool)
  | picture (hasSource : Bool) | fractalNoise | turbulence | other

inductive Native | color | linear | radial | conical | picture | fractalNoise | turbulence
  deriving DecidableEq

/-- `ToSKShader`. -/
def toShader : Shader → Option Native
  | .color => some .color
  | .linear c => if c then some .linear else none
  | .radial c => if c then some .radial else none
  | .conical c => if c then some .conical else none
  | .picture s => if s then some .picture else none
  | .fractalNoise => some .fractalNoise
  | .turbulence => some .turbulence
  | .other => none

theorem colourless_gradient_no_shader : toShader (.linear false) = none ∧ toShader (.radial false) = none ∧
    toShader (.conical false) = none := by decide
theorem sourceless_pattern_no_shader : toShader (.picture false) = none := rfl
theorem noise_kinds_preserved : toShader .fractalNoise = some .fractalNoise ∧ toShader .turbulence = some .turbulence := by
  decide

inductive ColorFilter | blend | matrix (has : Bool) | luma | table (a r g b : Bool) | other

/-- `ToSKColorFilter`: `some true` for a native filter. -/
def toColorFilter : ColorFilter → Bool
  | .blend => true
  | .matrix h => h
  | .luma => true
  | .table a r g b => a && r && g && b
  | .other => false

theorem table_needs_all_channels (r g b : Bool) : toColorFilter (.table false r g b) = false := rfl
theorem luma_supported : toColorFilter .luma = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.Part01.cs"
  [ ⟨``first_candidate_wins, .impl, s, f, "L12-L102", ["text.FontPropertiesUsedBySVG"], "Font-family candidates are tried in order."⟩,
    ⟨``provider_wins_over_system, .impl, s, f, "L12-L102", [], "Typeface providers win over the system font manager."⟩,
    ⟨``blank_family_skips_serif, .impl, s, f, "L12-L102", [], "A blank family skips the serif fallback."⟩,
    ⟨``platform_default_last, .impl, s, f, "L12-L102", [], "The platform default typeface is the last resort."⟩,
    ⟨``substituted_family_rejected, .impl, s, f, "L12-L102", [], "System substitutes for named families are rejected."⟩,
    ⟨``exact_style_kept, .impl, s, f, "L108-L141", [], "Exact style matches are kept."⟩,
    ⟨``nameless_face_kept, .impl, s, f, "L108-L141", [], "Faces without a family name are not restyled."⟩,
    ⟨``no_axis_unchanged, .impl, s, f, "L143-L202", ["property.font-weight"], "Faces without a wght axis are unchanged."⟩,
    ⟨``weight_clamped, .impl, s, f, "L143-L202", [], "Requested weights are clamped to the axis range."⟩,
    ⟨``same_weight_unchanged, .perf, s, f, "L143-L202", [], "Faces already at the weight are not cloned."⟩,
    ⟨``heavy_request_clamped, .impl, s, f, "L143-L202", [], "Weight 1000 clamps to the axis maximum."⟩,
    ⟨``exact_match_key_zero, .impl, s, f, "L204-L209", [], "An exact match has a zero mismatch key."⟩,
    ⟨``slant_mismatch_zero_iff, .impl, s, f, "L250-L253", [], "Slant mismatch is zero exactly when slants agree."⟩,
    ⟨``blank_family_not_explicit, .impl, s, f, "L267-L270", [], "Blank families are not explicit typefaces."⟩,
    ⟨``null_text_paint, .impl, s, f, "L277-L282", [], "A null paint converts to null."⟩,
    ⟨``builtin_providers_keep_bold, .impl, s, f, "L292-L300", [], "Built-in providers keep synthetic bold."⟩,
    ⟨``substituted_custom_face_suppresses, .impl, s, f, "L292-L300", [], "Substituted custom faces suppress synthetic bold."⟩,
    ⟨``css_generic_families, .impl, s, f, "L302-L309", ["property.font-family"], "The five CSS 2 generic families are recognised."⟩,
    ⟨``colors_length, .impl, s, f, "L316-L326", [], "Colour arrays keep their length."⟩,
    ⟨``colors_pointwise, .impl, s, f, "L333-L343", [], "Colour arrays convert element-wise."⟩,
    ⟨``non_finite_positions_dropped, .impl, s, f, "L357-L374", ["pservers.GradientStops"], "Non-finite stop offsets drop the positions."⟩,
    ⟨``missing_positions_stay_missing, .impl, s, f, "L357-L374", [], "Missing positions stay missing."⟩,
    ⟨``colourless_gradient_no_shader, .impl, s, f, "L376-L524", [], "Gradients without colours produce no shader."⟩,
    ⟨``sourceless_pattern_no_shader, .impl, s, f, "L376-L524", [], "Pictures without a source produce no shader."⟩,
    ⟨``noise_kinds_preserved, .impl, s, f, "L376-L524", ["filters.feTurbulenceElement"], "Noise shaders keep their kind."⟩,
    ⟨``table_needs_all_channels, .impl, s, f, "L526-L568", [], "Table filters need all four tables."⟩,
    ⟨``luma_supported, .impl, s, f, "L526-L568", [], "Luma colour filters convert."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelTypefaceShaders
