import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PaintingService.Part01.cs — radial shaders, paint validity, fonts, direction

  Radial gradients default to `cx = cy = r = 50%`, the focal point to the centre and `fr` to 0
  (SVG 1.1 §13.2.3); a negative radius is an error (nothing painted) and `r = 0` paints the last
  stop colour. A fill/stroke is valid unless it is `none` (and, for strokes, the width is
  positive). Font weights and stretches map to the typeface scale (§10.10); `bolder`/`lighter`
  are relative to the parent weight. Direction comes from the nearest declared `direction`
  (`rtl`, `ltr`, `initial`) or an `rl`/`rl-tb` writing mode (§10.7).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingRadialAndFonts

/-! ## CreateTwoPointConicalGradient (L12-L265) -/

inductive Shader where
  | transparent
  | solid (c : Nat)
  | radial (stops : Nat)
  | conical (stops : Nat)
  deriving DecidableEq

def lastOr : Nat → List Nat → Nat
  | d, [] => d
  | _, c :: cs => lastOr c cs

/-- `stops` are the stop colours; `focalAtCenter`: the (corrected) focal point is the centre. -/
def radialShader (finite : Bool) (radius fr : Rat) (focalAtCenter : Bool) (stops : List Nat) : Shader :=
  if radius < 0 then .transparent
  else if !finite then .transparent
  else match stops with
    | [] => .transparent
    | [c] => .solid c
    | c :: cs =>
      if radius = 0 then .solid (lastOr c cs)
      else if max 0 fr = 0 && focalAtCenter then .radial (cs.length + 1) else .conical (cs.length + 1)

theorem radial_negative_radius (f : Bool) (r fr : Rat) (fc : Bool) (s : List Nat) (h : r < 0) :
    radialShader f r fr fc s = .transparent := by simp [radialShader, h]

theorem radial_zero_radius_last_stop (fr : Rat) (fc : Bool) :
    radialShader true 0 fr fc [1, 2, 3] = .solid 3 := by
  have : ¬ (0 : Rat) < 0 := by decide +kernel
  simp [radialShader, this, lastOr]

theorem radial_plain_when_focal_centered :
    radialShader true 5 0 true [1, 2] = .radial 2 ∧ radialShader true 5 1 true [1, 2] = .conical 2 ∧
    radialShader true 5 0 false [1, 2] = .conical 2 := by decide +kernel

/-- Focal attributes default to the (inherited) centre. -/
def focalOrCenter {α : Type} (focal : Option α) (center : α) : α := focal.getD center

theorem focal_defaults_to_center {α : Type} (c : α) : focalOrCenter none c = c := rfl

/-! ## IsValidFill (L300-L305), IsValidStroke (L307-L314), GetOpacityPaint (L316-L328) -/

inductive Paint where
  | null | none | server
  deriving DecidableEq

def isValidFill (p : Paint) : Bool := p == .server

def isValidStroke (p : Paint) (width : Rat) : Bool := p == .server && decide (0 < width)

theorem fill_none_invalid : isValidFill .none = false ∧ isValidFill .null = false ∧ isValidFill .server = true := by decide

theorem stroke_zero_width_invalid (p : Paint) : isValidStroke p 0 = false := by
  have : ¬ (0 : Rat) < 0 := by decide +kernel
  simp [isValidStroke, this]

/-- `GetOpacityPaint`: only partial opacity needs a layer paint (alpha `round(o · 255)`). -/
def opacityPaint (round : Rat → Nat) (o : Rat) : Option Nat := if o < 1 then some (round (o * 255)) else none

theorem opacity_paint_opaque (r : Rat → Nat) : opacityPaint r 1 = none := by
  have : ¬ (1 : Rat) < 1 := by decide +kernel
  simp [opacityPaint, this]

theorem opacity_paint_half (r : Rat → Nat) : opacityPaint r (1 / 2) = some (r (1 / 2 * 255)) := by
  have : (1 / 2 : Rat) < 1 := by decide +kernel
  simp [opacityPaint, this]

/-! ## Font weights (L330-L388, L434-L452) and stretch (L454-L510) -/

inductive Weight where
  | inherit | bolder | lighter | normal | bold
  | w100 | w200 | w300 | w400 | w500 | w600 | w700 | w800 | w900
  deriving DecidableEq

/-- `ToFontStyleWeight`: numeric typeface weight; unresolved keywords give 400. -/
def toTypefaceWeight : Weight → Nat
  | .w100 => 100 | .w200 => 200 | .w300 => 300 | .normal | .w400 => 400 | .w500 => 500
  | .w600 => 600 | .bold | .w700 => 700 | .w800 => 800 | .w900 => 900
  | .inherit | .bolder | .lighter => 400

theorem typeface_weight_keywords :
    toTypefaceWeight .bold = 700 ∧ toTypefaceWeight .normal = 400 ∧ toTypefaceWeight .bolder = 400 := by decide

theorem typeface_weight_range (w : Weight) : 100 ≤ toTypefaceWeight w ∧ toTypefaceWeight w ≤ 900 := by
  cases w <;> decide

/-- `NormalizeRelativeFontWeight`. -/
def normalizeWeight : Weight → Weight
  | .normal => .w400
  | .bold => .w700
  | w => w

theorem normalize_weight_idempotent (w : Weight) : normalizeWeight (normalizeWeight w) = normalizeWeight w := by
  cases w <;> rfl

/-- `GetComputedFontWeight`: a missing parent counts as `normal`. -/
def computedWeight (resolve : Weight → Weight) : Option Weight → Weight
  | none => .normal
  | some w => normalizeWeight (resolve w)

theorem computed_weight_root (r : Weight → Weight) : computedWeight r none = .normal := rfl

theorem computed_weight_normalized (w : Weight) : computedWeight id (some .bold) = .w700 ∧
    computedWeight id (some w) = normalizeWeight w := ⟨rfl, rfl⟩

inductive Stretch where
  | inherit | normal | wider | narrower
  | ultraCondensed | extraCondensed | condensed | semiCondensed
  | semiExpanded | expanded | extraExpanded | ultraExpanded
  deriving DecidableEq

/-- `ToFontStyleWidth`: typeface width 1-9; unresolved keywords give 5 (normal). -/
def toTypefaceWidth : Stretch → Nat
  | .ultraCondensed => 1 | .extraCondensed => 2 | .condensed => 3 | .semiCondensed => 4
  | .semiExpanded => 6 | .expanded => 7 | .extraExpanded => 8 | .ultraExpanded => 9
  | _ => 5

theorem typeface_width_range (s : Stretch) : 1 ≤ toTypefaceWidth s ∧ toTypefaceWidth s ≤ 9 := by cases s <;> decide

theorem typeface_width_relative_normal :
    toTypefaceWidth .wider = 5 ∧ toTypefaceWidth .narrower = 5 ∧ toTypefaceWidth .inherit = 5 := by decide

/-! ## Direction and writing mode (L512-L589) -/

def lower (s : List Char) : List Char := s.map Char.toLower

/-- `TryResolveDeclaredDirection` on a trimmed value. -/
def declaredDirection (v : List Char) : Option Bool :=
  if lower v == "rtl".toList then some true
  else if lower v == "ltr".toList || lower v == "initial".toList then some false
  else none

theorem declared_direction_examples :
    declaredDirection "RTL".toList = some true ∧ declaredDirection "initial".toList = some false ∧
    declaredDirection "inherit".toList = none := by decide

/-- `IsRightToLeftWritingModeValue`. -/
def rtlWritingMode (v : List Char) : Bool := lower v == "rl".toList || lower v == "rl-tb".toList

theorem rtl_writing_mode_examples :
    rtlWritingMode "rl-tb".toList = true ∧ rtlWritingMode "lr".toList = false ∧ rtlWritingMode "tb".toList = false := by
  decide

/-- One ancestor: its declared direction (resolved), whether it is a `tspan`, its writing mode. -/
structure Anc where
  direction : Option Bool
  isSpan : Bool
  writingMode : Option (List Char)

/-- `IsRightToLeft`: the nearest declared direction wins; `rl` writing modes (not on spans)
    imply right-to-left. -/
def isRightToLeft : List Anc → Bool
  | [] => false
  | a :: rest =>
    match a.direction with
    | some d => d
    | none =>
      if a.isSpan && a.writingMode.isSome then isRightToLeft rest
      else match a.writingMode with
        | some wm => if rtlWritingMode wm then true else isRightToLeft rest
        | none => isRightToLeft rest

theorem rtl_nearest_direction_wins (rest : List Anc) (s : Bool) (wm : Option (List Char)) :
    isRightToLeft (⟨some false, s, wm⟩ :: rest) = false := rfl

theorem rtl_span_writing_mode_ignored (wm : List Char) (rest : List Anc) :
    isRightToLeft (⟨none, true, some wm⟩ :: rest) = isRightToLeft rest := rfl

def verticalWritingMode (v : List Char) : Bool :=
  lower v == "tb".toList || lower v == "tb-rl".toList || lower v == "vertical-rl".toList || lower v == "vertical-lr".toList

/-- `IsVerticalWritingMode`: the nearest non-span writing mode decides. -/
def isVertical : List Anc → Bool
  | [] => false
  | a :: rest =>
    if a.isSpan && a.writingMode.isSome then isVertical rest
    else match a.writingMode with
      | some wm => verticalWritingMode wm
      | none => isVertical rest

theorem vertical_examples :
    isVertical [⟨none, false, some "tb".toList⟩] = true ∧
    isVertical [⟨none, true, some "tb".toList⟩, ⟨none, false, some "lr".toList⟩] = false ∧
    isVertical [] = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  let f := "src/Svg.Model/Services/PaintingService.Part01.cs"
  [ ⟨``radial_negative_radius, .impl, s, f, "L12-L265", ["pservers.RadialGradients"], "Negative radii paint nothing."⟩,
    ⟨``radial_zero_radius_last_stop, .impl, s, f, "L12-L265", ["pservers.RadialGradients"], "r = 0 paints the last stop."⟩,
    ⟨``radial_plain_when_focal_centered, .impl, s, f, "L12-L265", ["pservers.RadialGradients"], "Centred focal points use radial shaders."⟩,
    ⟨``focal_defaults_to_center, .impl, s, f, "L12-L265", ["pservers.RadialGradients"], "fx/fy default to cx/cy."⟩,
    ⟨``fill_none_invalid, .impl, s, f, "L300-L305", ["painting.SpecifyingPaint"], "fill:none is not painted."⟩,
    ⟨``stroke_zero_width_invalid, .impl, s, f, "L307-L314", ["property.stroke-width"], "Zero-width strokes are not painted."⟩,
    ⟨``opacity_paint_opaque, .impl, s, f, "L316-L328", ["masking.ObjectAndGroupOpacityProperties"], "Opaque groups need no layer."⟩,
    ⟨``opacity_paint_half, .impl, s, f, "L316-L328", ["masking.ObjectAndGroupOpacityProperties"], "Partial opacity sets the alpha."⟩,
    ⟨``typeface_weight_keywords, .impl, s, f, "L330-L388", ["property.font-weight"], "Weight keywords map to numbers."⟩,
    ⟨``typeface_weight_range, .impl, s, f, "L330-L388", ["property.font-weight"], "Weights stay in 100-900."⟩,
    ⟨``computed_weight_root, .impl, s, f, "L434-L442", ["property.font-weight"], "The root weight is normal."⟩,
    ⟨``computed_weight_normalized, .impl, s, f, "L434-L442", ["property.font-weight"], "Computed weights are numeric."⟩,
    ⟨``normalize_weight_idempotent, .impl, s, f, "L444-L452", ["property.font-weight"], "Normalising twice changes nothing."⟩,
    ⟨``typeface_width_range, .impl, s, f, "L454-L510", ["property.font-stretch"], "Widths stay in 1-9."⟩,
    ⟨``typeface_width_relative_normal, .impl, s, f, "L454-L510", ["property.font-stretch"], "Relative stretches give normal."⟩,
    ⟨``rtl_nearest_direction_wins, .impl, s, f, "L512-L540", ["property.direction"], "The nearest direction decides."⟩,
    ⟨``rtl_span_writing_mode_ignored, .impl, s, f, "L512-L540", ["property.writing-mode"], "Span writing modes are ignored."⟩,
    ⟨``vertical_examples, .impl, s, f, "L542-L562", ["property.writing-mode"], "tb writing modes are vertical."⟩,
    ⟨``declared_direction_examples, .impl, s, f, "L564-L582", ["property.direction"], "rtl, ltr and initial resolve."⟩,
    ⟨``rtl_writing_mode_examples, .impl, s, f, "L584-L589", ["property.writing-mode"], "rl and rl-tb are right-to-left."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingRadialAndFonts
