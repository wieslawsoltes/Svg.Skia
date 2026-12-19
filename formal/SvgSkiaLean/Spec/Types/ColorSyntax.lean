import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # SVG 1.1 §4.2 `<color>` and `<icccolor>` syntax, §4.5.20–4.5.21 `SVGColor` / `SVGICCColor`

  ```
  color ::= "#" hexdigit hexdigit hexdigit (hexdigit hexdigit hexdigit)?
          | "rgb(" wsp* integer comma integer comma integer wsp* ")"
          | "rgb(" wsp* integer "%" comma integer "%" comma integer "%" wsp* ")"
          | color-keyword
  icccolor ::= "icc-color(" name (comma-wsp number)+ ")"
  ```
  `#rgb` expands by *replicating* digits (`#fb0` = `#ffbb00`); integer 255 = 100% = `F`/`FF`.
-/

namespace SvgSkiaLean.Spec.Types.ColorSyntax
open SvgSkiaLean.Core.Models.Rat

/-- Value of a hexadecimal digit (`[0-9A-Fa-f]`), on code points. -/
def hexVal (c : Char) : Option Nat :=
  let n := c.toNat
  if 48 ≤ n ∧ n ≤ 57 then some (n - 48)
  else if 97 ≤ n ∧ n ≤ 102 then some (n - 87)
  else if 65 ≤ n ∧ n ≤ 70 then some (n - 55)
  else none

/-- Hex notation `#rgb` / `#rrggbb` to byte channels. -/
def parseHexColor : List Char → Option (Nat × Nat × Nat)
  | ['#', r, g, b] => do
      let r ← hexVal r; let g ← hexVal g; let b ← hexVal b
      pure (r * 16 + r, g * 16 + g, b * 16 + b)
  | ['#', r1, r2, g1, g2, b1, b2] => do
      let r1 ← hexVal r1; let r2 ← hexVal r2; let g1 ← hexVal g1
      let g2 ← hexVal g2; let b1 ← hexVal b1; let b2 ← hexVal b2
      pure (r1 * 16 + r2, g1 * 16 + g2, b1 * 16 + b2)
  | _ => none

theorem hex_val_lt (c : Char) (n : Nat) (h : hexVal c = some n) : n < 16 := by
  simp only [hexVal] at h
  split at h
  · simp at h; omega
  · split at h
    · simp at h; omega
    · split at h
      · simp at h; omega
      · simp at h

/-- The three-digit form is converted by replicating digits, for every digit triple. -/
theorem short_hex_replicates (a b c : Char) :
    parseHexColor ['#', a, b, c] = parseHexColor ['#', a, a, b, b, c, c] := by
  simp only [parseHexColor]
  cases hexVal a <;> cases hexVal b <;> cases hexVal c <;> rfl

/-- Every parsed hex channel is a byte. -/
theorem hex_channels_are_bytes (cs : List Char) (r g b : Nat)
    (h : parseHexColor cs = some (r, g, b)) : r < 256 ∧ g < 256 ∧ b < 256 := by
  unfold parseHexColor at h
  split at h
  all_goals simp only [Option.bind_eq_bind, Option.bind_eq_some_iff, Option.pure_def,
    Option.some.injEq, Prod.mk.injEq, reduceCtorEq] at h
  · obtain ⟨x, hx, y, hy, z, hz, rfl, rfl, rfl⟩ := h
    have := hex_val_lt _ _ hx; have := hex_val_lt _ _ hy; have := hex_val_lt _ _ hz
    omega
  · obtain ⟨x1, hx1, x2, hx2, y1, hy1, y2, hy2, z1, hz1, z2, hz2, rfl, rfl, rfl⟩ := h
    have := hex_val_lt _ _ hx1; have := hex_val_lt _ _ hx2; have := hex_val_lt _ _ hy1
    have := hex_val_lt _ _ hy2; have := hex_val_lt _ _ hz1; have := hex_val_lt _ _ hz2
    omega

/-- Spec examples: `#fb0` = `#ffbb00`, `#FFF` = white, mixed case accepted, bad forms rejected. -/
theorem hex_examples :
    parseHexColor "#fb0".toList = some (255, 187, 0) ∧
    parseHexColor "#ffbb00".toList = some (255, 187, 0) ∧
    parseHexColor "#FFF".toList = some (255, 255, 255) ∧
    parseHexColor "#FfFfFf".toList = some (255, 255, 255) ∧
    parseHexColor "#ff".toList = none ∧ parseHexColor "#ggg".toList = none := by decide

/-- Integer channel of `rgb(i,j,k)`; out-of-gamut values are clipped to `[0,255]` (CSS2). -/
def rgbIntChannel (i : Int) : Nat := (max 0 (min 255 i)).toNat

/-- Percentage channel of `rgb(p%,q%,r%)` as an exact (unrounded) byte value. -/
def rgbPctChannel (p : Rat) : Rat := clamp 0 255 (p * 255 / 100)

theorem rgb_int_channel_range (i : Int) : rgbIntChannel i ≤ 255 := by
  unfold rgbIntChannel; omega

theorem rgb_int_channel_id (i : Int) (h0 : 0 ≤ i) (h1 : i ≤ 255) : (rgbIntChannel i : Int) = i := by
  unfold rgbIntChannel; omega

/-- `255 ≡ 100% ≡ FF`, `0% ≡ 0`, and percentage channels stay within `[0,255]`. -/
theorem rgb_pct_channel_props (p : Rat) :
    rgbPctChannel 100 = 255 ∧ rgbPctChannel 0 = 0 ∧
    0 ≤ rgbPctChannel p ∧ rgbPctChannel p ≤ 255 := by
  refine ⟨?_, ?_, clamp_ge _ _ _, clamp_le (by grind) _⟩ <;>
    simp only [rgbPctChannel, clamp, rmax, rmin] <;> grind

/-- Percentage channels are monotone. -/
theorem rgb_pct_channel_mono {p q : Rat} (h : p ≤ q) : rgbPctChannel p ≤ rgbPctChannel q := by
  simp only [rgbPctChannel, clamp, rmax, rmin]; repeat' split <;> grind

/-- `rgb(255,255,255) = rgb(100%,100%,100%) = #FFF`. -/
theorem white_three_ways :
    (rgbIntChannel 255 : Rat) = rgbPctChannel 100 ∧
    parseHexColor "#FFF".toList = some (rgbIntChannel 255, rgbIntChannel 255, rgbIntChannel 255) := by
  have h255 : rgbIntChannel 255 = 255 := by decide
  refine ⟨?_, by decide⟩
  rw [h255]; simp only [rgbPctChannel, clamp, rmax, rmin]; grind

/-- The RGB start-function `rgb(` is matched case-insensitively. -/
def isRgbStart (cs : List Char) : Bool := (cs.map Char.toLower) == "rgb(".toList

theorem rgb_start_case_insensitive :
    isRgbStart "RGB(".toList = true ∧ isRgbStart "rGb(".toList = true ∧
    isRgbStart "rgba".toList = false := by decide

/-- `SVGColor.SVG_COLORTYPE_*` and `<icccolor>` model. -/
inductive ColorType | rgb | rgbIcc | currentColor
  deriving Repr, DecidableEq

def ColorType.code : ColorType → Nat | .rgb => 1 | .rgbIcc => 2 | .currentColor => 3

/-- `icc-color(name, c1, …, cn)`: a profile name and at least one component. -/
structure IccColor where
  profile : String
  first : Rat
  rest : List Rat

/-- `SVGICCColor.colors` (an `SVGNumberList`) is never empty. -/
def IccColor.colors (c : IccColor) : List Rat := c.first :: c.rest

theorem icc_colors_nonempty (c : IccColor) : 0 < c.colors.length := by
  simp [IccColor.colors]

theorem color_type_codes :
    [ColorType.rgb, .rgbIcc, .currentColor].map ColorType.code = [1, 2, 3] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Types"
  let a := "spec:types.html#BasicDataTypes"
  [ ⟨``short_hex_replicates, .spec, s, a, "-", ["types.BasicDataTypes"],
      "#rgb expands to #rrggbb by replicating digits, for every digit triple."⟩,
    ⟨``hex_channels_are_bytes, .spec, s, a, "-", ["color.ColorIntroduction#1", "types.BasicDataTypes"],
      "Hex colors always produce byte channels."⟩,
    ⟨``hex_examples, .spec, s, a, "-", ["types.BasicDataTypes"],
      "#fb0 = #ffbb00; #FFF is white; malformed hex is rejected."⟩,
    ⟨``rgb_int_channel_range, .spec, s, a, "-", ["types.BasicDataTypes"],
      "Integer rgb() channels are clipped into [0,255]."⟩,
    ⟨``rgb_int_channel_id, .spec, s, a, "-", ["types.BasicDataTypes"],
      "In-gamut integer channels are unchanged."⟩,
    ⟨``rgb_pct_channel_props, .spec, s, a, "-", ["types.BasicDataTypes"],
      "100% maps to 255, 0% to 0, all percentages into [0,255]."⟩,
    ⟨``rgb_pct_channel_mono, .spec, s, a, "-", ["types.BasicDataTypes"],
      "Percentage channels are monotone."⟩,
    ⟨``white_three_ways, .spec, s, a, "-", ["color.ColorIntroduction#1", "types.BasicDataTypes", "color.ColorProperty"],
      "rgb(255,255,255) = rgb(100%,100%,100%) = #FFF."⟩,
    ⟨``rgb_start_case_insensitive, .spec, s, a, "-", ["types.BasicDataTypes"],
      "The rgb( start function is case-insensitive."⟩,
    ⟨``icc_colors_nonempty, .spec, s, "spec:types.html#InterfaceSVGICCColor", "-",
      ["types.InterfaceSVGICCColor", "types.BasicDataTypes"],
      "icc-color(name, c+) always carries at least one component."⟩,
    ⟨``color_type_codes, .spec, s, "spec:types.html#InterfaceSVGColor", "-",
      ["types.InterfaceSVGColor"], "SVG_COLORTYPE_* codes are 1..3."⟩ ]

end SvgSkiaLean.Spec.Types.ColorSyntax
