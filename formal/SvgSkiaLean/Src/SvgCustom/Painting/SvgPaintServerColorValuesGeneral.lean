import SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValues

/-!
  # src/Svg.Custom/Painting/SvgPaintServerFactory.cs — colour values, general theorems

  `SvgPaintServerColorValues.lean` models the colour parsers and the hex serialiser with worked
  examples. These theorems hold for every input:

  * hex digits: `FromHex` decodes every digit `FormatHexColor` writes, and never yields more than 15;
    `TryParseHexByte` round-trips every byte and never exceeds 255;
  * `TryParseHexColor` parses back exactly what `FormatHexColor` writes, for every colour, so paint
    serialisation is lossless; every channel it returns is a byte;
  * `rgb()` channels, alpha and `[0, 1]` percentages stay in range for every finite input, and
    NaN or infinity is rejected;
  * hue units are linear and agree on a full turn (`360deg = 400grad = 1turn`).
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValuesGeneral

open SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValues

/-! ### Hex digits and bytes -/

/-- `FromHex` decodes every digit that `FormatHexColor` writes. -/
theorem from_hex_digit : ∀ n, n < 16 → fromHex (hexDigit n) = some n := by decide

/-- `TryParseHexByte` reads back every byte written as two hex digits. -/
theorem hex_byte_roundtrip (v : Nat) (hv : v < 256) :
    hexByte (hexDigit (v / 16 % 16)) (hexDigit (v % 16)) = some v := by
  unfold hexByte
  rw [from_hex_digit _ (by omega), from_hex_digit _ (by omega)]
  simp only [Option.some.injEq]
  omega

/-- `FromHex` never yields more than 15. -/
theorem from_hex_lt (c : Char) (v : Nat) (h : fromHex c = some v) : v < 16 := by
  unfold fromHex at h
  have h0 : ('0' : Char).toNat = 48 := rfl
  have hA : ('A' : Char).toNat = 65 := rfl
  have ha : ('a' : Char).toNat = 97 := rfl
  split at h
  · rename_i hc
    have : c.toNat ≤ 57 := Char.le_def.mp hc.2
    simp only [Option.some.injEq] at h
    rw [← h, h0]; omega
  · split at h
    · rename_i _ hc
      have : c.toNat ≤ 70 := Char.le_def.mp hc.2
      simp only [Option.some.injEq] at h
      rw [← h, hA]; omega
    · split at h
      · rename_i _ _ hc
        have : c.toNat ≤ 102 := Char.le_def.mp hc.2
        simp only [Option.some.injEq] at h
        rw [← h, ha]; omega
      · simp at h

/-- `TryParseHexByte` never exceeds 255. -/
theorem hex_byte_lt (hi lo : Char) (v : Nat) (h : hexByte hi lo = some v) : v < 256 := by
  unfold hexByte at h
  split at h
  · rename_i a b ha hb
    simp only [Option.some.injEq] at h
    have := from_hex_lt hi a ha
    have := from_hex_lt lo b hb
    omega
  · simp at h

/-! ### Hex colours -/

/-- `TryParseHexColor` parses back exactly what `FormatHexColor` writes, for every colour:
  paint serialisation is lossless. -/
theorem parse_format_roundtrip (r g b a : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256) (ha : a < 256) :
    parseHex (formatHex r g b a) = some (a, r, g, b) := by
  unfold formatHex hex2
  by_cases h : a = 255
  · subst h
    simp only [ite_true, List.cons_append, List.nil_append, List.append_nil]
    simp [parseHex, hex_byte_roundtrip r hr, hex_byte_roundtrip g hg, hex_byte_roundtrip b hb]
  · simp only [h, ite_false, List.cons_append, List.nil_append]
    simp [parseHex, hex_byte_roundtrip r hr, hex_byte_roundtrip g hg, hex_byte_roundtrip b hb,
      hex_byte_roundtrip a ha]

/-- Every channel `TryParseHexColor` returns is a byte. -/
theorem parse_hex_range (s : Str) (a r g b : Nat) (h : parseHex s = some (a, r, g, b)) :
    a < 256 ∧ r < 256 ∧ g < 256 ∧ b < 256 := by
  unfold parseHex at h
  split at h <;> simp [Option.bind_eq_some_iff] at h
  · obtain ⟨x, hx, y, hy, z, hz, rfl, rfl, rfl, rfl⟩ := h
    have := from_hex_lt _ _ hx; have := from_hex_lt _ _ hy; have := from_hex_lt _ _ hz
    omega
  · obtain ⟨x, hx, y, hy, z, hz, w, hw, rfl, rfl, rfl, rfl⟩ := h
    have := from_hex_lt _ _ hx; have := from_hex_lt _ _ hy; have := from_hex_lt _ _ hz
    have := from_hex_lt _ _ hw
    omega
  · obtain ⟨x, hx, y, hy, z, hz, rfl, rfl, rfl, rfl⟩ := h
    exact ⟨by omega, hex_byte_lt _ _ _ hx, hex_byte_lt _ _ _ hy, hex_byte_lt _ _ _ hz⟩
  · obtain ⟨x, hx, y, hy, z, hz, w, hw, rfl, rfl, rfl, rfl⟩ := h
    exact ⟨hex_byte_lt _ _ _ hw, hex_byte_lt _ _ _ hx, hex_byte_lt _ _ _ hy, hex_byte_lt _ _ _ hz⟩

/-! ### `rgb()` channels, alpha and percentages -/

theorem clamp_unit (v lo hi : Rat) (h : lo ≤ hi) : lo ≤ clamp v lo hi ∧ clamp v lo hi ≤ hi :=
  clamp_range v lo hi h

/-- An `rgb()` channel is in `[0, 255]` for every finite input, percentage or number. -/
theorem rgb_component_range (p : Bool) (v : F) (x : Rat) (h : rgbComponent p v = some x) :
    0 ≤ x ∧ x ≤ 255 := by
  unfold rgbComponent at h
  split at h
  · simp only [Option.some.injEq] at h; rw [← h]; exact clamp_range _ 0 255 (by decide)
  · simp at h

/-- An `rgb()` channel parses exactly when its number is finite (NaN and infinities are rejected). -/
theorem rgb_component_some_iff (p : Bool) (v : F) : (rgbComponent p v).isSome = isFinite v := by
  cases v <;> rfl

theorem clamp01_scaled (v : Rat) : 0 ≤ clamp v 0 1 * 255 ∧ clamp v 0 1 * 255 ≤ 255 := by
  have h := clamp_range v 0 1 (by decide)
  unfold clamp at h ⊢
  split <;> (try split) <;> grind

/-- Alpha is in `[0, 255]` for every finite input and is opaque when omitted. -/
theorem alpha_range (o : Option (Bool × F)) (x : Rat) (h : alphaValue o = some x) : 0 ≤ x ∧ x ≤ 255 := by
  unfold alphaValue at h
  split at h
  · simp only [Option.some.injEq] at h; rw [← h]; decide
  · simp only [Option.some.injEq] at h; rw [← h]; exact clamp01_scaled _
  · simp at h

/-- `TryParseCssPercentage01` yields a value in `[0, 1]`, and only for percentages. -/
theorem percentage01_range (hp : Bool) (v : F) (x : Rat) (h : percentage01 hp v = some x) :
    hp = true ∧ 0 ≤ x ∧ x ≤ 1 := by
  unfold percentage01 at h
  cases hp
  · simp at h
  · simp only [Bool.not_true, Bool.false_eq_true, ite_false] at h
    split at h
    · simp only [Option.some.injEq] at h; rw [← h]; exact ⟨rfl, clamp_range _ 0 1 (by decide)⟩
    · simp at h

/-! ### Hue units -/

/-- Every hue unit is linear in the number. -/
theorem hue_degrees_add (r : Rat) (u : HueUnit) (x y : Rat) :
    hueDegrees r u (x + y) = hueDegrees r u x + hueDegrees r u y := by
  cases u <;> simp only [hueDegrees] <;> grind

/-- A full turn: `360deg = 400grad = 1turn = 360` (unitless numbers are degrees). -/
theorem hue_full_turn (r : Rat) :
    hueDegrees r .deg 360 = 360 ∧ hueDegrees r .grad 400 = 360 ∧ hueDegrees r .turn 1 = 360 ∧
    hueDegrees r .none 360 = 360 := by
  refine ⟨rfl, ?_, ?_, rfl⟩ <;> simp only [hueDegrees] <;> decide +kernel

/-! ### Serialisation and finiteness -/

/-- `IsFinite` holds exactly for finite numbers. -/
theorem is_finite_iff (v : F) : isFinite v = true ↔ ∃ x, v = .finite x := by
  cases v <;> simp [isFinite]

/-- `ConvertTo` writes every serialised solid colour so that `TryParseHexColor` reads back the same
  colour. -/
theorem serialized_solid_roundtrip (r g b a : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256)
    (ha : a < 256) : parseHex (convertTo (.serializedSolid r g b a)) = some (a, r, g, b) :=
  parse_format_roundtrip r g b a hr hg hb ha

/-- A colour that is translucent or a system colour is written as hex and reads back unchanged;
  otherwise its name is written. -/
theorem colour_serialisation (r g b a : Nat) (sys : Bool) (name : Str) (hr : r < 256) (hg : g < 256)
    (hb : b < 256) (ha : a < 256) :
    (a ≠ 255 ∨ sys = true → parseHex (convertTo (.colour r g b a sys name)) = some (a, r, g, b)) ∧
    (a = 255 ∧ sys = false → convertTo (.colour r g b a sys name) = name) := by
  constructor
  · intro h
    simp only [convertTo, h, ite_true]
    exact parse_format_roundtrip r g b a hr hg hb ha
  · rintro ⟨rfl, rfl⟩
    simp [convertTo]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPaintServerFactory"
  let f := "src/Svg.Custom/Painting/SvgPaintServerFactory.cs"
  let r := ["types.BasicDataTypes", "painting.SpecifyingPaint"]
  [ ⟨``from_hex_digit, .impl, s, f, "L924-L942", r, "FromHex decodes every hex digit FormatHexColor writes."⟩,
    ⟨``from_hex_lt, .impl, s, f, "L924-L942", r, "FromHex never yields more than 15."⟩,
    ⟨``hex_byte_roundtrip, .impl, s, f, "L903-L917", r, "TryParseHexByte reads back every byte."⟩,
    ⟨``hex_byte_lt, .impl, s, f, "L903-L917", r, "TryParseHexByte never exceeds 255."⟩,
    ⟨``parse_format_roundtrip, .impl, s, f, "L294-L343", r,
      "TryParseHexColor parses back exactly what FormatHexColor writes, for every colour."⟩,
    ⟨``parse_hex_range, .impl, s, f, "L294-L343", r, "Every channel TryParseHexColor returns is a byte."⟩,
    ⟨``rgb_component_range, .impl, s, f, "L705-L723", r, "rgb() channels stay in 0..255 for every finite input."⟩,
    ⟨``rgb_component_some_iff, .impl, s, f, "L705-L723", r, "rgb() channels parse exactly when finite."⟩,
    ⟨``alpha_range, .impl, s, f, "L725-L748", r, "Alpha stays in 0..255 for every input."⟩,
    ⟨``percentage01_range, .impl, s, f, "L785-L803", r, "Percentages clamp to [0, 1] and are required."⟩,
    ⟨``hue_degrees_add, .impl, s, f, "L750-L783", r, "Hue unit conversion is linear."⟩,
    ⟨``hue_full_turn, .impl, s, f, "L750-L783", r, "360deg, 400grad and 1turn are a full turn."⟩,
    ⟨``is_finite_iff, .impl, s, f, "L878-L881", r, "IsFinite holds exactly for finite numbers."⟩,
    ⟨``serialized_solid_roundtrip, .impl, s, f, "L121-L168", r,
      "ConvertTo writes every serialised solid colour so that it parses back unchanged."⟩,
    ⟨``colour_serialisation, .impl, s, f, "L121-L168", r,
      "Translucent and system colours serialise to hex that parses back; others serialise to their name."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerColorValuesGeneral
