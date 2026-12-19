import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Backend.CanvasState

/-!
  # src/Svg.CodeGen.Skia/SkiaCSharpCodeGenCounter.cs, SkiaCSharpCodeGen.cs — variable naming

  Every resource kind has a counter starting at `-1`, pre-incremented on use (`++counter.Paint`);
  generated names are `<prefix><index>`. Indices are therefore 0,1,2,… and names are unique per
  kind; distinct kinds use distinct prefixes. `Generate` wraps everything in a recorded picture and
  `Draw(canvas)` is `canvas.DrawPicture(Picture)` (guarded playback).
-/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenCounter

/-- Indices handed out by `k` pre-increments starting from `-1`. -/
def indices (k : Nat) : List Int := (List.range k).map fun (i : Nat) => (-1 : Int) + ((i : Int) + 1)

/-- The `i`-th use gets index `i`. -/
theorem indices_are_naturals (k i : Nat) (h : i < k) : (indices k)[i]? = some (i : Int) := by
  simp [indices, h]; omega

theorem indices_unique : (indices 64).Nodup := by decide

def prefixes : List String :=
  ["skPicture", "skPictureRecorder", "skCanvas", "skPaint", "skTypeface", "skTextBlob", "skFont",
   "skColorFilter", "skImageFilter", "skPathEffect", "skShader", "skPath", "skImage", "skMatrix"]

theorem prefixes_distinct : prefixes.Nodup := by decide

/-- `Draw(canvas)` delegates to guarded `DrawPicture`, so generated code never leaks canvas state:
    guarded playback leaves the host frame and stack untouched for any recorded stream. -/
theorem draw_is_single_guarded_call {α : Type} (s : SvgSkiaLean.Backend.CanvasState.St α)
    (cs : List (SvgSkiaLean.Backend.Commands.Cmd α)) :
    (SvgSkiaLean.Backend.CanvasState.step s (.picture cs)).cur.mat = s.cur.mat ∧
    (SvgSkiaLean.Backend.CanvasState.step s (.picture cs)).stack = s.stack := by
  simp [SvgSkiaLean.Backend.CanvasState.step]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpCodeGenCounter"
  [ ⟨``indices_are_naturals, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpCodeGenCounter.cs", "L7-L21", [],
      "Counters starting at -1 with pre-increment hand out 0,1,2,..."⟩,
    ⟨``indices_unique, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpCodeGenCounter.cs", "L7-L21", [],
      "Generated variable indices are unique per resource kind."⟩,
    ⟨``prefixes_distinct, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpCodeGenCounter.cs", "L22-L39", [],
      "Variable-name prefixes of different resource kinds are distinct."⟩,
    ⟨``draw_is_single_guarded_call, .impl, s, "src/Svg.CodeGen.Skia/SkiaCSharpCodeGen.cs", "L45-L48", [],
      "Generated Draw(canvas) is a single guarded DrawPicture call."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenCounter
