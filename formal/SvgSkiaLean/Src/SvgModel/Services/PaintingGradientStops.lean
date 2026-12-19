import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PaintingService.cs — colors, gradient chains, stops, linear shaders

  Solid colors combine their alpha with the opacity unless opacity is ignored; non-color paint
  servers fall back to opaque black. Gradient attributes and stops are inherited through the
  `xlink:href` chain (SVG 1.1 §13.2.2-§13.2.4): each attribute comes from the first gradient in
  the chain that specifies it, stops from the first gradient that has any. Stop offsets are
  fractions or percentages clamped to `[0, 1]` (§13.2.4). With no stops the paint is
  transparent, with one stop it is a solid color; `spreadMethod` picks the tile mode.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingGradientStops

/-! ## GetColor (L26-L34, L36-L49) -/

structure Color where
  r : Nat
  g : Nat
  b : Nat
  a : Nat
  deriving DecidableEq

/-- `alphaWith a o` is `CombineWithOpacity`. -/
def getColor (alphaWith : Nat → Rat → Nat) (c : Color) (opacity : Rat) (ignoreOpacity : Bool) : Color :=
  ⟨c.r, c.g, c.b, if ignoreOpacity then c.a else alphaWith c.a opacity⟩

theorem get_color_ignored_opacity (f : Nat → Rat → Nat) (c : Color) (o : Rat) : getColor f c o true = c := rfl

theorem get_color_keeps_rgb (f : Nat → Rat → Nat) (c : Color) (o : Rat) (i : Bool) :
    (getColor f c o i).r = c.r ∧ (getColor f c o i).g = c.g ∧ (getColor f c o i).b = c.b := ⟨rfl, rfl, rfl⟩

inductive Server where
  | colour (c : Color)
  | deferred (resolved : Option Color)
  | other

def black : Color := ⟨0, 0, 0, 255⟩

/-- `GetColor(element, server)`: deferred servers are resolved first; non-colours are black. -/
def serverColor (alphaWith : Nat → Rat → Nat) : Server → Color
  | .colour c => getColor alphaWith c 1 false
  | .deferred (some c) => getColor alphaWith c 1 false
  | .deferred none => black
  | .other => black

theorem server_color_fallback_black (f : Nat → Rat → Nat) :
    serverColor f .other = black ∧ serverColor f (.deferred none) = black := ⟨rfl, rfl⟩

theorem server_color_deferred (f : Nat → Rat → Nat) (c : Color) :
    serverColor f (.deferred (some c)) = serverColor f (.colour c) := rfl

/-! ## GetLinkedGradientServer (L99-L116) -/

/-- Follow `href` from `cur`, stopping at the first repeated gradient. -/
def linked (next : Nat → Option Nat) : Nat → List Nat → Nat → List Nat
  | 0, acc, _ => acc
  | fuel + 1, acc, cur =>
    if cur ∈ acc then acc
    else match next cur with
      | none => acc ++ [cur]
      | some n => linked next fuel (acc ++ [cur]) n

theorem linked_nodup (next : Nat → Option Nat) (fuel : Nat) (acc : List Nat) (cur : Nat) (h : acc.Nodup) :
    (linked next fuel acc cur).Nodup := by
  induction fuel generalizing acc cur with
  | zero => exact h
  | succ n ih =>
    simp only [linked]
    split
    · exact h
    · next hc =>
      have : (acc ++ [cur]).Nodup := List.nodup_append.mpr ⟨h, by simp, by simp; intro x hx e; exact hc (e ▸ hx)⟩
      split
      · exact this
      · exact ih _ _ this

theorem linked_cycle_stops : linked (fun n => if n = 1 then some 2 else if n = 2 then some 1 else none) 10 [] 1 = [1, 2] := by
  decide

/-! ## GetStopsImpl (L118-L159), GetStops (L161-L182) -/

/-- A stop: its resolved colour (`none` when the stop colour is not a colour server), opacity,
    offset. Only colour stops are kept. -/
def stopsOf (s : List (Option Color × Rat × Rat)) : List (Color × Rat) :=
  s.filterMap fun (c, _, off) => c.map (·, off)

theorem stops_skip_unresolved (rest : List (Option Color × Rat × Rat)) (o off : Rat) :
    stopsOf ((none, o, off) :: rest) = stopsOf rest := by simp [stopsOf]

theorem stops_count_le (s : List (Option Color × Rat × Rat)) : (stopsOf s).length ≤ s.length := by
  simp [stopsOf]; exact List.length_filterMap_le _ _

/-- Stops come from the first gradient of the chain that yields any. -/
def firstStops {α : Type} : List (List α) → List α
  | [] => []
  | [] :: rest => firstStops rest
  | (x :: xs) :: _ => x :: xs

theorem first_stops_own {α : Type} (x : α) (xs : List α) (rest : List (List α)) :
    firstStops ((x :: xs) :: rest) = x :: xs := rfl

theorem first_stops_inherited {α : Type} (rest : List (List α)) : firstStops ([] :: rest) = firstStops rest := rfl

/-! ## GetGradientStopOffset (L201-L216), ToSkColorF (L218-L228), GetColorInterpolation (L238-L247) -/

inductive Offset where
  | nan | negInf | posInf
  | number (v : Rat)
  | percent (v : Rat)

def clamp01 (v : Rat) : Rat := min (max v 0) 1

def stopOffset : Offset → Rat
  | .nan | .negInf => 0
  | .posInf => 1
  | .number v => clamp01 v
  | .percent v => clamp01 (v / 100)

theorem stop_offset_range (o : Offset) : 0 ≤ stopOffset o ∧ stopOffset o ≤ 1 := by
  cases o <;> simp only [stopOffset, clamp01] <;> (try decide +kernel) <;>
    (rw [Rat.min_def, Rat.max_def]; split <;> split <;> grind)

theorem stop_offset_percent : stopOffset (.percent 50) = 1 / 2 := by decide +kernel

theorem to_color_f_length {α β : Type} (f : α → β) (cs : List α) : (cs.map f).length = cs.length := by simp

inductive Interp where
  | auto | sRGB | linearRGB | inherit
  deriving DecidableEq

def colorInterpolation : Interp → Interp
  | .linearRGB => .linearRGB
  | _ => .sRGB

theorem color_interpolation_map :
    colorInterpolation .auto = .sRGB ∧ colorInterpolation .linearRGB = .linearRGB ∧
    colorInterpolation .inherit = .sRGB := ⟨rfl, rfl, rfl⟩

/-! ## CreateLinearGradient (L249-L410) -/

/-- Attribute inheritance: the first gradient in the chain that specifies it, else the default. -/
def firstSpecified {α : Type} (chain : List (Option α)) (dflt : α) : α :=
  (chain.findSome? id).getD dflt

theorem first_specified_own {α : Type} (a d : α) (rest : List (Option α)) :
    firstSpecified (some a :: rest) d = a := rfl

theorem first_specified_default {α : Type} (d : α) : firstSpecified ([] : List (Option α)) d = d := rfl

inductive Spread where
  | pad | reflect | repeat
  deriving DecidableEq

inductive Tile where
  | clamp | mirror | repeat
  deriving DecidableEq

def tileMode : Spread → Tile
  | .reflect => .mirror
  | .repeat => .repeat
  | .pad => .clamp

inductive Shader where
  | transparent
  | solid (c : Color)
  | gradient (tile : Tile) (stops : Nat)
  deriving DecidableEq

def linearShader (finite : Bool) (spread : Spread) (stops : List Color) : Shader :=
  if !finite then .transparent
  else match stops with
    | [] => .transparent
    | [c] => .solid c
    | cs => .gradient (tileMode spread) cs.length

theorem linear_no_stops (s : Spread) : linearShader true s [] = .transparent := rfl

theorem linear_one_stop (s : Spread) (c : Color) : linearShader true s [c] = .solid c := rfl

theorem linear_non_finite (s : Spread) (cs : List Color) : linearShader false s cs = .transparent := rfl

theorem linear_spread_tiles (a b : Color) :
    linearShader true .reflect [a, b] = .gradient .mirror 2 ∧ linearShader true .pad [a, b] = .gradient .clamp 2 := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  let f := "src/Svg.Model/Services/PaintingService.cs"
  [ ⟨``get_color_ignored_opacity, .impl, s, f, "L26-L34", ["painting.SpecifyingPaint"], "Ignored opacity keeps the alpha."⟩,
    ⟨``get_color_keeps_rgb, .impl, s, f, "L26-L34", ["painting.SpecifyingPaint"], "Opacity only changes alpha."⟩,
    ⟨``server_color_fallback_black, .impl, s, f, "L36-L49", ["painting.SpecifyingPaint"], "Non-colour servers give black."⟩,
    ⟨``server_color_deferred, .impl, s, f, "L36-L49", ["painting.SpecifyingPaint"], "Deferred servers resolve first."⟩,
    ⟨``linked_nodup, .impl, s, f, "L99-L116", ["pservers.LinearGradients"], "Gradient chains have no repeats."⟩,
    ⟨``linked_cycle_stops, .impl, s, f, "L99-L116", ["pservers.LinearGradients"], "href cycles stop the chain."⟩,
    ⟨``stops_skip_unresolved, .impl, s, f, "L118-L159", ["pservers.GradientStops"], "Unresolved stop colours are skipped."⟩,
    ⟨``stops_count_le, .impl, s, f, "L118-L159", ["pservers.GradientStops"], "At most one colour per stop."⟩,
    ⟨``first_stops_own, .impl, s, f, "L161-L182", ["pservers.GradientStops"], "Own stops win."⟩,
    ⟨``first_stops_inherited, .impl, s, f, "L161-L182", ["pservers.GradientStops"], "Stopless gradients inherit stops."⟩,
    ⟨``stop_offset_range, .impl, s, f, "L201-L216", ["pservers.GradientStops"], "Stop offsets clamp to [0, 1]."⟩,
    ⟨``stop_offset_percent, .impl, s, f, "L201-L216", ["pservers.GradientStops"], "Percent offsets are divided by 100."⟩,
    ⟨``to_color_f_length, .impl, s, f, "L218-L228", ["pservers.GradientStops"], "Colour conversion keeps the count."⟩,
    ⟨``color_interpolation_map, .impl, s, f, "L238-L247", ["painting.ColorInterpolationProperties"], "auto means sRGB."⟩,
    ⟨``first_specified_own, .impl, s, f, "L249-L410", ["pservers.LinearGradients"], "Own attributes win."⟩,
    ⟨``first_specified_default, .impl, s, f, "L249-L410", ["pservers.LinearGradients"], "Unspecified attributes default."⟩,
    ⟨``linear_no_stops, .impl, s, f, "L249-L410", ["pservers.GradientStops"], "No stops paint nothing."⟩,
    ⟨``linear_one_stop, .impl, s, f, "L249-L410", ["pservers.GradientStops"], "One stop paints a solid colour."⟩,
    ⟨``linear_non_finite, .impl, s, f, "L249-L410", ["pservers.LinearGradients"], "Non-finite vectors paint nothing."⟩,
    ⟨``linear_spread_tiles, .impl, s, f, "L249-L410", ["pservers.LinearGradients"], "spreadMethod picks the tile mode."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingGradientStops
