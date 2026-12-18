import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgPaintServerFactory.cs — colour values and paint serialisation

  Hex colours take 3, 4, 6 or 8 digits (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`); `rgb()`
  components are numbers or percentages clamped to 0-255; alpha is a number or percentage
  clamped to `[0, 1]` (default opaque); hues accept `deg`, `grad`, `rad` and `turn`; `hsl()`
  and `hwb()` follow the CSS Color conversion formulas (SVG 1.1 §4.2 `<color>`, CSS Color 4).
  Paint servers serialise to their keyword, `#RRGGBB[AA]`, a colour name, or `url(#id)`.

  Channel arithmetic is on rationals before rounding; strings are character lists.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValues

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

/-! ## Hex colours (L294-L343, L903-L942) -/

/-- `FromHex` (L924-L942). -/
def fromHex (c : Char) : Option Nat :=
  if '0' ≤ c ∧ c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'A' ≤ c ∧ c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else if 'a' ≤ c ∧ c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else none

theorem from_hex_examples : fromHex '9' = some 9 ∧ fromHex 'b' = some 11 ∧ fromHex 'F' = some 15 ∧ fromHex 'g' = none := by
  decide

/-- `TryParseHexByte` (L903-L917). -/
def hexByte (hi lo : Char) : Option Nat :=
  match fromHex hi, fromHex lo with
  | some h, some l => some (h * 16 + l)
  | _, _ => none

theorem hex_byte_examples : hexByte 'f' 'f' = some 255 ∧ hexByte '8' '0' = some 128 ∧ hexByte 'x' '0' = none := by decide

/-- `TryParseHexColor`: `(a, r, g, b)`. -/
def parseHex : Str → Option (Nat × Nat × Nat × Nat)
  | ['#', r, g, b] => do let r ← fromHex r; let g ← fromHex g; let b ← fromHex b; pure (255, r * 17, g * 17, b * 17)
  | ['#', r, g, b, a] => do
    let r ← fromHex r; let g ← fromHex g; let b ← fromHex b; let a ← fromHex a; pure (a * 17, r * 17, g * 17, b * 17)
  | ['#', r1, r2, g1, g2, b1, b2] => do
    let r ← hexByte r1 r2; let g ← hexByte g1 g2; let b ← hexByte b1 b2; pure (255, r, g, b)
  | ['#', r1, r2, g1, g2, b1, b2, a1, a2] => do
    let r ← hexByte r1 r2; let g ← hexByte g1 g2; let b ← hexByte b1 b2; let a ← hexByte a1 a2; pure (a, r, g, b)
  | _ => none

theorem parse_hex_examples :
    parseHex "#f00".toList = some (255, 255, 0, 0) ∧ parseHex "#0f08".toList = some (136, 0, 255, 0) ∧
    parseHex "#FF000080".toList = some (128, 255, 0, 0) ∧ parseHex "#12345".toList = none ∧
    parseHex "#ggg".toList = none ∧ parseHex "f00f".toList = none := by decide

/-! ## Numeric helpers (L705-L803, L878-L901) -/

/-- `Clamp` (L893-L901). -/
def clamp (v lo hi : Rat) : Rat := if v < lo then lo else if v > hi then hi else v

theorem clamp_range (v lo hi : Rat) (h : lo ≤ hi) : lo ≤ clamp v lo hi ∧ clamp v lo hi ≤ hi := by
  unfold clamp; split <;> (try split) <;> grind

inductive F where
  | finite (v : Rat)
  | nan | posInf | negInf

/-- `IsFinite` (L878-L881). -/
def isFinite : F → Bool
  | .finite _ => true
  | _ => false

theorem is_finite_examples : isFinite (.finite 1) = true ∧ isFinite .nan = false ∧ isFinite .negInf = false := ⟨rfl, rfl, rfl⟩

/-- `TryParseCssRgbComponent` before rounding: percentages scale to 255; both clamp. -/
def rgbComponent (isPercent : Bool) (v : F) : Option Rat :=
  match v with
  | .finite x => some (clamp (if isPercent then x * 255 / 100 else x) 0 255)
  | _ => none

theorem rgb_component_examples :
    rgbComponent true (.finite 100) = some 255 ∧ rgbComponent false (.finite 300) = some 255 ∧
    rgbComponent false (.finite (-5)) = some 0 ∧ rgbComponent false .nan = none := by decide +kernel

/-- `TryParseCssAlpha` before rounding; a missing alpha is opaque. -/
def alphaValue : Option (Bool × F) → Option Rat
  | none => some 255
  | some (isPercent, .finite x) => some (clamp (if isPercent then x / 100 else x) 0 1 * 255)
  | some _ => none

theorem alpha_examples :
    alphaValue none = some 255 ∧ alphaValue (some (true, .finite 50)) = some (255 / 2) ∧
    alphaValue (some (false, .finite 2)) = some 255 ∧ alphaValue (some (false, .posInf)) = none := by decide +kernel

/-- `TryParseCssHue`: unit suffix and its multiplier (`rad` uses `180/π`, a parameter). -/
inductive HueUnit where
  | deg | grad | rad | turn | none
  deriving DecidableEq

def hueUnit (s : Str) : HueUnit :=
  let l := lower s
  if l.reverse.take 3 = "ged".toList then .deg
  else if l.reverse.take 4 = "darg".toList then .grad
  else if l.reverse.take 3 = "dar".toList then .rad
  else if l.reverse.take 4 = "nrut".toList then .turn
  else .none

def hueDegrees (radFactor : Rat) (u : HueUnit) (x : Rat) : Rat :=
  match u with
  | .grad => x * (9 / 10)
  | .rad => x * radFactor
  | .turn => x * 360
  | _ => x

theorem hue_unit_examples :
    hueUnit "200grad".toList = .grad ∧ hueUnit "1RAD".toList = .rad ∧ hueUnit "0.5turn".toList = .turn ∧
    hueUnit "120".toList = .none := by decide
theorem hue_degrees_examples (r : Rat) : hueDegrees r .turn (1 / 2) = 180 ∧ hueDegrees r .grad 200 = 180 := by
  constructor <;> simp only [hueDegrees] <;> decide +kernel

/-- `TryParseCssPercentage01`: a percentage is required; the value clamps to `[0, 1]`. -/
def percentage01 (hasPercent : Bool) (v : F) : Option Rat :=
  if !hasPercent then none
  else match v with
    | .finite x => some (clamp (x / 100) 0 1)
    | _ => none

theorem percentage01_examples :
    percentage01 false (.finite 50) = none ∧ percentage01 true (.finite 150) = some 1 ∧
    percentage01 true (.finite 50) = some (1 / 2) := by decide +kernel

/-! ## HSL and HWB (L805-L876) -/

/-- `HueToRgb` (L848-L876). -/
def hueToRgb (p q t : Rat) : Rat :=
  let t := if t < 0 then t + 1 else t
  let t := if t > 1 then t - 1 else t
  if t < 1 / 6 then p + (q - p) * 6 * t
  else if t < 1 / 2 then q
  else if t < 2 / 3 then p + (q - p) * (2 / 3 - t) * 6
  else p

theorem hue_to_rgb_plateau (p q : Rat) : hueToRgb p q (1 / 3) = q ∧ hueToRgb p q (5 / 6) = p := by
  have a1 : ¬ (1 / 3 : Rat) < 0 := by decide +kernel
  have a2 : ¬ (1 / 3 : Rat) > 1 := by decide +kernel
  have a3 : ¬ (1 / 3 : Rat) < 1 / 6 := by decide +kernel
  have a4 : (1 / 3 : Rat) < 1 / 2 := by decide +kernel
  have b1 : ¬ (5 / 6 : Rat) < 0 := by decide +kernel
  have b2 : ¬ (5 / 6 : Rat) > 1 := by decide +kernel
  have b3 : ¬ (5 / 6 : Rat) < 1 / 6 := by decide +kernel
  have b4 : ¬ (5 / 6 : Rat) < 1 / 2 := by decide +kernel
  have b5 : ¬ (5 / 6 : Rat) < 2 / 3 := by decide +kernel
  constructor
  · simp only [hueToRgb, a1, a2, a3, a4, ite_false, ite_true]
  · simp only [hueToRgb, b1, b2, b3, b4, b5, ite_false]

/-- `CreateColorFromHsl` on a hue fraction `h ∈ [0, 1)` (channels in `[0, 1]`). -/
def hsl (h s l : Rat) : Rat × Rat × Rat :=
  if s = 0 then (l, l, l)
  else
    let q := if l < 1 / 2 then l * (1 + s) else l + s - l * s
    let p := 2 * l - q
    (hueToRgb p q (h + 1 / 3), hueToRgb p q h, hueToRgb p q (h - 1 / 3))

theorem hsl_examples :
    hsl 0 1 (1 / 2) = (1, 0, 0) ∧ hsl (1 / 3) 1 (1 / 2) = (0, 1, 0) ∧ hsl (1 / 5) 0 (1 / 4) = (1 / 4, 1 / 4, 1 / 4) := by
  decide +kernel

/-- `CreateColorFromHwb`: whiteness plus blackness of at least 1 is a grey. -/
def hwb (pure : Rat × Rat × Rat) (w b : Rat) : Rat × Rat × Rat :=
  if w + b ≥ 1 then let g := w / (w + b); (g, g, g)
  else let k := 1 - w - b; (pure.1 * k + w, pure.2.1 * k + w, pure.2.2 * k + w)

theorem hwb_examples (c : Rat × Rat × Rat) :
    hwb c 1 1 = (1 / 2, 1 / 2, 1 / 2) ∧ hwb (1, 0, 0) 0 0 = (1, 0, 0) ∧ hwb (1, 0, 0) (1 / 4) 0 = (1, 1 / 4, 1 / 4) := by
  have h1 : (1 : Rat) ≤ 1 + 1 := by decide +kernel
  have h2 : (1 : Rat) / (1 + 1) = 1 / 2 := by decide +kernel
  refine ⟨?_, ?_, ?_⟩
  · simp only [hwb, ge_iff_le, h1, ite_true, h2]
  · decide +kernel
  · decide +kernel

/-! ## Functional colours (L345-L416) -/

/-- A colour function: content, three parsed components and the alpha must all succeed. -/
def colorFunction {C : Type} (content : Option (List Str × Option Str)) (component : Str → Option Rat)
    (alpha : Option Str → Option Rat) (make : Rat → Rat → Rat → Rat → C) : Option C :=
  match content with
  | some ([c1, c2, c3], a) => do
    let x ← component c1; let y ← component c2; let z ← component c3; let al ← alpha a
    pure (make x y z al)
  | _ => none

theorem color_function_needs_three {C : Type} (p : Str → Option Rat) (a : Option Str → Option Rat)
    (m : Rat → Rat → Rat → Rat → C) (x y : Str) (al : Option Str) :
    colorFunction (some ([x, y], al)) p a m = none := rfl

theorem color_function_bad_component {C : Type} (a : Option Str → Option Rat) (m : Rat → Rat → Rat → Rat → C)
    (x y z : Str) (al : Option Str) : colorFunction (some ([x, y, z], al)) (fun _ => none) a m = none := rfl

theorem rgb_function_example :
    colorFunction (some (["1".toList, "2".toList, "3".toList], none)) (fun _ => some 7) (fun _ => some 255)
      (fun r g b a => (r, g, b, a)) = some (7, 7, 7, 255) := rfl

/-- `TryParseCssFunctionalColor`: rgb, then hsl, then hwb. -/
def functional {C : Type} (rgb hslC hwbC : Option C) : Option C := rgb <|> hslC <|> hwbC

theorem functional_order {C : Type} (a : C) (h w : Option C) : functional (some a) h w = some a := rfl
theorem functional_fallback {C : Type} (w : Option C) : functional none none w = w := by
  cases w <;> rfl

/-! ## Serialisation (L93-L168, L944-L984) -/

def hexDigit (n : Nat) : Char := if n < 10 then Char.ofNat (48 + n) else Char.ofNat (55 + n)

def hex2 (n : Nat) : Str := [hexDigit (n / 16 % 16), hexDigit (n % 16)]

/-- `FormatHexColor`: `#RRGGBB`, or `#RRGGBBAA` when not opaque. -/
def formatHex (r g b a : Nat) : Str := '#' :: hex2 r ++ hex2 g ++ hex2 b ++ (if a = 255 then [] else hex2 a)

theorem format_hex_examples :
    formatHex 255 0 128 255 = "#FF0080".toList ∧ formatHex 255 0 128 128 = "#FF008080".toList := by decide

/-- `IsSystemColor`: named colours that are SVG system colours or System.Drawing aliases. -/
def isSystemColor (named : Bool) (isSvgSystem : Bool) (name : Str) : Bool :=
  named && (isSvgSystem || ["control".toList, "desktop".toList, "info".toList, "menubar".toList,
    "hottrack".toList, "controltext".toList, "menuhighlight".toList].contains (lower name))

theorem system_color_examples :
    isSystemColor true false "Desktop".toList = true ∧ isSystemColor false true "x".toList = false ∧
    isSystemColor true false "red".toList = false := by decide

inductive Paint where
  | keyword (k : Str)
  | serializedSolid (r g b a : Nat)
  | colour (r g b a : Nat) (system : Bool) (name : Str)
  | deferred (text : Str)
  | context (text : Str)
  | server (id : Str)
  | null

/-- `ConvertTo(string)`. -/
def convertTo : Paint → Str
  | .keyword k => k
  | .serializedSolid r g b a => formatHex r g b a
  | .colour r g b a sys name => if a ≠ 255 ∨ sys then formatHex r g b a else name
  | .deferred t => t
  | .context t => t
  | .server id => "url(#".toList ++ id ++ ")".toList
  | .null => "none".toList

theorem convert_to_examples :
    convertTo (.colour 255 0 0 255 false "red".toList) = "red".toList ∧
    convertTo (.colour 255 0 0 128 false "red".toList) = "#FF000080".toList ∧
    convertTo (.server "g".toList) = "url(#g)".toList ∧ convertTo .null = "none".toList := by decide

/-- `CanConvertFrom` / `CanConvertTo` / `ConvertFrom`: strings are handled here. -/
def handlesString (isString : Bool) (base : Bool) : Bool := isString || base

theorem handles_string (b : Bool) : handlesString true b = true := by simp [handlesString]
theorem other_types_use_base (b : Bool) : handlesString false b = b := by simp [handlesString]

def convertFrom {α : Type} (isString : Bool) (create base : α) : α := if isString then create else base
theorem convert_from_string {α : Type} (c b : α) : convertFrom true c b = c ∧ convertFrom false c b = b := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPaintServerFactory"
  let f := "src/Svg.Custom/Painting/SvgPaintServerFactory.cs"
  let r := ["types.BasicDataTypes"]
  [ ⟨``convert_from_string, .impl, s, f, "L93-L99", r, "Strings are parsed as paint."⟩,
    ⟨``handles_string, .impl, s, f, "L101-L109", r, "Strings can be converted from."⟩,
    ⟨``other_types_use_base, .impl, s, f, "L111-L119", r, "Other types use the base converter."⟩,
    ⟨``functional_order, .impl, s, f, "L345-L350", r, "rgb wins over hsl and hwb."⟩,
    ⟨``convert_to_examples, .impl, s, f, "L121-L168", ["painting.SpecifyingPaint"], "Paint serialisation forms."⟩,
    ⟨``parse_hex_examples, .impl, s, f, "L294-L343", r, "Hex colours take 3, 4, 6 or 8 digits."⟩,
    ⟨``functional_fallback, .impl, s, f, "L345-L350", r, "rgb, hsl and hwb are tried in order."⟩,
    ⟨``rgb_function_example, .impl, s, f, "L352-L372", r, "rgb() needs three components."⟩,
    ⟨``color_function_needs_three, .impl, s, f, "L374-L394", r, "hsl() needs three components."⟩,
    ⟨``color_function_bad_component, .impl, s, f, "L396-L416", r, "hwb() rejects bad components."⟩,
    ⟨``rgb_component_examples, .impl, s, f, "L705-L723", r, "rgb components clamp to 0-255."⟩,
    ⟨``alpha_examples, .impl, s, f, "L725-L748", r, "Alpha defaults to opaque and clamps."⟩,
    ⟨``hue_unit_examples, .impl, s, f, "L750-L783", r, "Hue units are recognised."⟩,
    ⟨``hue_degrees_examples, .impl, s, f, "L750-L783", r, "Hue units convert to degrees."⟩,
    ⟨``percentage01_examples, .impl, s, f, "L785-L803", r, "Saturation needs a percentage."⟩,
    ⟨``hsl_examples, .impl, s, f, "L805-L829", r, "HSL converts to RGB."⟩,
    ⟨``hwb_examples, .impl, s, f, "L831-L846", r, "HWB mixes white and black."⟩,
    ⟨``hue_to_rgb_plateau, .impl, s, f, "L848-L876", r, "HueToRgb plateaus at q and p."⟩,
    ⟨``is_finite_examples, .impl, s, f, "L878-L881", r, "NaN and infinities are rejected."⟩,
    ⟨``clamp_range, .impl, s, f, "L893-L901", r, "Clamp stays in range."⟩,
    ⟨``hex_byte_examples, .impl, s, f, "L903-L917", r, "Two hex digits make a byte."⟩,
    ⟨``from_hex_examples, .impl, s, f, "L924-L942", r, "Hex digits in both cases."⟩,
    ⟨``system_color_examples, .impl, s, f, "L944-L973", ["types.BasicDataTypes"], "System colour detection."⟩,
    ⟨``format_hex_examples, .impl, s, f, "L975-L984", r, "Hex output drops opaque alpha."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValues
