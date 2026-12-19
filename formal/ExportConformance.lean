import SvgSkiaLean.Core.Models.Affine
import SvgSkiaLean.Core.Models.Color
import SvgSkiaLean.Src.ShimSkiaSharp.SKPathBoundsHelper
import SvgSkiaLean.Src.SvgModel.Services.TransformsServiceViewBox
import SvgSkiaLean.Src.SvgModel.Services.PaintingServiceColorAndStops

/-!
  # SvgSkiaLean conformance vector exporter (`lake exe export_conformance`)

  Evaluates the kernel-checked executable models and prints deterministic JSON fixtures. The
  fixtures are committed as `formal/conformance_vectors.json` (zero-drift checked by
  `tools/verify.py --conformance`) and replayed against the live C# implementation by
  `tests/Svg.Skia.UnitTests/Formal/LeanConformanceTests.cs`.
  Rationals are emitted as `"num/den"` strings to stay exact.
-/

open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Color
open SvgSkiaLean.Src.ShimSkiaSharp.SKPathBoundsHelper
open SvgSkiaLean.Src.SvgModel.Services.TransformsServiceViewBox
open SvgSkiaLean.Src.SvgModel.Services.PaintingServiceColorAndStops

def q (r : Rat) : String := s!"\"{r.num}/{r.den}\""
def qs (xs : List Rat) : String := "[" ++ ", ".intercalate (xs.map q) ++ "]"
def matJ (m : Mat) : String := qs [m.sx, m.kx, m.tx, m.ky, m.sy, m.ty]

def mats : List Mat :=
  [Mat.id, Mat.translate 10 (-4), Mat.scale 2 (1 / 2), Mat.skew (1 / 4) 0, Mat.rotCS (3 / 5) (4 / 5),
   Mat.rotCSAbout (3 / 5) (-4 / 5) 10 20, Mat.scaleAbout 3 2 5 7, ⟨2, 1, 3, 1, 1, -2⟩, Mat.scale 0 1]

def concatRows : List String := Id.run do
  let mut rows := []
  for a in mats do
    for b in mats.take 5 do
      rows := rows ++ [s!"    \{\"a\": {matJ a}, \"b\": {matJ b}, \"ab\": {matJ (a.concat b)}}"]
  return rows

def invertRows : List String := mats.map fun m =>
  match m.inv? with
  | some i => s!"    \{\"m\": {matJ m}, \"inverse\": {matJ i}}"
  | none => s!"    \{\"m\": {matJ m}, \"inverse\": null}"

def mapRows : List String := (mats.take 7).map fun m =>
  let p : Point := ⟨7 / 2, -3⟩
  let r := m.map p
  s!"    \{\"m\": {matJ m}, \"p\": {qs [p.x, p.y]}, \"mapped\": {qs [r.x, r.y]}}"

/-- `(p0x, p1x, p2x)` quadratic triples with a convex/concave interior extremum and monotone cases. -/
def quads : List (Point × Point × Point) :=
  [(⟨0, 0⟩, ⟨50, 100⟩, ⟨100, 0⟩), (⟨0, 0⟩, ⟨-40, 30⟩, ⟨10, 60⟩), (⟨5, 5⟩, ⟨10, 10⟩, ⟨20, 20⟩),
   (⟨0, 10⟩, ⟨30, -20⟩, ⟨60, 10⟩)]

def quadExt (a b c : Rat) : List Rat :=
  let d := a - 2 * b + c
  if d = 0 then [] else
    let t := (a - b) / d
    if 0 < t ∧ t < 1 then [t] else []

def quadRows : List String := quads.map fun (p0, p1, p2) =>
  let ts := quadExt p0.x p1.x p2.x ++ quadExt p0.y p1.y p2.y
  let xs := [p0.x, p2.x] ++ ts.map (quad p0.x p1.x p2.x)
  let ys := [p0.y, p2.y] ++ ts.map (quad p0.y p1.y p2.y)
  let mn := fun (l : List Rat) => l.foldl rmin (l.headD 0)
  let mx := fun (l : List Rat) => l.foldl rmax (l.headD 0)
  s!"    \{\"p0\": {qs [p0.x, p0.y]}, \"p1\": {qs [p1.x, p1.y]}, \"p2\": {qs [p2.x, p2.y]}, \"bounds\": {qs [mn xs, mn ys, mx xs, mx ys]}}"

inductive A | xMin | xMid | xMax
def alignOf : A → Align | .xMin => .min | .xMid => .mid | .xMax => .max
def alignName : A → String | .xMin => "Min" | .xMid => "Mid" | .xMax => "Max"

def viewBoxRows : List String := Id.run do
  let cases : List (Rat × Rat × Rat × Rat × Rat × Rat) :=
    [(0, 0, 100, 50, 200, 200), (10, 20, 40, 80, 120, 60), (0, 0, 30, 30, 90, 45)]
  let mut rows := []
  for (minX, minY, vbw, vbh, w, h) in cases do
    for ax in [A.xMin, .xMid, .xMax] do
      for ay in [A.xMin, .xMid, .xMax] do
        for slice in [false, true] do
          let sx := w / vbw
          let sy := h / vbh
          let s := if slice then rmax sx sy else rmin sx sy
          let m := viewBoxMatrix (alignOf ax) (alignOf ay) 0 0 w h minX minY vbw vbh s
          rows := rows ++ [s!"    \{\"viewBox\": {qs [minX, minY, vbw, vbh]}, \"size\": {qs [w, h]}, \"align\": \"x{alignName ax}Y{alignName ay}\", \"slice\": {if slice then "true" else "false"}, \"matrix\": {matJ m}}"]
  return rows

def colorRows : List String := [0, 1, 51, 127, 128, 254, 255].map fun (n : Nat) =>
  s!"    \{\"byte\": {n}, \"unit\": {q ((n : Rat) / 255)}}"

def stopRows : List String :=
  [[0, 1 / 2, 1], [1 / 2, 1 / 5, 9 / 10], [3 / 10, 3 / 10, 1 / 10, 1]].map fun (xs : List Rat) =>
    s!"    \{\"offsets\": {qs xs}, \"adjusted\": {qs (adjustStops (-1) xs)}}"

def dashRows : List String :=
  [[5, 3, 2], [4, 4], [1]].map fun (xs : List Rat) =>
    s!"    \{\"dasharray\": {qs xs}, \"intervals\": {qs (dashIntervals xs)}}"

def jsonSection (name : String) (rows : List String) (last : Bool := false) : String :=
  s!"  \"{name}\": [\n" ++ ",\n".intercalate rows ++ "\n  ]" ++ (if last then "\n" else ",\n")

def json : String :=
  "{\n  \"suite\": \"SvgSkiaLean\",\n  \"format\": \"rationals as num/den strings\",\n" ++
  jsonSection "matrixConcat" concatRows ++ jsonSection "matrixInvert" invertRows ++ jsonSection "matrixMapPoint" mapRows ++
  jsonSection "quadBounds" quadRows ++ jsonSection "viewBox" viewBoxRows ++ jsonSection "colorUnit" colorRows ++
  jsonSection "gradientStops" stopRows ++ jsonSection "dashIntervals" dashRows (last := true) ++ "}\n"

def main (args : List String) : IO UInt32 := do
  match args with
  | ["--write", path] => IO.FS.writeFile path json; IO.println s!"[export-conformance] wrote {path}"
  | _ => IO.print json
  return 0
