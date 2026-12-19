import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — compressed streams and percent-encoded `data:` URLs

  * `GetCompressionKind` / `Decompress`: SVG 1.1 G.3 requires gzip (RFC 1952) *and* deflate
    (RFC 1951/1950) encoded streams to be decoded. A stream is gzip when it starts with the magic
    `1F 8B`, zlib-wrapped deflate when its two-byte header is a valid RFC 1950 header (CM = 8,
    CINFO ≤ 7, FDICT clear, header check divisible by 31), and raw deflate otherwise.
  * `PercentDecode`: RFC 2397 — the payload of a non-base64 `data:` URL is percent-encoded octets.
    Modelled over ASCII input (other characters are UTF-8 encoded in C#).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceDecoding

inductive Kind | gzip | zlib | rawDeflate
  deriving DecidableEq, Repr

/-- `GetCompressionKind` on the first two bytes. -/
def classify (b0 b1 : Nat) : Kind :=
  if b0 = 0x1f ∧ b1 = 0x8b then .gzip
  else if b0 % 16 = 8 ∧ b0 / 16 ≤ 7 ∧ (b1 / 32) % 2 = 0 ∧ (b0 * 256 + b1) % 31 = 0 then .zlib
  else .rawDeflate

theorem gzip_magic_is_gzip : classify 0x1f 0x8b = .gzip := by decide

/-- A zlib classification implies a well-formed RFC 1950 header (deflate method, valid check). -/
theorem zlib_header_well_formed (b0 b1 : Nat) (h : classify b0 b1 = .zlib) :
    b0 % 16 = 8 ∧ b0 / 16 ≤ 7 ∧ (b0 * 256 + b1) % 31 = 0 := by
  unfold classify at h
  split at h
  · simp at h
  · split at h
    · rename_i hz; exact ⟨hz.1, hz.2.1, hz.2.2.2⟩
    · simp at h

/-- No gzip stream is mistaken for zlib: its first byte has compression method 15, not 8. -/
theorem gzip_never_zlib (b1 : Nat) : classify 0x1f b1 ≠ .zlib := by
  unfold classify; split <;> simp

/-- The headers written by common zlib encoders (levels 0-1, default, 7-9) are recognised. -/
theorem standard_zlib_headers :
    classify 0x78 0x01 = .zlib ∧ classify 0x78 0x5e = .zlib ∧ classify 0x78 0x9c = .zlib ∧
    classify 0x78 0xda = .zlib ∧ classify 0x78 0x9d = .rawDeflate := by
  decide

/-- `TryHexValue`. -/
def hexVal (c : Char) : Option Nat :=
  if '0' ≤ c ∧ c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c ∧ c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if 'A' ≤ c ∧ c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

/-- `PercentDecode` (ASCII model): `%HH` becomes one octet; a malformed escape is kept. -/
def decode : List Char → List Nat
  | [] => []
  | '%' :: h :: l :: rest =>
    match hexVal h, hexVal l with
    | some a, some b => (a * 16 + b) :: decode rest
    | _, _ => '%'.toNat :: decode (h :: l :: rest)
  | c :: rest => c.toNat :: decode rest

def hexDigit (n : Nat) : Char := "0123456789ABCDEF".toList.getD n '0'

theorem hex_val_digit : ∀ n, n < 16 → hexVal (hexDigit n) = some n := by decide

/-- Percent-encode every octet. -/
def encode : List Nat → List Char
  | [] => []
  | b :: rest => '%' :: hexDigit (b / 16) :: hexDigit (b % 16) :: encode rest

/-- Decoding inverts percent-encoding for every octet string. -/
theorem decode_encode : ∀ bytes : List Nat, (∀ b ∈ bytes, b < 256) → decode (encode bytes) = bytes := by
  intro bytes
  induction bytes with
  | nil => intro _; rfl
  | cons b rest ih =>
    intro h
    have hb : b < 256 := h b (by simp)
    have h1 := hex_val_digit (b / 16) (by omega)
    have h2 := hex_val_digit (b % 16) (by omega)
    simp only [encode, decode, h1, h2]
    rw [ih (fun x hx => h x (by simp [hx]))]
    congr 1; omega

/-- `%3C`/`%22`/`%3E` decode to `<`, `"`, `>`, and a malformed escape is kept literally. -/
theorem percent_decode_vectors :
    decode "%3Csvg%22%3E".toList = "<svg\">".toList.map Char.toNat ∧
    decode "100%zz".toList = "100%zz".toList.map Char.toNat ∧
    decode "%C3%A9".toList = [0xC3, 0xA9] := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  [ ⟨``gzip_magic_is_gzip, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L32-L61", ["conform.ConformingSVGViewers#10"],
      "GetCompressionKind recognises the gzip magic 1F 8B."⟩,
    ⟨``zlib_header_well_formed, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L32-L61", ["conform.ConformingSVGViewers#10"],
      "A stream classified as zlib has a well-formed RFC 1950 header (CM = 8, CINFO <= 7, check % 31 = 0)."⟩,
    ⟨``gzip_never_zlib, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L32-L61", ["conform.ConformingSVGViewers#10"],
      "gzip and zlib classifications are disjoint."⟩,
    ⟨``standard_zlib_headers, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L32-L77", ["conform.ConformingSVGViewers#10", "conform.ConformingSVGViewers"],
      "Standard zlib headers are decoded as deflate; others fall back to raw deflate."⟩,
    ⟨``decode_encode, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L79-L115", ["linking.IRIReference"],
      "PercentDecode inverts percent-encoding of any octet string (RFC 2397 data: URLs)."⟩,
    ⟨``percent_decode_vectors, .impl, s, "src/Svg.Model/Services/SvgService.cs", "L79-L115", ["linking.IRIReference"],
      "PercentDecode vectors: escapes decode, malformed escapes are kept."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceDecoding
