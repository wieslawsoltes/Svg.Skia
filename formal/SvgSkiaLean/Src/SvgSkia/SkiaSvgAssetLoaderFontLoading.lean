import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs — font resource loading

  * WOFF 1.0 is detected by signature, declared format or extension; stored tables are copied and
    zlib tables must inflate to their declared length.
  * Font sources are read from `data:` URIs, local files (with the W3C suite's packaged-font
    fallback) or the network, after the external-resource policy has allowed them.
  * `data:` payloads are base64 or percent-decoded; invalid escapes stay literal; range checks keep
    table reads inside the buffer.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontLoading

/-- `IsWoffFont`: signature, declared format, or extension. -/
def isWoff (signature : Bool) (format : Option String) (ext : String) : Bool :=
  signature || format == some "woff" || ext == ".woff"

theorem signature_wins (f : Option String) (e : String) : isWoff true f e = true := rfl

/-- `TryReadTypefaceBytes`: WOFF is converted; empty data fails. -/
def readBytes (woff : Bool) (len : Nat) (converted : Option Nat) : Option Nat :=
  if woff then converted else if len > 0 then some len else none

theorem empty_font_rejected : readBytes false 0 none = none := rfl

/-- `TryCreateTypeface`: format, stream, bytes, then a live typeface. -/
def createTypeface (supported stream bytes live : Bool) : Bool := supported && stream && bytes && live

theorem unsupported_format_skipped (s b l : Bool) : createTypeface false s b l = false := rfl

/-- `TryReadWoffTableData`: stored tables are copied; zlib tables need header + checksum and must
    inflate to the original length. -/
def tableData (compressed original : Nat) (inflated : Option Nat) : Bool :=
  if compressed = original then true
  else if compressed < 6 then false
  else inflated == some original

theorem stored_table_copied (n : Nat) (i : Option Nat) : tableData n n i = true := by simp [tableData]
theorem truncated_zlib_rejected : tableData 5 100 none = false := by decide
theorem short_inflation_rejected : tableData 50 100 (some 99) = false := by decide

/-- `OpenFontResourceStream` source order. -/
inductive Origin | data | file | packaged | missing | web
  deriving DecidableEq

def origin (isData isFile present packaged : Bool) : Origin :=
  if isData then .data else if isFile then (if present then .file else if packaged then .packaged else .missing) else .web

theorem data_uri_first (f e p : Bool) : origin true f e p = .data := rfl
theorem missing_file_packaged_fallback : origin false true false true = .packaged := rfl

/-- `TryResolveW3CPackagedFontResource`: `<suite>/resources/<file>` next to the document folder. -/
def packagedPath (fileName : String) (docDir : List String) : Option (List String) :=
  if fileName.isEmpty then none else
  match docDir.reverse with
  | _ :: suite => if suite.isEmpty then none else some (suite.reverse ++ ["resources", fileName])
  | [] => none

theorem packaged_path_shape : packagedPath "f.ttf" ["w3c", "svg"] = some ["w3c", "resources", "f.ttf"] := by decide

/-- `OpenDataUriStream`: a comma with a payload is required. -/
def dataPayload (commaIndex : Option Nat) (len : Nat) : Bool :=
  match commaIndex with
  | some i => i + 1 < len
  | none => false

theorem no_comma_no_stream (n : Nat) : dataPayload none n = false := rfl
theorem empty_payload_no_stream : dataPayload (some 9) 10 = false := by decide

/-- `ReadHexValue` / `TryReadHexByte`. -/
def hexValue (c : Char) : Option Nat :=
  if '0' ≤ c ∧ c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'A' ≤ c ∧ c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else if 'a' ≤ c ∧ c ≤ 'f' then some (c.toNat - 'a'.toNat + 10) else none

def hexByte (h l : Char) : Option Nat := do let a ← hexValue h; let b ← hexValue l; pure (a * 16 + b)

theorem hex_case_insensitive : hexByte 'F' 'f' = some 255 ∧ hexByte '2' '0' = some 32 := by decide
theorem non_hex_rejected : hexByte 'G' '0' = none := by decide

/-- `PercentDecodeDataUriPayload` (ASCII payloads). -/
def percentDecode : List Char → List Nat
  | '%' :: h :: l :: rest => match hexByte h l with
    | some b => b :: percentDecode rest
    | none => '%'.toNat :: percentDecode (h :: l :: rest)
  | c :: rest => c.toNat :: percentDecode rest
  | [] => []

theorem percent_escape_decoded : percentDecode "a%20b".toList = [97, 32, 98] := by decide
theorem invalid_escape_literal : percentDecode "%zz".toList = [37, 122, 122] := by decide

/-- `WriteDataUriTextBytes`: empty segments write nothing. -/
def writeText (len : Nat) (bytes : List Nat) : List Nat := if len = 0 then [] else bytes
theorem empty_segment_nothing (b : List Nat) : writeText 0 b = [] := rfl

/-- `CanReadRange` / `CheckedUInt32ToInt`. -/
def canRead (length offset count : Int) : Bool :=
  0 ≤ offset && 0 ≤ count && offset ≤ length && count ≤ length - offset

theorem readable_range_inside (l o c : Int) (h : canRead l o c = true) : o + c ≤ l := by
  simp [canRead] at h; omega
def checkedToInt (v : Nat) : Int := if v ≤ 2147483647 then v else -1
theorem huge_uint_rejected : checkedToInt 4294967295 = -1 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.DocumentFonts.cs"
  [ ⟨``unsupported_format_skipped, .impl, s, f, "L252-L271", [], "Unsupported formats are skipped."⟩,
    ⟨``empty_font_rejected, .impl, s, f, "L552-L564", [], "Empty font data is rejected."⟩,
    ⟨``signature_wins, .impl, s, f, "L566-L582", [], "The WOFF signature identifies WOFF data."⟩,
    ⟨``stored_table_copied, .impl, s, f, "L676-L724", [], "Stored WOFF tables are copied."⟩,
    ⟨``truncated_zlib_rejected, .memory, s, f, "L676-L724", [], "Truncated zlib tables are rejected."⟩,
    ⟨``short_inflation_rejected, .impl, s, f, "L676-L724", [], "Tables must inflate to their original length."⟩,
    ⟨``data_uri_first, .impl, s, f, "L726-L763", [], "data: fonts are read inline."⟩,
    ⟨``missing_file_packaged_fallback, .impl, s, f, "L726-L763", [], "Missing files fall back to the packaged suite font."⟩,
    ⟨``no_comma_no_stream, .impl, s, f, "L765-L779", [], "data: URIs need a comma."⟩,
    ⟨``empty_payload_no_stream, .impl, s, f, "L765-L779", [], "data: URIs need a payload."⟩,
    ⟨``percent_escape_decoded, .impl, s, f, "L781-L803", [], "Percent escapes are decoded."⟩,
    ⟨``invalid_escape_literal, .impl, s, f, "L781-L803", [], "Invalid escapes stay literal."⟩,
    ⟨``empty_segment_nothing, .impl, s, f, "L805-L814", [], "Empty text segments write nothing."⟩,
    ⟨``hex_case_insensitive, .impl, s, f, "L816-L828", [], "Hex digits are case-insensitive."⟩,
    ⟨``non_hex_rejected, .impl, s, f, "L830-L848", [], "Non-hex digits are rejected."⟩,
    ⟨``packaged_path_shape, .impl, s, f, "L850-L875", [], "Packaged fonts live in the suite resources folder."⟩,
    ⟨``readable_range_inside, .memory, s, f, "L877-L883", [], "Readable ranges stay inside the buffer."⟩,
    ⟨``huge_uint_rejected, .memory, s, f, "L890-L893", [], "Oversized offsets are rejected."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderFontLoading
