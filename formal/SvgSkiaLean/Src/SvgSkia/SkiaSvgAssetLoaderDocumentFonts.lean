import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs — @font-face loading and WOFF 1.0 → SFNT conversion.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderDocumentFonts

/-- Big-endian 32-bit write (`WriteUInt32BigEndian`) as four bytes. -/
def write32 (v : Nat) : List Nat := [v / 2 ^ 24 % 256, v / 2 ^ 16 % 256, v / 2 ^ 8 % 256, v % 256]

/-- `ReadUInt32BigEndian` (`b0<<24 | b1<<16 | b2<<8 | b3`; disjoint bit ranges, so OR = sum). -/
def read32 : List Nat → Nat
  | [b0, b1, b2, b3] => b0 * 2 ^ 24 + b1 * 2 ^ 16 + b2 * 2 ^ 8 + b3
  | _ => 0

theorem big_endian_round_trip (v : Nat) (h : v < 2 ^ 32) : read32 (write32 v) = v := by
  simp only [write32, read32]; omega

/-- `WoffSignature = 0x774F4646` is ASCII `wOFF`. -/
theorem woff_signature_ascii : write32 0x774F4646 = ['w'.toNat, 'O'.toNat, 'F'.toNat, 'F'.toNat] := by decide

/-- `GetEntrySelector(n)` = ⌊log₂ n⌋ (SFNT table directory search fields). -/
def esLoop (n : Nat) : Nat → Nat → Nat → Nat
  | 0, e, _ => e
  | fuel + 1, e, p => if p * 2 ≤ n then esLoop n fuel (e + 1) (p * 2) else e

def entrySelector (n : Nat) : Nat := esLoop n n 0 1

theorem entry_selector_examples :
    entrySelector 1 = 0 ∧ entrySelector 10 = 3 ∧ entrySelector 16 = 4 ∧ entrySelector 31 = 4 := by decide

/-- Per-table validation performed by `TryConvertWoffToSfnt`. -/
def tableAccepted (fileLen offset compLen origLen : Nat) : Bool :=
  decide (compLen ≤ origLen) && decide (offset + compLen ≤ fileLen) && decide (origLen < 2 ^ 31)

/-- MEMORY DEFECT (decompression amplification): a 64-byte WOFF containing one 6-byte compressed
    table may declare `originalLength = 2³¹ − 1`; it passes validation and the decoder allocates a
    2 GiB `MemoryStream` capacity / `byte[]` — ≈ 3.5·10⁸× amplification, no cap. -/
theorem woff_table_amplification_unbounded :
    tableAccepted 64 44 6 (2 ^ 31 - 1) = true ∧ (2 ^ 31 - 1) / 6 > 350000000 := by decide

/-- `Align4` in 32-bit two's complement overflows for large running totals:
    `(v + 3) & ~3` with `v = 2³¹ − 2` wraps negative (`new byte[negative]` throws). -/
def wrap32 (v : Int) : Int := (v + 2 ^ 31) % 2 ^ 32 - 2 ^ 31

theorem align4_int_overflow : wrap32 ((2 ^ 31 - 2) + 3) < 0 := by decide

/-- Exact Align4 (no overflow) rounds up to a multiple of 4 by at most 3. -/
theorem align4_exact (v : Nat) : (v + 3) / 4 * 4 % 4 = 0 ∧ v ≤ (v + 3) / 4 * 4 ∧ (v + 3) / 4 * 4 < v + 4 := by
  omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoaderDocumentFonts"
  [
    ⟨``big_endian_round_trip, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L878-L905", ["fonts.FontFaceElement", "element.font-face"],
      "Big-endian 32-bit read/write round-trip."⟩,
    ⟨``woff_signature_ascii, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L20-L20", ["fonts.FontFaceSrcElement"],
      "WOFF signature constant is ASCII wOFF."⟩,
    ⟨``entry_selector_examples, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L862-L873", [],
      "GetEntrySelector computes floor(log2 numTables)."⟩,
    ⟨``woff_table_amplification_unbounded, .memory, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L578-L660", ["fonts.FontFaceElement"],
      "MEMORY DEFECT: WOFF originalLength is uncapped (2 GiB allocation from a 64-byte font)."⟩,
    ⟨``align4_int_overflow, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L622-L630", [],
      "DEFECT: Align4/outputLength accumulate in int and can overflow."⟩,
    ⟨``align4_exact, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L622-L630", [],
      "Align4 rounds up to the next multiple of 4."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderDocumentFonts
