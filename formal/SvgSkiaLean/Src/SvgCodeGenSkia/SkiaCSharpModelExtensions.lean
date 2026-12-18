import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.ShimSkiaSharp.SKCanvas

/-!
  # src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs — C# emission for shim pictures

  * `EscapeCSharpStringLiteral` (fixed #606, was DEFECT): backslashes, quotes, controls and line
    terminators are escaped. We model the C# regular-string-literal lexer and prove, for every text,
    that the escaped body ends exactly at the closing quote the generator writes and contains no raw
    line terminator, so SVG text can no longer inject C# code. The former quote-only escaping is kept
    as a witness of the injection.
  * `SetMatrixCanvasCommand` is emitted as `SetMatrix(TotalMatrix)` (absolute) inside a fresh picture
    recording; by recorder soundness this equals concatenating the deltas from identity, so the
    generated picture is equivalent to `SkiaModel` replay.
-/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensions
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Backend.CanvasState
open SvgSkiaLean.Src.ShimSkiaSharp.SKCanvas

/-- C# regular string literal body lexer: the number of body characters before the closing quote,
    or `none` when the literal is unterminated. -/
def literalEnd : Nat → List Char → Option Nat
  | _, [] => none
  | n, c :: cs =>
    if c = '"' then some n
    else if c = '\\' then (match cs with | _ :: rest => literalEnd (n + 2) rest | [] => none)
    else literalEnd (n + 1) cs

def hexDigits : List Char := "0123456789ABCDEF".toList
def hexDigit (n : Nat) : Char := hexDigits.getD (n % 16) '0'

def isTerminator (c : Char) : Bool :=
  c.toNat < 0x20 || c.toNat == 0x7F || c.toNat == 0x85 || c.toNat == 0x2028 || c.toNat == 0x2029

def escapeChar (c : Char) : List Char :=
  if c = '\\' then ['\\', '\\']
  else if c = '"' then ['\\', '"']
  else if c = '\n' then ['\\', 'n']
  else if c = '\r' then ['\\', 'r']
  else if c = '\t' then ['\\', 't']
  else if isTerminator c then
    ['\\', 'u', hexDigit (c.toNat / 4096), hexDigit (c.toNat / 256), hexDigit (c.toNat / 16), hexDigit c.toNat]
  else [c]

def escape (s : List Char) : List Char := s.flatMap escapeChar

theorem hex_digit_plain (n : Nat) : hexDigit n ≠ '\\' ∧ hexDigit n ≠ '"' ∧ isTerminator (hexDigit n) = false := by
  have h : n % 16 < 16 := Nat.mod_lt _ (by decide)
  unfold hexDigit
  generalize n % 16 = k at h
  revert k; decide

theorem literal_end_plain (n : Nat) (c : Char) (rest : List Char) (h1 : c ≠ '\\') (h2 : c ≠ '"') :
    literalEnd n (c :: rest) = literalEnd (n + 1) rest := by
  rw [literalEnd.eq_def]; simp [h1, h2]

theorem literal_end_pair (n : Nat) (x : Char) (rest : List Char) :
    literalEnd n ('\\' :: x :: rest) = literalEnd (n + 2) rest := by
  rw [literalEnd]; rfl

theorem literal_end_escape_char (n : Nat) (c : Char) (rest : List Char) :
    literalEnd n (escapeChar c ++ rest) = literalEnd (n + (escapeChar c).length) rest := by
  unfold escapeChar
  split
  · simp [literal_end_pair]
  · split
    · simp [literal_end_pair]
    · split
      · simp [literal_end_pair]
      · split
        · simp [literal_end_pair]
        · split
          · simp [literal_end_pair]
          · split
            · simp only [List.cons_append, List.nil_append, List.length_cons, List.length_nil, literal_end_pair]
              obtain ⟨a1, a2, _⟩ := hex_digit_plain (c.toNat / 4096)
              obtain ⟨b1, b2, _⟩ := hex_digit_plain (c.toNat / 256)
              obtain ⟨c1, c2, _⟩ := hex_digit_plain (c.toNat / 16)
              obtain ⟨d1, d2, _⟩ := hex_digit_plain c.toNat
              rw [literal_end_plain _ _ _ a1 a2, literal_end_plain _ _ _ b1 b2, literal_end_plain _ _ _ c1 c2,
                literal_end_plain _ _ _ d1 d2]
            · rename_i h1 h2 _ _ _ _
              simp only [List.cons_append, List.nil_append, List.length_cons, List.length_nil]
              rw [literal_end_plain _ _ _ h1 h2]

theorem literal_end_escape (n : Nat) (s : List Char) :
    literalEnd n (escape s ++ ['"']) = some (n + (escape s).length) := by
  induction s generalizing n with
  | nil => simp [escape, literalEnd]
  | cons c cs ih =>
    simp only [escape, List.flatMap_cons, List.append_assoc] at ih ⊢
    rw [literal_end_escape_char, ih, List.length_append]; congr 1; omega

theorem escape_no_terminators (s : List Char) : ∀ c ∈ escape s, isTerminator c = false := by
  intro c hc
  simp only [escape, List.mem_flatMap] at hc
  obtain ⟨x, _, hx⟩ := hc
  unfold escapeChar at hx
  repeat' split at hx
  all_goals first
    | (simp at hx; rcases hx with rfl | rfl <;> decide)
    | (simp at hx
       rcases hx with rfl | rfl | rfl | rfl | rfl | rfl
       all_goals first | decide | exact (hex_digit_plain _).2.2)
    | (simp at hx; subst hx; simpa using ‹¬isTerminator _ = true›)

/-- `EspaceString` forwards every non-null text to the full escape. -/
theorem espace_string_terminates (n : Nat) (s : List Char) :
    literalEnd n (escape s ++ ['"']) = some (n + (escape s).length) :=
  literal_end_escape n s

/-- Injection payload as it could appear in SVG text content. -/
def payload : List Char := "\\\"); Evil(); (\"".toList

/-- The former `Replace("\"", "\\\"")` closed the literal after two characters (kept as a witness). -/
def escapeQuotesOnly : List Char → List Char
  | [] => []
  | '"' :: cs => '\\' :: '"' :: escapeQuotesOnly cs
  | c :: cs => c :: escapeQuotesOnly cs

theorem quotes_only_escaping_was_injectable :
    literalEnd 0 (escapeQuotesOnly payload ++ ['"']) = some 2 ∧ (escapeQuotesOnly payload).length > 2 := by
  decide +kernel

/-- The payload now stays inside the literal. -/
theorem escape_contains_payload : literalEnd 0 (escape payload ++ ['"']) = some (escape payload).length := by
  simpa using literal_end_escape 0 payload

/-- Generated `SetMatrix(TotalMatrix)` inside a fresh recording equals the replayed matrix. -/
theorem absolute_set_matrix_equivalent {α : Type} (calls : List (Api α)) :
    (recordAll Rec.init calls).total =
      (runList ⟨Frame.init, [], []⟩ (recordAll Rec.init calls).cmds).cur.mat :=
  (recorder_matches_replay calls).1

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpModelExtensions"
  [ ⟨``literal_end_escape, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs", "L61-L95", ["text.TextElement", "script.Chapter"],
      "Fixed (#606): every escaped text ends exactly at the generator's closing quote."⟩,
    ⟨``escape_no_terminators, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs", "L61-L95", [],
      "Escaped literals contain no raw control or line-terminator characters."⟩,
    ⟨``espace_string_terminates, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs", "L51-L54", [],
      "EspaceString keeps every text inside the emitted literal."⟩,
    ⟨``escape_contains_payload, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs", "L51-L54", [],
      "The former injection payload stays inside the literal."⟩,
    ⟨``quotes_only_escaping_was_injectable, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs", "L51-L54", [],
      "Witness: escaping only quotes let SVG text close the literal early."⟩,
    ⟨``absolute_set_matrix_equivalent, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part04.cs", "L74-L78", ["coords.NestedTransformations"],
      "Emitted SetMatrix(TotalMatrix) in a fresh recording equals concatenated deltas."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensions
