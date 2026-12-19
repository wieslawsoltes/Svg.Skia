import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/SvgService.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceDepth

inductive Kind | gzip | zlib | rawDeflate deriving DecidableEq

/-- `GetCompressionKind` on the first bytes. -/
def compressionKind : List Nat → Kind
  | b0 :: b1 :: _ =>
    if b0 = 0x1F ∧ b1 = 0x8B then .gzip
    else if b0 % 16 = 8 ∧ b0 / 16 ≤ 7 ∧ (b1 / 32) % 2 = 0 ∧ (b0 * 256 + b1) % 31 = 0 then .zlib
    else .rawDeflate
  | _ => .rawDeflate

/-- `Decompress`: skip the two-byte zlib header, otherwise start at 0. -/
def decompressOffset (bs : List Nat) : Nat := if compressionKind bs = .zlib then 2 else 0

/-- The decoder window `bytes[offset..]` is never negative: zlib detection needs two bytes. -/
theorem decompress_offset_fits (bs : List Nat) : decompressOffset bs ≤ bs.length := by
  unfold decompressOffset
  split
  · rename_i h
    match bs, h with
    | _ :: _ :: _, _ => simp
  · exact Nat.zero_le _

/-- GZip uses the gzip decoder; zlib and raw data use deflate (zlib after its header). -/
theorem decompress_decoder (bs : List Nat) :
    (compressionKind bs = .gzip → decompressOffset bs = 0) ∧
    (compressionKind bs = .zlib → decompressOffset bs = 2) := by
  constructor <;> intro h <;> simp [decompressOffset, h]

/-- `IsGzipPayload`: the buffer starts with the gzip magic `1F 8B`. -/
def isGzipPayload : List Nat → Bool
  | 0x1F :: 0x8B :: _ => true
  | _ => false

theorem is_gzip_payload_spec (bs : List Nat) :
    isGzipPayload bs = true ↔ ∃ rest, bs = 0x1F :: 0x8B :: rest := by
  constructor
  · intro h
    match bs, h with
    | 0x1F :: 0x8B :: rest, _ => exact ⟨rest, rfl⟩
  · rintro ⟨rest, rfl⟩; rfl

theorem gzip_payload_is_gzip_kind (bs : List Nat) (h : isGzipPayload bs = true) :
    compressionKind bs = .gzip := by
  obtain ⟨rest, rfl⟩ := (is_gzip_payload_spec bs).1 h
  simp [compressionKind]

inductive Loaded | none | svg | svgz deriving DecidableEq

/-- `LoadExternalSvgReferenceDocument` loader choice. -/
def externalLoader (isFile svgzExt streamNull svgMime isSvg gzip : Bool) : Loaded :=
  if isFile then (if svgzExt then .svgz else .svg)
  else if streamNull then .none
  else if !(svgMime || isSvg || svgzExt) then .none
  else if gzip then .svgz else .svg

theorem external_loader_spec (fi z n m s g : Bool) :
    (fi = false → (externalLoader fi z n m s g = .svgz ↔ n = false ∧ (m = true ∨ s = true ∨ z = true) ∧ g = true)) ∧
    (fi = false → m = false → s = false → z = false → externalLoader fi z n m s g = .none) ∧
    (fi = true → externalLoader fi z n m s g ≠ .none) := by
  cases fi <;> cases z <;> cases n <;> cases m <;> cases s <;> cases g <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  let f := "src/Svg.Model/Services/SvgService.cs"
  [ ⟨``decompress_offset_fits, .impl, s, f, "L63-L78", [], "The zlib header skip never exceeds the payload length."⟩,
    ⟨``decompress_decoder, .impl, s, f, "L63-L78", [], "GZip decodes from byte 0; zlib skips its two-byte header."⟩,
    ⟨``is_gzip_payload_spec, .impl, s, f, "L257-L262", [], "IsGzipPayload holds exactly for buffers starting 1F 8B."⟩,
    ⟨``gzip_payload_is_gzip_kind, .impl, s, f, "L257-L262", [], "A gzip payload is classified as GZip by GetCompressionKind."⟩,
    ⟨``external_loader_spec, .impl, s, f, "L264-L316", [], "Remote references load only SVG-ish responses, decompressing exactly gzip payloads."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceDepth
