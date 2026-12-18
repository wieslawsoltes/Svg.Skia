import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.ShimSkiaSharp.SKCanvas

/-!
  # src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs — C# emission for shim pictures

  * `EspaceString` only replaces `"` by `\"`; backslashes and newlines are not escaped. We model the
    C# regular-string-literal lexer and prove that text containing `\"` terminates the literal early,
    so the remainder of the text is emitted as C# code (SECURITY DEFECT: code injection through SVG
    text content into generated sources / the source generator). Escaping `\` first fixes it.
  * `SetMatrixCanvasCommand` is emitted as `SetMatrix(TotalMatrix)` (absolute) inside a fresh picture
    recording; by recorder soundness this equals concatenating the deltas from identity, so the
    generated picture is equivalent to `SkiaModel` replay.
-/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensions
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Backend.CanvasState
open SvgSkiaLean.Src.ShimSkiaSharp.SKCanvas

/-- `EspaceString`: `text.Replace("\"", "\\\"")`. -/
def escapeImpl : List Char → List Char
  | [] => []
  | '"' :: cs => '\\' :: '"' :: escapeImpl cs
  | c :: cs => c :: escapeImpl cs

/-- Correct escaping: backslash first, then quote. -/
def escapeFixed : List Char → List Char
  | [] => []
  | '\\' :: cs => '\\' :: '\\' :: escapeFixed cs
  | '"' :: cs => '\\' :: '"' :: escapeFixed cs
  | c :: cs => c :: escapeFixed cs

/-- C# regular string literal body lexer: returns the number of body characters consumed before
    the closing quote (or `none` if the literal is unterminated). -/
def literalEnd : Nat → List Char → Option Nat
  | _, [] => none
  | n, '\\' :: _ :: cs => literalEnd (n + 2) cs
  | n, '"' :: _ => some n
  | n, _ :: cs => literalEnd (n + 1) cs

/-- Injection payload as it could appear in SVG text content. -/
def payload : List Char := "\\\"); Evil(); (\"".toList

/-- SECURITY DEFECT: the emitted literal closes after 2 characters; the rest is compiled as code. -/
theorem escape_string_injection :
    literalEnd 0 (escapeImpl payload ++ ['"']) = some 2 ∧ (escapeImpl payload).length > 2 := by
  decide

/-- With backslashes escaped the whole text stays inside the literal. -/
theorem escape_fixed_contains_payload :
    literalEnd 0 (escapeFixed payload ++ ['"']) = some (escapeFixed payload).length := by
  decide

/-- Generated `SetMatrix(TotalMatrix)` inside a fresh recording equals the replayed matrix. -/
theorem absolute_set_matrix_equivalent {α : Type} (calls : List (Api α)) :
    (recordAll Rec.init calls).total =
      (runList ⟨Frame.init, [], []⟩ (recordAll Rec.init calls).cmds).cur.mat :=
  (recorder_matches_replay calls).1

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpModelExtensions"
  [ ⟨``escape_string_injection, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs", "L51-L54", ["text.TextElement", "script.Chapter"],
      "SECURITY DEFECT: EspaceString does not escape backslashes; SVG text can inject C# code."⟩,
    ⟨``escape_fixed_contains_payload, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs", "L51-L54", [],
      "Escaping backslashes before quotes keeps arbitrary text inside the literal."⟩,
    ⟨``absolute_set_matrix_equivalent, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part04.cs", "L74-L78", ["coords.NestedTransformations"],
      "Emitted SetMatrix(TotalMatrix) in a fresh recording equals concatenated deltas."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpModelExtensions
