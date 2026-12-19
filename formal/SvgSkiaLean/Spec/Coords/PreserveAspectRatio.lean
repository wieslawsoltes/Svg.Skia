import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §7.7 `viewBox` and §7.8 `preserveAspectRatio` — executable model

  `preserveAspectRatioTransform vb vp par` is the viewBox-to-viewport transform:
  * `align = none`: independent scales `sx = vp.w / vb.w`, `sy = vp.h / vb.h`;
  * otherwise uniform `s = min(sx, sy)` (`meet`) or `max(sx, sy)` (`slice`), and the
    scaled viewBox is aligned at the min / mid / max of the viewport on each axis.

  Correctness theorems live in `Spec/Coords/ViewBox.lean`.
-/

namespace SvgSkiaLean.Spec.Coords.PreserveAspectRatio
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

inductive AlignAxis | min | mid | max
  deriving Repr, DecidableEq, Inhabited

/-- `<align>`: `none` or one of the nine `x{Min,Mid,Max}Y{Min,Mid,Max}` values. -/
inductive Align | none | xy (ax ay : AlignAxis)
  deriving Repr, DecidableEq, Inhabited

inductive MeetOrSlice | meet | slice
  deriving Repr, DecidableEq, Inhabited

/-- `preserveAspectRatio="[defer] <align> [<meetOrSlice>]"`. -/
structure PAR where
  defer : Bool
  align : Align
  mos : MeetOrSlice
  deriving Repr, DecidableEq, Inhabited

/-- The default `xMidYMid meet`. -/
def PAR.default : PAR := ⟨false, .xy .mid .mid, .meet⟩

/-- `viewBox="min-x min-y width height"`. -/
structure ViewBox where
  minX : Rat
  minY : Rat
  w : Rat
  h : Rat
  deriving Repr, DecidableEq

/-- Viewport rectangle (`x`, `y`, `width`, `height`) in the parent user space. -/
structure Viewport where
  x : Rat
  y : Rat
  w : Rat
  h : Rat
  deriving Repr, DecidableEq

/-- Position of the scaled content's start on one axis. -/
def alignStart (a : AlignAxis) (pos size content : Rat) : Rat :=
  match a with
  | .min => pos
  | .mid => pos + (size - content) / 2
  | .max => pos + size - content

/-- The `(sx, sy)` scale factors. -/
def parScale (vb : ViewBox) (vp : Viewport) (par : PAR) : Rat × Rat :=
  let sx := vp.w / vb.w
  let sy := vp.h / vb.h
  match par.align with
  | .none => (sx, sy)
  | .xy _ _ =>
    let s := match par.mos with
      | .meet => rmin sx sy
      | .slice => rmax sx sy
    (s, s)

/-- The viewBox → viewport transform (`translate(tx,ty) scale(sx,sy)`). -/
def preserveAspectRatioTransform (vb : ViewBox) (vp : Viewport) (par : PAR) : Mat :=
  let (sx, sy) := parScale vb vp par
  match par.align with
  | .none => ⟨sx, 0, vp.x - vb.minX * sx, 0, sy, vp.y - vb.minY * sy⟩
  | .xy ax ay =>
    ⟨sx, 0, alignStart ax vp.x vp.w (vb.w * sx) - vb.minX * sx,
     0, sy, alignStart ay vp.y vp.h (vb.h * sy) - vb.minY * sy⟩

/-- The ten `<align>` keywords in specification order. -/
def alignKeywords : List (String × Align) :=
  [("none", .none), ("xMinYMin", .xy .min .min), ("xMidYMin", .xy .mid .min),
   ("xMaxYMin", .xy .max .min), ("xMinYMid", .xy .min .mid), ("xMidYMid", .xy .mid .mid),
   ("xMaxYMid", .xy .max .mid), ("xMinYMax", .xy .min .max), ("xMidYMax", .xy .mid .max),
   ("xMaxYMax", .xy .max .max)]

/-- Parse `[defer] <align> [<meetOrSlice>]` from white-space separated tokens. -/
def parsePAR (toks : List String) : Option PAR :=
  let (defer, rest) := match toks with
    | "defer" :: r => (true, r)
    | r => (false, r)
  match rest with
  | [a] => (alignKeywords.lookup a).map fun al => ⟨defer, al, .meet⟩
  | [a, "meet"] => (alignKeywords.lookup a).map fun al => ⟨defer, al, .meet⟩
  | [a, "slice"] => (alignKeywords.lookup a).map fun al => ⟨defer, al, .slice⟩
  | _ => none

/-- `SVGPreserveAspectRatio.SVG_PRESERVEASPECTRATIO_*` code (NONE = 1 … XMAXYMAX = 10). -/
def Align.code : Align → Nat
  | .none => 1
  | .xy ax ay =>
    let i : AlignAxis → Nat := fun | .min => 0 | .mid => 1 | .max => 2
    2 + i ax + 3 * i ay

/-- `SVG_MEETORSLICE_*` code. -/
def MeetOrSlice.code : MeetOrSlice → Nat | .meet => 1 | .slice => 2

/-- §7.8: for every element but `image`, `defer` is ignored; on `image` it selects the
    referenced content's own value when present. -/
def effectivePAR (isImage : Bool) (own : PAR) (referenced : Option PAR) : PAR :=
  if isImage && own.defer then referenced.getD own else own

/-- `preserveAspectRatio` only applies when `viewBox` is given (except on `image`). -/
def viewportTransform (vb : Option ViewBox) (vp : Viewport) (par : PAR) : Mat :=
  match vb with
  | some b => preserveAspectRatioTransform b vp par
  | none => Mat.translate vp.x vp.y

/-- Parsing examples: default, `none`, `defer`, malformed. -/
theorem parse_par_examples :
    parsePAR ["xMidYMid"] = some PAR.default ∧
    parsePAR ["none", "slice"] = some ⟨false, .none, .slice⟩ ∧
    parsePAR ["defer", "xMinYMax", "slice"] = some ⟨true, .xy .min .max, .slice⟩ ∧
    parsePAR ["xmidymid"] = none ∧ parsePAR [] = none := by decide

/-- Ten align values with distinct names and DOM codes `1..10` in spec order. -/
theorem align_keywords_table :
    alignKeywords.length = 10 ∧ (alignKeywords.map (·.1)).Nodup ∧
    alignKeywords.map (fun p => p.2.code) = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] ∧
    MeetOrSlice.meet.code = 1 ∧ MeetOrSlice.slice.code = 2 := by decide

/-- `defer` only matters on `image`, and only when the referenced content has a value. -/
theorem defer_semantics (own r : PAR) :
    effectivePAR false own (some r) = own ∧
    effectivePAR true { own with defer := true } none = { own with defer := true } ∧
    effectivePAR true { own with defer := true } (some r) = r ∧
    effectivePAR true { own with defer := false } (some r) = { own with defer := false } := by
  simp [effectivePAR]

/-- Without `viewBox`, `preserveAspectRatio` is ignored (only the viewport offset applies). -/
theorem par_ignored_without_viewbox (vp : Viewport) (p q : PAR) :
    viewportTransform none vp p = viewportTransform none vp q := rfl

private theorem lookup_not_defer (a : String) (al : Align) (h : alignKeywords.lookup a = some al) : a ≠ "defer" := by
  rintro rfl
  have : alignKeywords.lookup "defer" = none := by decide
  simp [this] at h

/-- A lone `<align>` token parses iff it is one of the ten `<align>` strings. -/
theorem parse_par_align_one_of (a : String) :
    (parsePAR [a]).isSome = (alignKeywords.lookup a).isSome := by
  by_cases hd : a = "defer"
  · subst hd; rfl
  · simp [parsePAR, hd]

/-- After a valid `<align>`, the second token is accepted iff it is `meet` or `slice`. -/
theorem parse_par_mos_one_of (a m : String) (al : Align) (h : alignKeywords.lookup a = some al) :
    (parsePAR [a, m]).isSome = true ↔ (m = "meet" ∨ m = "slice") := by
  have hd := lookup_not_defer a al h
  by_cases hm : m = "meet"
  · subst hm; simp [parsePAR, hd, h]
  · by_cases hs : m = "slice"
    · subst hs; simp [parsePAR, hd, h]
    · simp [parsePAR, hd, hm, hs]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Coords"
  let a := "spec:coords.html#PreserveAspectRatioAttribute"
  [ ⟨``parse_par_align_one_of, .spec, s, a, "-", ["coords.PreserveAspectRatioAttribute#4"],
      "An <align> token is accepted iff it is one of the ten listed strings."⟩,
    ⟨``parse_par_mos_one_of, .spec, s, a, "-", ["coords.PreserveAspectRatioAttribute#5"],
      "A <meetOrSlice> token after <align> is accepted iff it is meet or slice."⟩,
    ⟨``parse_par_examples, .spec, s, a, "-",
      ["coords.PreserveAspectRatioAttribute#4", "coords.PreserveAspectRatioAttribute#5", "coords.PreserveAspectRatioAttribute", "attribute.preserveAspectRatio"],
      "preserveAspectRatio grammar: [defer] <align> [meet|slice], default xMidYMid meet."⟩,
    ⟨``align_keywords_table, .spec, s, a, "-",
      ["coords.PreserveAspectRatioAttribute", "coords.InterfaceSVGPreserveAspectRatio"],
      "Ten distinct align values with SVG_PRESERVEASPECTRATIO codes 1..10; meet=1, slice=2."⟩,
    ⟨``defer_semantics, .spec, s, a, "-",
      ["coords.PreserveAspectRatioAttribute#2", "coords.PreserveAspectRatioAttribute#3", "coords.PreserveAspectRatioAttribute", "element.image"],
      "defer is honoured only on image and only if the referenced content has a value."⟩,
    ⟨``par_ignored_without_viewbox, .spec, s, a, "-",
      ["coords.PreserveAspectRatioAttribute", "coords.ViewBoxAttribute"],
      "preserveAspectRatio is ignored when viewBox is absent."⟩ ]

end SvgSkiaLean.Spec.Coords.PreserveAspectRatio
