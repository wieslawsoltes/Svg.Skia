import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgCssShapeImageSampler.cs — quantified laws

  General statements about run lookup, PNG colour-type handling, tRNS decoding and chunk-type
  matching that hold for every input.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgCssShapeImageSamplerDepth

/-- `FindRun`: index of the first run with exactly the given start and end, else `none` (`-1`). -/
def findRun : List (Int × Int) → Int → Int → Option Nat
  | [], _, _ => none
  | r :: rs, s, e => if r.1 = s ∧ r.2 = e then some 0 else (findRun rs s e).map (· + 1)

/-- A found index always points at a run with the requested bounds; `none` means no such run. -/
theorem find_run_sound (runs : List (Int × Int)) (s e : Int) :
    (∀ i, findRun runs s e = some i → runs[i]? = some (s, e)) ∧
    (findRun runs s e = none → (s, e) ∉ runs) := by
  induction runs with
  | nil => simp [findRun]
  | cons r rs ih =>
    obtain ⟨ih1, ih2⟩ := ih
    by_cases h : r.1 = s ∧ r.2 = e
    · obtain ⟨r1, r2⟩ := r
      simp only at h
      obtain ⟨rfl, rfl⟩ := h
      simp [findRun]
    · refine ⟨?_, ?_⟩
      · intro i hi
        simp only [findRun, h, ↓reduceIte, Option.map_eq_some_iff] at hi
        obtain ⟨j, hj, rfl⟩ := hi
        simpa using ih1 j hj
      · intro hn
        simp only [findRun, h, ↓reduceIte, Option.map_eq_none_iff] at hn
        intro hm
        rcases List.mem_cons.mp hm with he | he
        · exact h (by subst he; simp)
        · exact ih2 hn he

/-- PNG colour type → bytes per pixel (8-bit samples); unsupported types give 0. -/
def bytesPerPixel : Nat → Nat
  | 0 => 1 | 2 => 3 | 3 => 1 | 4 => 2 | 6 => 4 | _ => 0

/-- `TryGetBytesPerPixel` succeeds exactly for the five PNG colour types, with at most 4 bytes. -/
theorem bytes_per_pixel_accepts_png_types (c : Nat) :
    (0 < bytesPerPixel c ↔ c = 0 ∨ c = 2 ∨ c = 3 ∨ c = 4 ∨ c = 6) ∧ bytesPerPixel c ≤ 4 := by
  rcases c with _ | _ | _ | _ | _ | _ | _ | c <;> simp [bytesPerPixel]

/-- Big-endian 16-bit read used by the tRNS helpers. -/
def be16 (hi lo : Nat) : Nat := hi * 256 + lo

/-- `TryGetTransparentGray`: needs two bytes and a value that fits a byte. -/
def transparentGray (t : Option (List Nat)) : Option Nat :=
  match t with
  | some (hi :: lo :: _) => if be16 hi lo > 255 then none else some (be16 hi lo)
  | _ => none

/-- A transparent gray key is found only for a tRNS of ≥ 2 bytes whose value fits a byte; with
    byte-sized entries the high byte is then zero. -/
theorem transparent_gray_fits_byte (t : Option (List Nat)) (g : Nat)
    (h : transparentGray t = some g) :
    g ≤ 255 ∧ ∃ hi lo rest, t = some (hi :: lo :: rest) ∧ hi = 0 ∧ g = lo := by
  unfold transparentGray at h
  split at h
  · rename_i hi lo rest
    split at h
    · simp at h
    · simp only [Option.some.injEq] at h
      subst h
      unfold be16 at *
      refine ⟨by omega, hi, lo, rest, rfl, by omega, by omega⟩
  · simp at h

/-- `TryGetTransparentColor`: needs six bytes and three values that each fit a byte. -/
def transparentColor (t : Option (List Nat)) : Option (Nat × Nat × Nat) :=
  match t with
  | some (r0 :: r1 :: g0 :: g1 :: b0 :: b1 :: _) =>
    if be16 r0 r1 > 255 ∨ be16 g0 g1 > 255 ∨ be16 b0 b1 > 255 then none
    else some (be16 r0 r1, be16 g0 g1, be16 b0 b1)
  | _ => none

/-- A colour key is returned only when every channel fits in a byte. -/
theorem transparent_color_channels_fit (t : Option (List Nat)) (r g b : Nat)
    (h : transparentColor t = some (r, g, b)) : r ≤ 255 ∧ g ≤ 255 ∧ b ≤ 255 := by
  unfold transparentColor at h
  split at h
  · split at h
    · simp at h
    · rename_i hn
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl, rfl⟩ := h
      omega
  · simp at h

/-- `TryGetPixelAlpha` (sample bytes of the pixel are given; `paletteSize` is `palette.Length / 3`). -/
def pixelAlpha (colorType : Nat) (px : List Nat) (palette : Option Nat) (t : Option (List Nat)) :
    Option Nat :=
  match colorType with
  | 0 => some (match transparentGray t with
      | some g => if px.headD 0 = g then 0 else 255
      | none => 255)
  | 2 => some (match transparentColor t with
      | some (r, g, b) => if px.headD 0 = r ∧ px.getD 1 0 = g ∧ px.getD 2 0 = b then 0 else 255
      | none => 255)
  | 3 => match palette with
      | none => none
      | some n =>
        let i := px.headD 0
        if i ≥ n then none else some (match t with
          | some tr => if i < tr.length then tr.getD i 255 else 255
          | none => 255)
  | 4 => some (px.getD 1 0)
  | 6 => some (px.getD 3 0)
  | _ => none

/-- Alpha lookup fails exactly for unsupported colour types and for palette images without a
    palette or with an out-of-range index; gray/RGB keys only produce alpha 0 or 255. -/
theorem pixel_alpha_failure_cases (c : Nat) (px : List Nat) (p : Option Nat) (t : Option (List Nat)) :
    (pixelAlpha c px p t = none ↔
      (c ≠ 0 ∧ c ≠ 2 ∧ c ≠ 3 ∧ c ≠ 4 ∧ c ≠ 6) ∨ (c = 3 ∧ (p = none ∨ ∃ n, p = some n ∧ px.headD 0 ≥ n))) ∧
    ((c = 0 ∨ c = 2) → ∀ a, pixelAlpha c px p t = some a → a = 0 ∨ a = 255) := by
  refine ⟨?_, ?_⟩
  · rcases c with _ | _ | _ | _ | _ | _ | _ | c
    all_goals simp only [pixelAlpha]
    all_goals try simp
    · cases p with
      | none => simp
      | some n => split <;> simp_all
  · rintro (rfl | rfl) a ha
    · simp only [pixelAlpha, Option.some.injEq] at ha
      split at ha <;> (try split at ha) <;> omega
    · simp only [pixelAlpha, Option.some.injEq] at ha
      split at ha <;> (try split at ha) <;> omega

/-- `IsChunkType`: the four bytes at `offset` equal the four-character chunk type. -/
def isChunkType (data : Nat → Nat) (off : Nat) (ty : List Nat) : Bool :=
  data off == ty.getD 0 0 && data (off + 1) == ty.getD 1 0 &&
    data (off + 2) == ty.getD 2 0 && data (off + 3) == ty.getD 3 0

/-- A chunk matches exactly when its four-byte window equals the (four-letter) type name. -/
theorem is_chunk_type_window (data : Nat → Nat) (off a b c d : Nat) :
    isChunkType data off [a, b, c, d] = true ↔
      [data off, data (off + 1), data (off + 2), data (off + 3)] = [a, b, c, d] := by
  simp [isChunkType, Bool.and_eq_true, and_assoc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgCssShapeImageSampler"
  let f := "src/Svg.SceneGraph/SvgCssShapeImageSampler.cs"
  [ ⟨``find_run_sound, .impl, s, f, "L110-L121", [], "FindRun returns the index of a run with the requested bounds, or -1 when none exists."⟩,
    ⟨``bytes_per_pixel_accepts_png_types, .impl, s, f, "L291-L303", [], "Bytes per pixel are positive exactly for the PNG colour types 0, 2, 3, 4, 6."⟩,
    ⟨``pixel_alpha_failure_cases, .impl, s, f, "L342-L399", [], "Pixel alpha fails only for unknown types or bad palette indexes; colour keys give 0 or 255."⟩,
    ⟨``transparent_gray_fits_byte, .impl, s, f, "L401-L417", [], "A transparent gray key is read only from ≥2 tRNS bytes and fits a byte."⟩,
    ⟨``transparent_color_channels_fit, .impl, s, f, "L419-L443", [], "A transparent colour key is read only when every channel fits a byte."⟩,
    ⟨``is_chunk_type_window, .impl, s, f, "L458-L464", [], "A chunk type matches exactly when its four-byte window equals the type name."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgCssShapeImageSamplerDepth
