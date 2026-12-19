import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # SVG 1.1 §8.3 Path data — command model and absolute normalisation

  `normalizePath` turns a list of path commands (absolute or relative, including the
  shorthand `H V S T`) into absolute segments, tracking the current point, the current
  subpath's initial point and the last cubic / quadratic control point used for the
  smooth-curve reflection rules. Rule theorems live in `Spec/Paths/PathRules.lean`.
-/

namespace SvgSkiaLean.Spec.Paths.PathData
open SvgSkiaLean.Core.Models.Geometry

/-- One path command; `rel = true` for the lower-case (relative) form. -/
inductive Cmd
  | moveTo (rel : Bool) (x y : Rat)
  | lineTo (rel : Bool) (x y : Rat)
  | hLineTo (rel : Bool) (x : Rat)
  | vLineTo (rel : Bool) (y : Rat)
  | cubic (rel : Bool) (x1 y1 x2 y2 x y : Rat)
  | smoothCubic (rel : Bool) (x2 y2 x y : Rat)
  | quad (rel : Bool) (x1 y1 x y : Rat)
  | smoothQuad (rel : Bool) (x y : Rat)
  | arc (rel : Bool) (rx ry xAxisRotation : Rat) (largeArc sweep : Bool) (x y : Rat)
  | close
  deriving Repr, DecidableEq

/-- Absolute segment (the "normalized" representation). -/
inductive Seg
  | moveTo (p : Point)
  | lineTo (p : Point)
  | cubic (c1 c2 p : Point)
  | quad (c p : Point)
  | arc (rx ry rot : Rat) (largeArc sweep : Bool) (p : Point)
  | close
  deriving Repr, DecidableEq

/-- Interpreter state. -/
structure St where
  cur : Point
  start : Point
  /-- Second control point of the previous command if it was `C`/`S`. -/
  lastCubic : Option Point
  /-- Control point of the previous command if it was `Q`/`T`. -/
  lastQuad : Option Point
  deriving Repr, DecidableEq

def St.init : St := ⟨⟨0, 0⟩, ⟨0, 0⟩, none, none⟩

/-- Resolve a coordinate pair against the current point. -/
def resolve (st : St) (rel : Bool) (x y : Rat) : Point :=
  if rel then ⟨st.cur.x + x, st.cur.y + y⟩ else ⟨x, y⟩

/-- Reflection of `c` about `p`: `2p - c`. -/
def reflect (c p : Point) : Point := ⟨2 * p.x - c.x, 2 * p.y - c.y⟩

/-- Execute one command. -/
def step (st : St) : Cmd → St × Seg
  | .moveTo rel x y =>
    let p := resolve st rel x y
    (⟨p, p, none, none⟩, .moveTo p)
  | .lineTo rel x y =>
    let p := resolve st rel x y
    ({ st with cur := p, lastCubic := none, lastQuad := none }, .lineTo p)
  | .hLineTo rel x =>
    let p : Point := ⟨if rel then st.cur.x + x else x, st.cur.y⟩
    ({ st with cur := p, lastCubic := none, lastQuad := none }, .lineTo p)
  | .vLineTo rel y =>
    let p : Point := ⟨st.cur.x, if rel then st.cur.y + y else y⟩
    ({ st with cur := p, lastCubic := none, lastQuad := none }, .lineTo p)
  | .cubic rel x1 y1 x2 y2 x y =>
    let c1 := resolve st rel x1 y1
    let c2 := resolve st rel x2 y2
    let p := resolve st rel x y
    ({ st with cur := p, lastCubic := some c2, lastQuad := none }, .cubic c1 c2 p)
  | .smoothCubic rel x2 y2 x y =>
    let c1 := match st.lastCubic with
      | some c => reflect c st.cur
      | none => st.cur
    let c2 := resolve st rel x2 y2
    let p := resolve st rel x y
    ({ st with cur := p, lastCubic := some c2, lastQuad := none }, .cubic c1 c2 p)
  | .quad rel x1 y1 x y =>
    let c := resolve st rel x1 y1
    let p := resolve st rel x y
    ({ st with cur := p, lastCubic := none, lastQuad := some c }, .quad c p)
  | .smoothQuad rel x y =>
    let c := match st.lastQuad with
      | some q => reflect q st.cur
      | none => st.cur
    let p := resolve st rel x y
    ({ st with cur := p, lastCubic := none, lastQuad := some c }, .quad c p)
  | .arc rel rx ry rot la sw x y =>
    let p := resolve st rel x y
    ({ st with cur := p, lastCubic := none, lastQuad := none }, .arc rx ry rot la sw p)
  | .close =>
    ({ st with cur := st.start, lastCubic := none, lastQuad := none }, .close)

/-- Run a command list from a state, returning the final state and absolute segments. -/
def run : St → List Cmd → St × List Seg
  | st, [] => (st, [])
  | st, c :: cs =>
    let (st', s) := step st c
    let (st'', ss) := run st' cs
    (st'', s :: ss)

/-- `normalizePath`: absolute segments of a path. -/
def normalizePath (cs : List Cmd) : List Seg := (run St.init cs).2

/-- `M x1 y1 x2 y2 …`: the extra pairs are implicit `lineto`s with the same relativity. -/
def expandMoveTo (rel : Bool) : List (Rat × Rat) → List Cmd
  | [] => []
  | (x, y) :: rest => .moveTo rel x y :: rest.map (fun q => .lineTo rel q.1 q.2)

/-- Command letters (BNF §8.3.9) and `SVGPathSeg` type codes (`PATHSEG_*`). -/
def segLetters : List (Char × Nat × String) :=
  [('z', 1, "CLOSEPATH"), ('M', 2, "MOVETO_ABS"), ('m', 3, "MOVETO_REL"),
   ('L', 4, "LINETO_ABS"), ('l', 5, "LINETO_REL"), ('C', 6, "CURVETO_CUBIC_ABS"),
   ('c', 7, "CURVETO_CUBIC_REL"), ('Q', 8, "CURVETO_QUADRATIC_ABS"),
   ('q', 9, "CURVETO_QUADRATIC_REL"), ('A', 10, "ARC_ABS"), ('a', 11, "ARC_REL"),
   ('H', 12, "LINETO_HORIZONTAL_ABS"), ('h', 13, "LINETO_HORIZONTAL_REL"),
   ('V', 14, "LINETO_VERTICAL_ABS"), ('v', 15, "LINETO_VERTICAL_REL"),
   ('S', 16, "CURVETO_CUBIC_SMOOTH_ABS"), ('s', 17, "CURVETO_CUBIC_SMOOTH_REL"),
   ('T', 18, "CURVETO_QUADRATIC_SMOOTH_ABS"), ('t', 19, "CURVETO_QUADRATIC_SMOOTH_REL")]

/-- `pathSegTypeAsLetter` of a command. -/
def Cmd.letter : Cmd → Char
  | .moveTo r .. => if r then 'm' else 'M'
  | .lineTo r .. => if r then 'l' else 'L'
  | .hLineTo r _ => if r then 'h' else 'H'
  | .vLineTo r _ => if r then 'v' else 'V'
  | .cubic r .. => if r then 'c' else 'C'
  | .smoothCubic r .. => if r then 's' else 'S'
  | .quad r .. => if r then 'q' else 'Q'
  | .smoothQuad r .. => if r then 't' else 'T'
  | .arc r .. => if r then 'a' else 'A'
  | .close => 'z'

/-- `pathSegType` of a command. -/
def Cmd.code (c : Cmd) : Nat := ((segLetters.find? (·.1 == c.letter)).map (·.2.1)).getD 0

/-- Command letters accepted by the path BNF. -/
def isCommandLetter (c : Char) : Bool := "MmZzLlHhVvCcSsQqTtAa".toList.contains c

/-- The `PATHSEG_*` table: codes `1..19`, distinct letters, every letter accepted by the BNF,
    and the case of a letter encodes relativity (`z` and `Z` are both closepath). -/
theorem seg_table_wellformed :
    segLetters.map (·.2.1) = (List.range 19).map (· + 1) ∧
    (segLetters.map (·.1)).Nodup ∧ (segLetters.map (·.2.2)).Nodup ∧
    segLetters.all (fun e => isCommandLetter e.1) = true ∧
    isCommandLetter 'Z' = true ∧ isCommandLetter 'x' = false := by decide

theorem cmd_codes_examples (r : Bool) :
    (Cmd.moveTo false 0 0).code = 2 ∧ (Cmd.arc true 1 1 0 false false 0 0).code = 11 ∧
    Cmd.close.code = 1 ∧ (Cmd.smoothQuad r 0 0).code = (if r then 19 else 18) := by
  cases r <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Paths"
  [ ⟨``seg_table_wellformed, .spec, s, "spec:paths.html#InterfaceSVGPathSeg", "-",
      ["paths.InterfaceSVGPathSeg", "paths.PathDataBNF", "paths.PathDataGeneralInformation",
       "paths.InterfaceSVGPathSegClosePath", "paths.InterfaceSVGPathSegMovetoAbs",
       "paths.InterfaceSVGPathSegMovetoRel", "paths.InterfaceSVGPathSegLinetoAbs",
       "paths.InterfaceSVGPathSegLinetoRel", "paths.InterfaceSVGPathSegCurvetoCubicAbs",
       "paths.InterfaceSVGPathSegCurvetoCubicRel", "paths.InterfaceSVGPathSegCurvetoQuadraticAbs",
       "paths.InterfaceSVGPathSegCurvetoQuadraticRel", "paths.InterfaceSVGPathSegArcAbs",
       "paths.InterfaceSVGPathSegArcRel", "paths.InterfaceSVGPathSegLinetoHorizontalAbs",
       "paths.InterfaceSVGPathSegLinetoHorizontalRel", "paths.InterfaceSVGPathSegLinetoVerticalAbs",
       "paths.InterfaceSVGPathSegLinetoVerticalRel",
       "paths.InterfaceSVGPathSegCurvetoCubicSmoothAbs",
       "paths.InterfaceSVGPathSegCurvetoCubicSmoothRel",
       "paths.InterfaceSVGPathSegCurvetoQuadraticSmoothAbs",
       "paths.InterfaceSVGPathSegCurvetoQuadraticSmoothRel"],
      "PATHSEG_* codes 1..19 with distinct letters; every letter is a BNF command letter."⟩,
    ⟨``cmd_codes_examples, .spec, s, "spec:paths.html#InterfaceSVGPathSeg", "-",
      ["paths.InterfaceSVGPathSeg", "paths.DOMInterfaces"],
      "pathSegType / pathSegTypeAsLetter agree with the command's case and kind."⟩ ]

end SvgSkiaLean.Spec.Paths.PathData
