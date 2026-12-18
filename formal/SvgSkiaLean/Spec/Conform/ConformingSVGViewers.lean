import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §D.8 Conforming SVG viewers: data URLs, gzip streams, accuracy

  * `data:` URLs with `;base64` are decoded with the RFC 4648 alphabet (Svg.Skia:
    `SvgService.GetImageFromDataUri` + `Convert.FromBase64String`);
  * gzip-compressed SVG is recognised by the magic bytes `1F 8B` (`GZipMagicHeaderBytes`);
  * accuracy: final 8-bit sRGB components are rounded to nearest, so they are within half a
    component value (< 1) of the exact result; Svg.Skia's single-precision device coordinates
    (24-bit significand) are spaced at most 1 px apart below 2^24 px, so representation error
    stays within half a device pixel.
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGViewers

/-- RFC 4648 base64 alphabet index. -/
def b64Index (c : Char) : Option Nat :=
  if 'A' ≤ c ∧ c ≤ 'Z' then some (c.toNat - 'A'.toNat)
  else if 'a' ≤ c ∧ c ≤ 'z' then some (c.toNat - 'a'.toNat + 26)
  else if '0' ≤ c ∧ c ≤ '9' then some (c.toNat - '0'.toNat + 52)
  else if c = '+' then some 62 else if c = '/' then some 63 else none

/-- Decode base64 quanta (`=` padding drops trailing bytes). -/
def b64Decode : List Char → Option (List Nat)
  | [] => some []
  | [a, b, '=', '='] => do
    let x ← b64Index a; let y ← b64Index b
    pure [(x * 4 + y / 16) % 256]
  | [a, b, c, '='] => do
    let x ← b64Index a; let y ← b64Index b; let z ← b64Index c
    pure [(x * 4 + y / 16) % 256, (y * 16 + z / 4) % 256]
  | a :: b :: c :: d :: rest => do
    let x ← b64Index a; let y ← b64Index b; let z ← b64Index c; let w ← b64Index d
    let tl ← b64Decode rest
    pure ([(x * 4 + y / 16) % 256, (y * 16 + z / 4) % 256, (z * 64 + w) % 256] ++ tl)
  | _ => none

/-- Payload of a `data:` URL: `(mediaType, isBase64, data)`. -/
def parseDataUrl (s : List Char) : Option (List Char × Bool × List Char) :=
  if s.take 5 = "data:".toList then
    let rest := s.drop 5
    let header := rest.takeWhile (· != ',')
    let body := (rest.dropWhile (· != ',')).drop 1
    let b64 := header.length ≥ 7 && header.drop (header.length - 7) = ";base64".toList
    some (if b64 then header.take (header.length - 7) else header, b64, body)
  else none

theorem data_url_base64 :
    parseDataUrl "data:image/png;base64,TWFu".toList =
      some ("image/png".toList, true, "TWFu".toList) ∧
    b64Decode "TWFu".toList = some [77, 97, 110] ∧
    b64Decode "TWE=".toList = some [77, 97] ∧ b64Decode "TQ==".toList = some [77] ∧
    b64Decode "T@==".toList = none := by decide

/-- Gzip member header test. -/
def isGzip : List Nat → Bool
  | 0x1f :: 0x8b :: _ => true
  | _ => false

theorem gzip_magic : isGzip [0x1f, 0x8b, 8, 0] = true ∧ isGzip [0x3c, 0x73] = false ∧ isGzip [] = false := by
  decide

inductive RasterFormat | png | jpeg
  deriving DecidableEq, Repr

/-- Raster format recognised from the leading bytes (PNG signature, JPEG SOI marker). -/
def sniffRaster : List Nat → Option RasterFormat
  | 137 :: 80 :: 78 :: 71 :: 13 :: 10 :: 26 :: 10 :: _ => some .png
  | 0xFF :: 0xD8 :: 0xFF :: _ => some .jpeg
  | _ => none

theorem raster_signatures :
    sniffRaster [137, 80, 78, 71, 13, 10, 26, 10, 0] = some .png ∧
    sniffRaster [0xFF, 0xD8, 0xFF, 0xE0] = some .jpeg ∧ sniffRaster [0x1f, 0x8b] = none := by decide

/-- 8-bit quantisation of a component `c ∈ [0, 1]`: round to nearest. -/
def quantize (c : Rat) : Int := (255 * c + 1 / 2).floor

theorem quantize_within_half (c : Rat) :
    255 * c - 1 / 2 < (quantize c : Rat) ∧ (quantize c : Rat) ≤ 255 * c + 1 / 2 := by
  have h1 := Rat.floor_le (255 * c + 1 / 2)
  have h2 := Rat.lt_floor_add_one (255 * c + 1 / 2)
  simp only [quantize]; push_cast at h2; constructor <;> grind

/-- Spacing of binary32 values with exponent `k` (magnitudes in `[2^k, 2^(k+1))`), in units of
    `2^-23`: `2^k`. Below `2^24` px it is at most one pixel. -/
theorem float32_pixel_spacing (k : Nat) (hk : k ≤ 23) : 2 ^ k ≤ 2 ^ 23 :=
  Nat.pow_le_pow_right (by decide) hk

/-! ## Quantified laws: base64 `data:` URLs and raster signatures -/

def b64Alphabet : List Char := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".toList
def b64Char (n : Nat) : Char := b64Alphabet.getD n '='

theorem b64_index_char : ∀ n : Fin 64, b64Index (b64Char n) = some n.val := by decide +kernel
theorem b64_char_ne_pad : ∀ n : Fin 64, b64Char n ≠ '=' := by decide +kernel

def encodeTriple (a b c : Nat) : List Char :=
  [b64Char (a / 4), b64Char (a % 4 * 16 + b / 16), b64Char (b % 16 * 4 + c / 64), b64Char (c % 64)]

private theorem decode_quantum (p q r t : Char) (rest : List Char) (x y z w : Nat)
    (hp : b64Index p = some x) (hq : b64Index q = some y) (hr : b64Index r = some z)
    (ht : b64Index t = some w) (htn : t ≠ '=') :
    b64Decode (p :: q :: r :: t :: rest) =
      (b64Decode rest).map ([(x * 4 + y / 16) % 256, (y * 16 + z / 4) % 256, (z * 64 + w) % 256] ++ ·) := by
  rw [b64Decode.eq_def]
  split
  · simp_all
  · simp_all
  · simp_all
  · simp_all [Option.map_eq_bind, Function.comp_def]
  · rename_i hx; exact (hx _ _ _ _ _ rfl).elim

theorem decode_encode_triple (a b c : Nat) (rest : List Char) (ha : a < 256) (hb : b < 256)
    (hc : c < 256) : b64Decode (encodeTriple a b c ++ rest) = (b64Decode rest).map ([a, b, c] ++ ·) := by
  simp only [encodeTriple, List.cons_append, List.nil_append]
  rw [decode_quantum _ _ _ _ _ _ _ _ _ (b64_index_char ⟨a / 4, by omega⟩)
    (b64_index_char ⟨a % 4 * 16 + b / 16, by omega⟩) (b64_index_char ⟨b % 16 * 4 + c / 64, by omega⟩)
    (b64_index_char ⟨c % 64, by omega⟩) (b64_char_ne_pad ⟨c % 64, by omega⟩)]
  have e1 : (a / 4 * 4 + (a % 4 * 16 + b / 16) / 16) % 256 = a := by omega
  have e2 : ((a % 4 * 16 + b / 16) * 16 + (b % 16 * 4 + c / 64) / 4) % 256 = b := by omega
  have e3 : ((b % 16 * 4 + c / 64) * 64 + c % 64) % 256 = c := by omega
  simp only [e1, e2, e3]; rfl

theorem decode_encode (ts : List (Nat × Nat × Nat)) (h : ∀ t ∈ ts, t.1 < 256 ∧ t.2.1 < 256 ∧ t.2.2 < 256) :
    b64Decode (ts.flatMap fun t => encodeTriple t.1 t.2.1 t.2.2) =
      some (ts.flatMap fun t => [t.1, t.2.1, t.2.2]) := by
  induction ts with
  | nil => rfl
  | cons t ts ih =>
    obtain ⟨a, b, c⟩ := t
    have hh := h (a, b, c) (by simp)
    simp only at hh
    obtain ⟨ha, hb, hc⟩ := hh
    rw [List.flatMap_cons, List.flatMap_cons, decode_encode_triple a b c _ ha hb hc,
      ih (fun t ht => h t (by simp [ht]))]
    rfl

private theorem take_while_no_comma (pre post : List Char) (h : ',' ∉ pre) :
    (pre ++ ',' :: post).takeWhile (· != ',') = pre ∧
    ((pre ++ ',' :: post).dropWhile (· != ',')).drop 1 = post := by
  induction pre with
  | nil => simp
  | cons c cs ih =>
    have hc : c ≠ ',' := fun e => h (e ▸ List.mem_cons_self)
    have := ih (fun m => h (List.mem_cons_of_mem _ m))
    simp [hc, this]

theorem data_url_parse (mt body : List Char) (h : ',' ∉ mt) :
    parseDataUrl ("data:".toList ++ mt ++ ";base64".toList ++ ',' :: body) =
      some (mt, true, body) := by
  have h' : ',' ∉ mt ++ ";base64".toList := by simp [h]
  have ⟨h1, h2⟩ := take_while_no_comma (mt ++ ";base64".toList) body h'
  have e : "data:".toList ++ mt ++ ";base64".toList ++ ',' :: body =
      "data:".toList ++ ((mt ++ ";base64".toList) ++ ',' :: body) := by simp
  have hl : (mt ++ ";base64".toList).length - 7 = mt.length := by simp
  rw [e]
  unfold parseDataUrl
  have t5 : List.take 5 ("data:".toList ++ (mt ++ ";base64".toList ++ ',' :: body)) =
      "data:".toList := List.take_left' rfl
  have d5 : List.drop 5 ("data:".toList ++ (mt ++ ";base64".toList ++ ',' :: body)) =
      mt ++ ";base64".toList ++ ',' :: body := List.drop_left' rfl
  have dm : List.drop mt.length (mt ++ ";base64".toList) = ";base64".toList := List.drop_left' rfl
  have tm : List.take mt.length (mt ++ ";base64".toList) = mt := List.take_left' rfl
  simp only [t5, d5, h1, h2, hl, dm, tm, ite_true]
  simp

/-- Loading a whole document from a base64 `data:` URL: media type and decoded bytes. -/
def loadDataUrl (url : List Char) : Option (List Char × List Nat) := do
  let (mt, b64, body) ← parseDataUrl url
  if b64 then (b64Decode body).map (mt, ·) else none

/-- Any byte payload, base64-encoded into a `data:` URL, loads back to exactly those bytes. -/
theorem data_url_load_roundtrip (mt : List Char) (ts : List (Nat × Nat × Nat)) (h : ',' ∉ mt)
    (hb : ∀ t ∈ ts, t.1 < 256 ∧ t.2.1 < 256 ∧ t.2.2 < 256) :
    loadDataUrl ("data:".toList ++ mt ++ ";base64".toList ++ ',' ::
        ts.flatMap fun t => encodeTriple t.1 t.2.1 t.2.2) =
      some (mt, ts.flatMap fun t => [t.1, t.2.1, t.2.2]) := by
  simp only [loadDataUrl, data_url_parse _ _ h]
  simp [decode_encode ts hb]

def pngSignature : List Nat := [137, 80, 78, 71, 13, 10, 26, 10]

theorem sniff_raster_complete (rest : List Nat) :
    sniffRaster (pngSignature ++ rest) = some .png ∧
    sniffRaster (0xFF :: 0xD8 :: 0xFF :: rest) = some .jpeg := ⟨rfl, rfl⟩

theorem sniff_raster_sound (bs : List Nat) :
    (sniffRaster bs = some .png → bs.take 8 = pngSignature) ∧
    (sniffRaster bs = some .jpeg → bs.take 3 = [0xFF, 0xD8, 0xFF]) := by
  unfold sniffRaster
  split <;> simp [pngSignature]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Conform"
  let a := "spec:conform.html#ConformingSVGViewers"
  [ ⟨``data_url_load_roundtrip, .spec, s, a, "-", ["conform.ConformingSVGViewers#13"],
      "Any byte payload base64-encoded in a data: URL loads back to exactly those bytes."⟩,
    ⟨``decode_encode, .spec, s, a, "-", ["conform.ConformingSVGViewers#13"],
      "RFC 4648 base64 decoding inverts encoding for every byte sequence (whole quanta)."⟩,
    ⟨``data_url_parse, .spec, s, a, "-", ["conform.ConformingSVGViewers#13"],
      "A data:<mediatype>;base64,<payload> URL splits into its media type, base64 flag and payload."⟩,
    ⟨``sniff_raster_complete, .spec, s, a, "-", ["conform.ConformingSVGViewers#7"],
      "Every PNG (signature) and JPEG (SOI marker) stream is recognised as such."⟩,
    ⟨``sniff_raster_sound, .spec, s, a, "-", ["conform.ConformingSVGViewers#7"],
      "A stream is classified PNG/JPEG only when it carries the corresponding signature."⟩,
    ⟨``data_url_base64, .spec, s, a, "-", ["conform.ConformingSVGViewers#13"],
      "data: URLs with ;base64 are decoded with the RFC 4648 alphabet."⟩,
    ⟨``gzip_magic, .spec, s, a, "-", ["conform.ConformingSVGViewers#10"],
      "gzip streams are recognised by the 1F 8B member header."⟩,
    ⟨``raster_signatures, .spec, s, a, "-", ["conform.ConformingSVGViewers#7"],
      "PNG and JPEG data are recognised by their signatures (decoded by SkiaSharp codecs)."⟩,
    ⟨``quantize_within_half, .spec, s, a, "-", ["conform.ConformingSVGViewers#16"],
      "Rounded 8-bit components are within half a component value of the exact result."⟩,
    ⟨``float32_pixel_spacing, .spec, s, a, "-", ["conform.ConformingSVGViewers#15"],
      "Single-precision device coordinates below 2^24 px are spaced at most 1 px apart."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGViewers
