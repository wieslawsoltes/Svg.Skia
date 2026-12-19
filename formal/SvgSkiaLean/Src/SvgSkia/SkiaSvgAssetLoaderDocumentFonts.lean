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

/-- Before the fix (#607) this check was the only one: a 64-byte WOFF with one 6-byte compressed
    table could declare `originalLength = 2³¹ − 1` and the decoder allocated 2 GiB up front. -/
theorem woff_unchecked_amplification :
    tableAccepted 64 44 6 (2 ^ 31 - 1) = true ∧ (2 ^ 31 - 1) / 6 > 350000000 := by decide

/-- `Align4` on `long` values (no wrap-around). -/
def align4 (v : Nat) : Nat := (v + 3) / 4 * 4

theorem align4_exact (v : Nat) : align4 v % 4 = 0 ∧ v ≤ align4 v ∧ align4 v < v + 4 := by
  unfold align4; omega

/-- `MaxWoffSfntLength` (64 MiB). -/
def maxSfnt : Nat := 64 * 1024 * 1024

/-- Fixed (#607, was MEMORY DEFECT): the decoded size is accumulated table by table, before any table
    is inflated, and rejected as soon as it exceeds the cap. -/
def checkedSize (cap : Nat) : Nat → List Nat → Option Nat
  | acc, [] => some acc
  | acc, o :: os => let a := align4 (acc + o); if a > cap then none else checkedSize cap a os

/-- Every accepted font decodes to at most the cap, and no table is longer than the decoded size. -/
theorem checked_size_bound (cap acc : Nat) (os : List Nat) (r : Nat) (hacc : acc ≤ cap)
    (h : checkedSize cap acc os = some r) : r ≤ cap ∧ acc ≤ r ∧ ∀ o ∈ os, o ≤ r := by
  induction os generalizing acc with
  | nil => simp [checkedSize] at h; subst h; simp [hacc]
  | cons o os ih =>
    simp only [checkedSize] at h
    split at h
    · simp at h
    · rename_i hle
      have ha := (align4_exact (acc + o)).2.1
      obtain ⟨h1, h2, h3⟩ := ih _ (by omega) h
      refine ⟨h1, by omega, ?_⟩
      intro x hx
      rcases List.mem_cons.mp hx with rfl | hx
      · omega
      · exact h3 x hx

/-- The 64-byte font that used to allocate 2 GiB is now rejected. -/
theorem woff_bomb_rejected : checkedSize maxSfnt (align4 28) [2 ^ 31 - 1] = none := by
  decide +kernel

/-- With the cap below `2³¹`, every size handed to `new byte[(int)…]` fits a 32-bit int. -/
theorem checked_size_fits_int (acc : Nat) (os : List Nat) (r : Nat) (hacc : acc ≤ maxSfnt)
    (h : checkedSize maxSfnt acc os = some r) : r < 2 ^ 31 := by
  have := (checked_size_bound maxSfnt acc os r hacc h).1
  unfold maxSfnt at this; omega

/-- Inflation reads exactly the declared length: shorter or longer streams are rejected. -/
def inflateAccepted (declared produced : Nat) : Bool := produced == declared

theorem checked_size_bound_impl (cap acc : Nat) (os : List Nat) (r : Nat) (hacc : acc ≤ cap)
    (h : checkedSize cap acc os = some r) : r ≤ cap := (checked_size_bound cap acc os r hacc h).1

theorem inflate_exact (d p : Nat) : inflateAccepted d p = true ↔ p = d := by
  simp [inflateAccepted]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoaderDocumentFonts"
  [
    ⟨``big_endian_round_trip, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L911-L938", ["fonts.FontFaceElement", "element.font-face"],
      "Big-endian 32-bit read/write round-trip."⟩,
    ⟨``woff_signature_ascii, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L20-L20", ["fonts.FontFaceSrcElement"],
      "WOFF signature constant is ASCII wOFF."⟩,
    ⟨``entry_selector_examples, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L895-L906", [],
      "GetEntrySelector computes floor(log2 numTables)."⟩,
    ⟨``woff_unchecked_amplification, .memory, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L584-L674", ["fonts.FontFaceElement"],
      "Witness: the per-table checks alone allowed a 2 GiB allocation from a 64-byte font."⟩,
    ⟨``checked_size_bound, .memory, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L584-L674", ["fonts.FontFaceElement"],
      "Fixed (#607): decoded WOFF fonts never exceed MaxWoffSfntLength (64 MiB)."⟩,
    ⟨``checked_size_bound_impl, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L584-L674", [],
      "The size cap is checked before any table is inflated."⟩,
    ⟨``woff_bomb_rejected, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L584-L674", [],
      "The former 2 GiB bomb is rejected."⟩,
    ⟨``checked_size_fits_int, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L885-L888", [],
      "Fixed (#607): Align4 accumulates in long and every accepted size fits an int."⟩,
    ⟨``inflate_exact, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L676-L724", [],
      "Inflation accepts exactly the declared table length."⟩,
    ⟨``align4_exact, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs", "L885-L888", [],
      "Align4 rounds up to the next multiple of 4."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderDocumentFonts
