import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — colour arithmetic for CSS filter colours

  `Clamp`, `HueToRgb`, `CreateColorFromHsl` (CSS Color 3 §4.2.4 HSL→RGB algorithm),
  `FromHex`, `TryParseHexByte`, `TryParseCssHexColorWithAlpha` (`#rgba` / `#rrggbbaa`).
  Floats are rationals; `ToByte` is `Math.Round` (half to even) of the value clamped to `[0, 255]`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssColorMath

/-- `Clamp(value, min, max)`. -/
def clamp (v lo hi : Rat) : Rat := if v < lo then lo else if v > hi then hi else v

theorem clamp_bounds (v lo hi : Rat) (h : lo ≤ hi) : lo ≤ clamp v lo hi ∧ clamp v lo hi ≤ hi := by
  unfold clamp; split <;> (try split) <;> grind

theorem clamp_identity_in_range (v lo hi : Rat) (h1 : lo ≤ v) (h2 : v ≤ hi) : clamp v lo hi = v := by
  unfold clamp; split <;> (try split) <;> grind

/-- `Math.Round` (banker's rounding). -/
def roundEven (x : Rat) : Int :=
  let f := x.floor
  let d := x - f
  if d < 1 / 2 then f else if 1 / 2 < d then f + 1 else if f % 2 = 0 then f else f + 1

def toByte (v : Rat) : Int := roundEven (clamp v 0 255)

/-- `HueToRgb(p, q, t)`. -/
def hueToRgb (p q t0 : Rat) : Rat :=
  let t1 := if t0 < 0 then t0 + 1 else t0
  let t := if t1 > 1 then t1 - 1 else t1
  if t < 1 / 6 then p + (q - p) * 6 * t
  else if t < 1 / 2 then q
  else if t < 2 / 3 then p + (q - p) * (2 / 3 - t) * 6
  else p

/-- Each channel lies between `p` and `q` (for the `t ∈ [-1, 2]` the HSL algorithm passes). -/
theorem hue_to_rgb_between (p q t : Rat) (hpq : p ≤ q) (ht1 : -1 ≤ t) (ht2 : t ≤ 2) :
    p ≤ hueToRgb p q t ∧ hueToRgb p q t ≤ q := by
  have hqp : 0 ≤ q - p := by grind
  unfold hueToRgb
  simp only
  generalize ht : (if (if t < 0 then t + 1 else t) > 1 then (if t < 0 then t + 1 else t) - 1
    else (if t < 0 then t + 1 else t)) = u
  have hu0 : 0 ≤ u := by subst ht; split <;> split <;> grind
  have hu1 : u ≤ 1 := by subst ht; split <;> split <;> grind
  split
  · rename_i h
    have a := Rat.mul_nonneg hqp (show (0 : Rat) ≤ 6 * u by grind)
    have b := Rat.mul_le_mul_of_nonneg_left (show 6 * u ≤ 1 by grind) hqp
    constructor <;> grind
  · split
    · exact ⟨hpq, by grind⟩
    · split
      · rename_i h1 h2
        have a := Rat.mul_nonneg hqp (show (0 : Rat) ≤ (2 / 3 - u) * 6 by grind)
        have b := Rat.mul_le_mul_of_nonneg_left (show (2 / 3 - u) * 6 ≤ 1 by grind) hqp
        constructor <;> grind
      · exact ⟨by grind, hpq⟩

/-- `CreateColorFromHsl`: `(r, g, b, a)`. -/
def fromHsl (hueDeg sat light : Rat) (alpha : Nat) : Int × Int × Int × Nat :=
  let h0 := hueDeg - 360 * ((hueDeg / 360).floor : Rat)   -- normalised into [0, 360)
  let h := h0 / 360
  let s := clamp sat 0 1
  let l := clamp light 0 1
  if s ≤ 0 then
    let g := toByte (l * 255)
    (g, g, g, alpha)
  else
    let q := if l < 1 / 2 then l * (1 + s) else l + s - l * s
    let p := 2 * l - q
    (toByte (hueToRgb p q (h + 1 / 3) * 255), toByte (hueToRgb p q h * 255),
      toByte (hueToRgb p q (h - 1 / 3) * 255), alpha)

/-- Zero saturation is achromatic: the three channels are equal; the alpha byte is carried through. -/
theorem zero_saturation_gray (hue s l : Rat) (a : Nat) (hs : s ≤ 0) :
    ∃ g, fromHsl hue s l a = (g, g, g, a) := by
  have : clamp s 0 1 ≤ 0 := by unfold clamp; split <;> (try split) <;> grind
  exact ⟨toByte (clamp l 0 1 * 255), by simp only [fromHsl, this, ite_true]⟩

theorem alpha_carried (hue s l : Rat) (a : Nat) : (fromHsl hue s l a).2.2.2 = a := by
  simp only [fromHsl]; split <;> rfl

theorem hsl_vectors :
    fromHsl 0 1 (1 / 2) 255 = (255, 0, 0, 255) ∧ fromHsl 120 1 (1 / 2) 255 = (0, 255, 0, 255) ∧
    fromHsl (-120) 1 (1 / 2) 7 = (0, 0, 255, 7) ∧ fromHsl 0 0 (1 / 2) 255 = (128, 128, 128, 255) := by
  decide +kernel

/-! ## Hex colours -/

/-- `FromHex`. -/
def fromHex (c : Char) : Int :=
  if '0' ≤ c ∧ c ≤ '9' then (c.toNat - '0'.toNat : Nat)
  else if 'a' ≤ c ∧ c ≤ 'f' then (c.toNat - 'a'.toNat + 10 : Nat)
  else if 'A' ≤ c ∧ c ≤ 'F' then (c.toNat - 'A'.toNat + 10 : Nat)
  else -1

/-- Every hex digit (either case) decodes to its value. -/
theorem from_hex_digits : ∀ d : Fin 16,
    fromHex ("0123456789abcdef".toList[d]!) = d ∧ fromHex ("0123456789ABCDEF".toList[d]!) = d := by
  decide

theorem from_hex_rejects : fromHex 'g' = -1 ∧ fromHex ' ' = -1 ∧ fromHex '#' = -1 ∧ fromHex 'G' = -1 := by decide

/-- `TryParseHexByte`. -/
def hexByte (hi lo : Char) : Option Nat :=
  let h := fromHex hi
  let l := fromHex lo
  if h < 0 ∨ l < 0 then none else some (h.toNat * 16 + l.toNat)

theorem hex_byte_range (hi lo : Char) (b : Nat) (h : hexByte hi lo = some b) : b < 256 := by
  simp only [hexByte] at h
  split at h
  · simp at h
  · simp only [Option.some.injEq] at h
    subst h
    have h1 : fromHex hi ≤ 15 := by unfold fromHex; repeat' split <;> grind [Char.le_def, Char.toNat]
    have h2 : fromHex lo ≤ 15 := by unfold fromHex; repeat' split <;> grind [Char.le_def, Char.toNat]
    omega

/-- `TryParseCssHexColorWithAlpha` (`#rgba` expands each nibble `n` to `17 n`). -/
def hexWithAlpha (s : List Char) : Option (Nat × Nat × Nat × Nat) :=
  match s with
  | ['#', r, g, b, a] =>
    let n := [fromHex r, fromHex g, fromHex b, fromHex a]
    if n.any (· < 0) then none
    else some ((fromHex r).toNat * 17, (fromHex g).toNat * 17, (fromHex b).toNat * 17, (fromHex a).toNat * 17)
  | ['#', r1, r2, g1, g2, b1, b2, a1, a2] =>
    match hexByte r1 r2, hexByte g1 g2, hexByte b1 b2, hexByte a1 a2 with
    | some r, some g, some b, some a => some (r, g, b, a)
    | _, _, _, _ => none
  | _ => none

theorem hex_vectors :
    hexWithAlpha "#f00c".toList = some (255, 0, 0, 204) ∧
    hexWithAlpha "#11223344".toList = some (17, 34, 51, 68) ∧
    hexWithAlpha "#fff".toList = none ∧ hexWithAlpha "#ggg0".toList = none := by
  decide

/-- Short form: each channel is the nibble times 17 (`0x0`…`0xF` ↦ `0x00`…`0xFF`). -/
theorem short_hex_expands (r g b a : Fin 16) :
    hexWithAlpha ['#', "0123456789abcdef".toList[r]!, "0123456789abcdef".toList[g]!,
      "0123456789abcdef".toList[b]!, "0123456789abcdef".toList[a]!] =
      some (r.val * 17, g.val * 17, b.val * 17, a.val * 17) := by
  have hr := (from_hex_digits r).1
  have hg := (from_hex_digits g).1
  have hb := (from_hex_digits b).1
  have ha := (from_hex_digits a).1
  simp only [hexWithAlpha, hr, hg, hb, ha]
  simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``clamp_bounds, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L306-L314", [], "Clamp stays within [min, max]."⟩,
    ⟨``clamp_identity_in_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L306-L314", [], "Clamp leaves in-range values unchanged."⟩,
    ⟨``hue_to_rgb_between, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L268-L296", [],
      "HueToRgb yields a channel between p and q."⟩,
    ⟨``zero_saturation_gray, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L242-L266", [],
      "Zero saturation yields an achromatic colour."⟩,
    ⟨``alpha_carried, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L242-L266", [], "CreateColorFromHsl carries the alpha byte through."⟩,
    ⟨``hsl_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L242-L266", [],
      "hsl(0,100%,50%) is red, hsl(120,…) green, hsl(-120,…) wraps to blue, zero saturation is gray."⟩,
    ⟨``from_hex_digits, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L388-L406", [], "FromHex decodes every hex digit in either case."⟩,
    ⟨``from_hex_rejects, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L388-L406", [], "FromHex rejects non-hex characters."⟩,
    ⟨``hex_byte_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L374-L386", [], "TryParseHexByte yields a byte."⟩,
    ⟨``hex_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L331-L369", [], "#rgba and #rrggbbaa parse; other lengths and non-hex fail."⟩,
    ⟨``short_hex_expands, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L331-L369", [],
      "Short #rgba expands each nibble n to 17n."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssColorMath
