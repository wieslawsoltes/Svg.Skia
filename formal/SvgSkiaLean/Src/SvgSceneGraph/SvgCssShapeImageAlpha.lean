import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgCssShapeImageSampler.cs — image shapes from PNG alpha

  Both `TryCreateAlphaPath` overloads (pixels whose alpha is strictly above the clamped threshold
  form runs; identical runs on consecutive rows merge into one rectangle), `FindRun`,
  `TryDecodeAlpha`, `TryDecodePngAlpha` (8-bit non-interlaced PNG only), `TryGetPixelAlpha`,
  `TryGetTransparentGray`, `TryGetTransparentColor`, `IsChunkType` and `Paeth`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgCssShapeImageAlpha

/-- `TryCreateAlphaPath(byte[])`: undecodable data gives no path. -/
def fromEncoded (decoded : Option (Nat × Nat)) (build : Nat × Nat → Bool) : Bool :=
  match decoded with
  | some d => build d
  | none => false

theorem from_encoded_undecodable (b : Nat × Nat → Bool) : fromEncoded none b = false := rfl

/-- Threshold clamping and strict comparison (`shape-image-threshold`). -/
def threshold (t : Rat) : Rat := max 0 (min 1 t)

def included (alpha : Nat) (t : Rat) : Bool := decide (threshold t * 255 < alpha)

theorem included_strict : included 0 0 = false ∧ included 1 0 = true := by decide +kernel

theorem threshold_range (t : Rat) : 0 ≤ threshold t ∧ threshold t ≤ 1 := by
  unfold threshold
  constructor
  · rw [Rat.max_def]; split <;> grind
  · rw [Rat.max_def, Rat.min_def]; split <;> split <;> grind

/-- Row runs `[start, end)` of included pixels. -/
def rowRuns : List Bool → Nat → Option Nat → List (Nat × Nat)
  | [], x, start => match start with | some s => [(s, x)] | none => []
  | b :: bs, x, start =>
    if b then rowRuns bs (x + 1) (start.or (some x))
    else (match start with | some s => [(s, x)] | none => []) ++ rowRuns bs (x + 1) none

theorem row_runs_vector : rowRuns [true, true, false, true] 0 none = [(0, 2), (3, 4)] := rfl

/-- The area guard: positive box, positive size and enough alpha samples. -/
def areaOk (boxW boxH : Rat) (w h len : Nat) : Bool := decide (0 < boxW) && decide (0 < boxH) && w > 0 && h > 0 && w * h ≤ len

theorem area_short_buffer : areaOk 1 1 2 2 3 = false := by decide +kernel

/-- `FindRun`: identical start and end. -/
def findRun (runs : List (Nat × Nat)) (r : Nat × Nat) : Option Nat := runs.findIdx? (· = r)

theorem find_run_vector : findRun [(0, 2), (3, 4)] (3, 4) = some 1 ∧ findRun [(0, 2)] (0, 3) = none := by decide

/-- `TryDecodeAlpha`: missing data cannot be decoded. -/
def decodeAlpha (data : Option (List Nat)) (png : List Nat → Bool) : Bool := match data with | some d => png d | none => false

theorem decode_alpha_null (p : List Nat → Bool) : decodeAlpha none p = false := rfl

/-- `TryDecodePngAlpha`: signature, sizes and supported formats. -/
def signature : List Nat := [137, 80, 78, 71, 13, 10, 26, 10]

def pngOk (data : List Nat) (w h bitDepth interlace : Nat) (idat : Nat) (colorType : Nat) : Bool :=
  data.take 8 == signature && w > 0 && h > 0 && bitDepth == 8 && interlace == 0 && idat > 0 && [0, 2, 3, 4, 6].contains colorType

theorem png_sixteen_bit (d : List Nat) : pngOk d 1 1 16 0 1 6 = false := by simp [pngOk]

theorem png_interlaced (d : List Nat) : pngOk d 1 1 8 1 1 6 = false := by simp [pngOk]

/-- `TryGetPixelAlpha` per colour type. -/
def pixelAlpha (colorType : Nat) (pixel : List Nat) (paletteSize : Nat) (trns : Option (List Nat)) : Option Nat :=
  match colorType with
  | 0 => some (if trns.map (·.take 1) == some (pixel.take 1) then 0 else 255)
  | 2 => some (if trns.map (·.take 3) == some (pixel.take 3) then 0 else 255)
  | 3 => let i := pixel.headD 0
      if i < paletteSize then some ((trns.bind (·[i]?)).getD 255) else none
  | 4 => pixel[1]?
  | 6 => pixel[3]?
  | _ => none

theorem pixel_alpha_rgba : pixelAlpha 6 [1, 2, 3, 77] 0 none = some 77 := rfl

theorem pixel_alpha_palette_range : pixelAlpha 3 [5] 4 none = none := rfl

theorem pixel_alpha_palette_opaque : pixelAlpha 3 [1] 4 (some [0]) = some 255 := rfl

/-- `TryGetTransparentGray` / `TryGetTransparentColor`: 16-bit values above 255 are ignored. -/
def be16 (hi lo : Nat) : Nat := hi * 256 + lo

def transparentGray (t : Option (List Nat)) : Option Nat :=
  match t with
  | some (hi :: lo :: _) => if be16 hi lo ≤ 255 then some (be16 hi lo) else none
  | _ => none

theorem transparent_gray_short : transparentGray (some [0]) = none := rfl

theorem transparent_gray_vector : transparentGray (some [0, 7]) = some 7 ∧ transparentGray (some [1, 0]) = none := by decide

def transparentColor (t : Option (List Nat)) : Option (Nat × Nat × Nat) :=
  match t with
  | some (r1 :: r2 :: g1 :: g2 :: b1 :: b2 :: _) =>
    if be16 r1 r2 ≤ 255 ∧ be16 g1 g2 ≤ 255 ∧ be16 b1 b2 ≤ 255 then some (be16 r1 r2, be16 g1 g2, be16 b1 b2) else none
  | _ => none

theorem transparent_color_vector : transparentColor (some [0, 1, 0, 2, 0, 3]) = some (1, 2, 3) := by decide

/-- `IsChunkType`. -/
def chunkType (data : List Char) (name : List Char) : Bool := data.take 4 == name

theorem chunk_type_vector : chunkType "IDATxxxx".toList "IDAT".toList = true := by decide

/-- `Paeth`: the predictor closest to `left + up - upLeft`, ties to left then up. -/
def paeth (a b c : Int) : Int :=
  let p := a + b - c
  let pa := (p - a).natAbs
  let pb := (p - b).natAbs
  let pc := (p - c).natAbs
  if pa ≤ pb ∧ pa ≤ pc then a else if pb ≤ pc then b else c

theorem paeth_one_of (a b c : Int) : paeth a b c = a ∨ paeth a b c = b ∨ paeth a b c = c := by
  unfold paeth; dsimp only; split
  · exact Or.inl rfl
  · split
    · exact Or.inr (Or.inl rfl)
    · exact Or.inr (Or.inr rfl)

theorem paeth_vectors : paeth 10 20 10 = 20 ∧ paeth 10 10 10 = 10 ∧ paeth 0 0 100 = 0 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgCssShapeImageSampler"
  let f := "src/Svg.SceneGraph/SvgCssShapeImageSampler.cs"
  [ ⟨``from_encoded_undecodable, .impl, s, f, "L13-L22", [], "Undecodable images give no shape."⟩,
    ⟨``included_strict, .impl, s, f, "L24-L106", [], "Pixels are inside only above the threshold."⟩,
    ⟨``threshold_range, .impl, s, f, "L24-L106", [], "The threshold is clamped to [0, 1]."⟩,
    ⟨``row_runs_vector, .impl, s, f, "L24-L106", [], "Included pixels form row runs."⟩,
    ⟨``area_short_buffer, .impl, s, f, "L24-L106", [], "Short alpha buffers are rejected."⟩,
    ⟨``find_run_vector, .impl, s, f, "L110-L121", [], "Runs match by start and end."⟩,
    ⟨``decode_alpha_null, .impl, s, f, "L123-L134", [], "Missing image data is not decoded."⟩,
    ⟨``png_sixteen_bit, .impl, s, f, "L136-L289", [], "Only 8-bit PNG is decoded."⟩,
    ⟨``png_interlaced, .impl, s, f, "L136-L289", [], "Interlaced PNG is not decoded."⟩,
    ⟨``pixel_alpha_rgba, .impl, s, f, "L342-L399", [], "RGBA pixels use their alpha byte."⟩,
    ⟨``pixel_alpha_palette_range, .impl, s, f, "L342-L399", [], "Palette indexes must exist."⟩,
    ⟨``pixel_alpha_palette_opaque, .impl, s, f, "L342-L399", [], "Palette entries without tRNS are opaque."⟩,
    ⟨``transparent_gray_short, .impl, s, f, "L401-L417", [], "Short tRNS chunks give no transparent gray."⟩,
    ⟨``transparent_gray_vector, .impl, s, f, "L401-L417", [], "16-bit transparent gray is read big-endian."⟩,
    ⟨``transparent_color_vector, .impl, s, f, "L419-L443", [], "Transparent colours are read big-endian."⟩,
    ⟨``chunk_type_vector, .impl, s, f, "L458-L464", [], "Chunk types compare four bytes."⟩,
    ⟨``paeth_one_of, .impl, s, f, "L466-L478", [], "Paeth picks one of its neighbours."⟩,
    ⟨``paeth_vectors, .impl, s, f, "L466-L478", [], "Paeth picks the closest predictor."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgCssShapeImageAlpha
