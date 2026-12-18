import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs / Part01.cs — paint servers, colours and stops

  `.cs`: `IsValidStrokeMiterLimit`, `GradientPaintCache.TryGetStops`, `GradientServerChain`
  (`Count`, indexer), `IsValidHitTestPaintServer` (deferred servers fall back, depth limited to 8),
  `GetFillPaint`, `TryCreateSolidFillPaintCacheKey`, `CreateSolidFillPaint`.
  Part01: `TryApplyContextPaintServer`, `TryApplyColor`, `TryApplyFallbackColor`,
  `TryApplyFallbackPaintServer`, `GetColor`, `GetColorInterpolation`, `SetDash`,
  `GetLinkedGradientServers` (href chain, cycles stop), `TryCreateGradientStops`,
  `FillGradientStops`, `TryGetGradientStopColor`, `CreateGradientStopColor`,
  `AdjustStopColorPos` (offsets become non-decreasing) and `GetGradientStopOffset` (clamped to
  `[0, 1]`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingStops

/-- `IsValidStrokeMiterLimit`: at least 1 and finite. -/
def miterOk (v : Option Rat) : Bool := match v with | some x => decide (1 ≤ x) | none => false

theorem miter_below_one : miterOk (some (1 / 2)) = false := by decide +kernel

theorem miter_infinite : miterOk none = false := rfl

/-- `GradientPaintCache.TryGetStops`: no dictionary, no entry. -/
def tryGetStops {K V : Type} [BEq K] (cache : Option (List (K × V))) (k : K) : Option V := cache.bind (·.lookup k)

theorem try_get_stops_empty {K V : Type} [BEq K] (k : K) : tryGetStops (none : Option (List (K × V))) k = none := rfl

/-- `GradientServerChain`: a single server or a list. -/
inductive Chain (α : Type) where
  | single (s : Option α)
  | many (l : List α)

def chainList {α : Type} : Chain α → List α
  | .single s => s.toList
  | .many l => l

def chainCount {α : Type} : Chain α → Nat
  | .single s => if s.isSome then 1 else 0
  | .many l => l.length

def chainGet {α : Type} : Chain α → Nat → Option α
  | .many l, i => l[i]?
  | .single s, i => if i = 0 then s else none

theorem chain_count_eq {α : Type} (c : Chain α) : chainCount c = (chainList c).length := by
  cases c with
  | single s => cases s <;> rfl
  | many l => rfl

theorem chain_get_eq {α : Type} (c : Chain α) (i : Nat) : chainGet c i = (chainList c)[i]? := by
  cases c with
  | single s => cases s <;> rcases i with _ | i <;> simp [chainGet, chainList]
  | many l => rfl

/-- `IsValidHitTestPaintServer`: deferred servers resolve or fall back, at most 8 levels deep. -/
inductive Server where
  | none
  | colour
  | deferred (resolved : Option Server) (fallback : Option Server)

def validServer : Nat → Option Server → Bool
  | _, none => false
  | _, some .none => false
  | 0, _ => false
  | _ + 1, some .colour => true
  | d + 1, some (.deferred r fb) => match r with
    | some x => validServer d (some x)
    | none => validServer d fb

theorem valid_server_fallback : validServer 8 (some (.deferred none (some .colour))) = true := by decide

theorem valid_server_none_fallback : validServer 8 (some (.deferred none (some .none))) = false := by decide

/-- `GetFillPaint`: the fill opacity is clamped to `[0, 1]`. -/
def clampOpacity (o : Rat) : Rat := min (max o 0) 1

theorem clamp_opacity_range (o : Rat) : 0 ≤ clampOpacity o ∧ clampOpacity o ≤ 1 := by
  unfold clampOpacity
  constructor
  · rw [Rat.min_def, Rat.max_def]; split <;> split <;> grind
  · rw [Rat.min_def]; split <;> grind

/-- `TryCreateSolidFillPaintCacheKey` / `CreateSolidFillPaint`: only colour fills are cached;
    linearRGB uses a colour shader. -/
inductive Paint where
  | color
  | shader
  deriving DecidableEq

def solidKey (isColour : Bool) (linear : Bool) : Option Bool := if isColour then some linear else none

theorem solid_key_gradient (l : Bool) : solidKey false l = none := rfl

def solidPaint (linear : Bool) : Paint := if linear then .shader else .color

theorem solid_paint_srgb : solidPaint false = .color := rfl

/-- `TryApplyContextPaintServer`: needs a context from another element, at most 8 levels. -/
def contextOk (hasContext isSelf : Bool) (depth : Nat) : Bool := hasContext && !isSelf && depth < 8

theorem context_self (h : Bool) (d : Nat) : contextOk h true d = false := by simp [contextOk]

theorem context_depth (h s : Bool) : contextOk h s 8 = false := by simp [contextOk]

/-- Context pattern bounds are moved to the origin. -/
def contextBounds (isPattern : Bool) (x y w h : Rat) : Rat × Rat × Rat × Rat := if isPattern then (0, 0, w, h) else (x, y, w, h)

theorem context_pattern_origin (x y w h : Rat) : contextBounds true x y w h = (0, 0, w, h) := rfl

/-- `GetColorInterpolation`: `auto` means sRGB. -/
inductive Interp where
  | auto
  | srgb
  | linear
  deriving DecidableEq

def interpolation (i : Interp) : Interp := match i with | .linear => .linear | _ => .srgb

theorem interpolation_auto : interpolation .auto = .srgb := rfl

/-- `TryApplyColor` / `TryApplyFallbackColor`: sRGB sets the colour, otherwise a shader. -/
def applyColor (i : Interp) : Paint := if interpolation i = .srgb then .color else .shader

theorem apply_color_linear : applyColor .linear = .shader := rfl

def fallbackColor (isColour : Bool) (srgb : Bool) : Option Paint := if !isColour then none else some (if srgb then .color else .shader)

theorem fallback_color_not_colour (s : Bool) : fallbackColor false s = none := rfl

/-- `TryApplyFallbackPaintServer`: `none` / not-set fallbacks are not applied. -/
inductive Fallback where
  | none
  | notSet
  | colour
  | other
  deriving DecidableEq

def applyFallback (f : Option Fallback) : Bool :=
  match f with
  | some .colour => true
  | some .other => true
  | _ => false

theorem apply_fallback_none : applyFallback (some .none) = false ∧ applyFallback none = false := ⟨rfl, rfl⟩

/-- `GetColor` / `CreateGradientStopColor`: alpha times opacity unless opacity is ignored. -/
def colorAlpha (ignore : Bool) (alpha opacity : Rat) : Rat := if ignore then alpha else alpha * opacity

theorem color_alpha_ignored (a o : Rat) : colorAlpha true a o = a := rfl

theorem stop_alpha_combined (a o s : Rat) : colorAlpha false a (o * s) = a * o * s := by simp [colorAlpha]; grind

/-- `SetDash`: the path effect is replaced only when a dash is created. -/
def setDash (current : Option Nat) (dash : Option Nat) : Option Nat := dash.or current

theorem set_dash_none (c : Option Nat) : setDash c none = c := by cases c <;> rfl

/-- `GetLinkedGradientServers`: follow `href` until a cycle, a failing server or the end. -/
def chain (href : Nat → Option Nat) (passes : Nat → Bool) : Nat → List Nat → Nat → List Nat
  | 0, acc, _ => acc.reverse
  | fuel + 1, acc, s =>
    if s ∈ acc || !passes s then acc.reverse
    else match href s with
      | some t => chain href passes fuel (s :: acc) t
      | none => (s :: acc).reverse

theorem chain_cycle : chain (fun s => some (1 - s)) (fun _ => true) 10 [] 0 = [0, 1] := by decide

theorem chain_failing_link : chain (fun s => some (s + 1)) (fun s => s < 2) 10 [] 0 = [0, 1] := by decide

/-- `FillGradientStops` / `TryGetGradientStopColor`: invalid stops are dropped. -/
def fillStops (stops : List (Option Rat × Rat)) : List (Rat × Rat) := stops.filterMap fun (c, o) => c.map (·, o)

theorem fill_stops_le (s : List (Option Rat × Rat)) : (fillStops s).length ≤ s.length := by
  simp [fillStops, List.length_filterMap_le]

theorem stop_color_missing (o : Rat) : fillStops [(none, o)] = [] := rfl

/-- `TryCreateGradientStops`: the first server with valid stops decides. -/
inductive Stops where
  | none
  | single
  | many (n : Nat)
  deriving DecidableEq

def stopsOf (valid : Nat) : Option Stops := if valid = 0 then none else if valid = 1 then some .single else some (.many valid)

def gradientStops (servers : List Nat) : Stops := ((servers.filterMap stopsOf).head?).getD .none

theorem gradient_stops_inherit : gradientStops [0, 3] = .many 3 := rfl

theorem gradient_stops_single : gradientStops [1, 3] = .single := rfl

/-- `AdjustStopColorPos`: offsets are raised to the running maximum. -/
def adjust : Rat → List Rat → List Rat
  | _, [] => []
  | m, p :: ps => max m p :: adjust (max m p) ps

def nondec : List Rat → Prop
  | a :: b :: r => a ≤ b ∧ nondec (b :: r)
  | _ => True

theorem le_max_self_left (a b : Rat) : a ≤ max a b := by rw [Rat.max_def]; split <;> grind

theorem adjust_ge (ps : List Rat) : ∀ m x, x ∈ adjust m ps → m ≤ x := by
  induction ps with
  | nil => intro m x h; simp [adjust] at h
  | cons p ps ih =>
    intro m x h
    simp only [adjust, List.mem_cons] at h
    rcases h with h | h
    · subst h; rw [Rat.max_def]; split <;> grind
    · have := ih _ _ h; rw [Rat.max_def] at this; split at this <;> grind

theorem adjust_nondec (ps : List Rat) : ∀ m, nondec (adjust m ps) := by
  induction ps with
  | nil => intro; trivial
  | cons p ps ih =>
    intro m
    cases ps with
    | nil => trivial
    | cons q qs =>
      simp only [adjust, nondec]
      refine ⟨?_, ?_⟩
      · exact le_max_self_left (max m p) q
      · simpa [adjust] using ih (max m p)

/-- `GetGradientStopOffset`: NaN and -∞ become 0, +∞ becomes 1, others are clamped. -/
inductive F where
  | nan
  | negInf
  | posInf
  | val (r : Rat)

def stopOffset : F → Rat
  | .nan => 0
  | .negInf => 0
  | .posInf => 1
  | .val r => min (max r 0) 1

theorem stop_offset_range (f : F) : 0 ≤ stopOffset f ∧ stopOffset f ≤ 1 := by
  cases f with
  | nan => decide +kernel
  | negInf => decide +kernel
  | posInf => decide +kernel
  | val r => exact clamp_opacity_range r

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  let f := "src/Svg.SceneGraph/SvgScenePaintingService.cs"
  let p1 := "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs"
  let gr := ["pservers.GradientStops"]
  [ ⟨``miter_below_one, .impl, s, f, "L51-L52", ["property.stroke-miterlimit"], "Miter limits below 1 are invalid."⟩,
    ⟨``miter_infinite, .impl, s, f, "L51-L52", ["property.stroke-miterlimit"], "Infinite miter limits are invalid."⟩,
    ⟨``try_get_stops_empty, .impl, s, f, "L60-L76", [], "An empty cache has no stops."⟩,
    ⟨``chain_count_eq, .impl, s, f, "L142-L142", [], "The chain count is its length."⟩,
    ⟨``chain_get_eq, .impl, s, f, "L146-L159", [], "The chain indexer agrees with its list."⟩,
    ⟨``valid_server_fallback, .impl, s, f, "L202-L222", ["painting.SpecifyingPaint"], "Unresolved references use their fallback."⟩,
    ⟨``valid_server_none_fallback, .impl, s, f, "L202-L222", ["painting.SpecifyingPaint"], "A none fallback is not paint."⟩,
    ⟨``clamp_opacity_range, .impl, s, f, "L224-L252", ["property.fill-opacity"], "Fill opacity is clamped to [0, 1]."⟩,
    ⟨``solid_key_gradient, .impl, s, f, "L254-L280", ["property.fill"], "Only colour fills get a solid fill key."⟩,
    ⟨``solid_paint_srgb, .impl, s, f, "L282-L298", ["property.fill"], "sRGB solid fills use a plain colour."⟩,
    ⟨``context_self, .impl, s, p1, "L14-L54", ["painting.Markers"], "Context paint never refers to the element itself."⟩,
    ⟨``context_depth, .impl, s, p1, "L14-L54", ["painting.Markers"], "Context paint nesting is limited."⟩,
    ⟨``context_pattern_origin, .impl, s, p1, "L14-L54", ["pservers.Patterns"], "Context patterns use origin-based bounds."⟩,
    ⟨``apply_color_linear, .impl, s, p1, "L56-L88", ["property.color-interpolation"], "linearRGB colours use a colour shader."⟩,
    ⟨``fallback_color_not_colour, .impl, s, p1, "L90-L123", ["painting.SpecifyingPaint"], "Only colours are fallback colours."⟩,
    ⟨``apply_fallback_none, .impl, s, p1, "L125-L161", ["painting.SpecifyingPaint"], "none fallbacks paint nothing."⟩,
    ⟨``color_alpha_ignored, .impl, s, p1, "L163-L171", ["property.opacity"], "Ignored opacity keeps the colour alpha."⟩,
    ⟨``interpolation_auto, .impl, s, p1, "L186-L194", ["property.color-interpolation"], "auto colour interpolation is sRGB."⟩,
    ⟨``set_dash_none, .impl, s, p1, "L237-L243", ["property.stroke-dasharray"], "Without a dash the path effect is kept."⟩,
    ⟨``chain_cycle, .impl, s, p1, "L259-L292", ["attribute.xlink:href"], "Gradient reference cycles stop."⟩,
    ⟨``chain_failing_link, .impl, s, p1, "L259-L292", ["attribute.xlink:href"], "Failing gradients end the chain."⟩,
    ⟨``gradient_stops_inherit, .impl, s, p1, "L294-L387", gr, "Stops are inherited from the first referenced gradient with stops."⟩,
    ⟨``gradient_stops_single, .impl, s, p1, "L294-L387", gr, "A single stop paints a single colour."⟩,
    ⟨``fill_stops_le, .impl, s, p1, "L401-L424", gr, "Invalid stops are dropped."⟩,
    ⟨``stop_color_missing, .impl, s, p1, "L426-L441", gr, "Stops without a colour are skipped."⟩,
    ⟨``stop_alpha_combined, .impl, s, p1, "L472-L482", ["property.stop-opacity"], "stop-opacity multiplies the paint opacity."⟩,
    ⟨``adjust_nondec, .impl, s, p1, "L484-L499", gr, "Stop offsets become non-decreasing."⟩,
    ⟨``adjust_ge, .impl, s, p1, "L484-L499", gr, "Stop offsets never fall below an earlier offset."⟩,
    ⟨``stop_offset_range, .impl, s, p1, "L501-L516", ["attribute.offset"], "Stop offsets are clamped to [0, 1]."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingStops
