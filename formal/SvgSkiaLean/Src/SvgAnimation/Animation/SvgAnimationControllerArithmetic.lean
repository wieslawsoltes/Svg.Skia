import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part08.cs — value arithmetic

  The `by`/`additive`/`accumulate` arithmetic of SMIL animation (SVG 1.1 §19.2.10) over the value
  kinds the controller understands: numbers, lengths (same unit only), number lists (same length
  only) and colours (channel-wise, clamped to a byte). Also the path-data number scanner, colour
  formatting and string→type conversion. Values are modelled with `Int` payloads.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerArithmetic

inductive Value | num (n : Int) | len (unit : Nat) (v : Int) | list (vs : List Int) | color (r g b a : Int)
  deriving DecidableEq, Repr

/-- `ClampToByte`. -/
def clampByte (v : Int) : Int := if v ≤ 0 then 0 else if v ≥ 255 then 255 else v

theorem clamp_byte_range (v : Int) : 0 ≤ clampByte v ∧ clampByte v ≤ 255 := by
  unfold clampByte; split <;> (try split) <;> omega

theorem clamp_byte_monotone (a b : Int) (h : a ≤ b) : clampByte a ≤ clampByte b := by
  unfold clampByte; split <;> split <;> (try split) <;> (try split) <;> omega

def combineLists (f : Int → Int → Int) (a b : List Int) : Option (List Int) :=
  if a.isEmpty ∨ a.length ≠ b.length then none else some ((a.zip b).map fun p => f p.1 p.2)

/-- `TryAddValue` / `TryAddTypedValue`. -/
def add : Value → Value → Option Value
  | .num a, .num b => some (.num (a + b))
  | .len u a, .len w b => if u = w then some (.len u (a + b)) else none
  | .list a, .list b => (combineLists (· + ·) a b).map .list
  | .color r g b a, .color r' g' b' a' => some (.color (clampByte (r + r')) (clampByte (g + g')) (clampByte (b + b')) (clampByte (a + a')))
  | _, _ => none

/-- `TrySubtractValue` / `TrySubtractTypedValue` (colours are not subtracted). -/
def sub : Value → Value → Option Value
  | .num a, .num b => some (.num (a - b))
  | .len u a, .len w b => if u = w then some (.len u (a - b)) else none
  | .list a, .list b => (combineLists (· - ·) a b).map .list
  | _, _ => none

/-- `TryScaleValue` / `TryScaleTypedValue` / `TryScaleNumberList`; factor 0 gives `0`. -/
def scale (k : Int) : Value → Option Value
  | v => if k = 0 then some (.num 0) else match v with
    | .num a => some (.num (a * k))
    | .len u a => some (.len u (a * k))
    | .list a => if a.isEmpty then none else some (.list (a.map (· * k)))
    | .color .. => none

theorem add_mixed_units (u w : Nat) (a b : Int) (h : u ≠ w) : add (.len u a) (.len w b) = none := by
  simp [add, h]

theorem add_same_unit (u : Nat) (a b : Int) : add (.len u a) (.len u b) = some (.len u (a + b)) := by simp [add]

theorem add_color_clamped (r g b a r' g' b' a' : Int) (x : Value) (h : add (.color r g b a) (.color r' g' b' a') = some x) :
    ∃ r'' g'' b'' a'', x = .color r'' g'' b'' a'' ∧ 0 ≤ r'' ∧ r'' ≤ 255 ∧ 0 ≤ a'' ∧ a'' ≤ 255 := by
  simp [add] at h; subst h
  exact ⟨_, _, _, _, rfl, (clamp_byte_range _).1, (clamp_byte_range _).2, (clamp_byte_range _).1, (clamp_byte_range _).2⟩

theorem sub_inverts_add_num (a b : Int) : (add (.num a) (.num b)).bind (fun s => sub s (.num b)) = some (.num a) := by
  simp [add, sub]

theorem sub_color_unsupported (r g b a : Int) (v : Value) : sub (.color r g b a) v = none := by
  cases v <;> rfl

theorem scale_zero (v : Value) : scale 0 v = some (.num 0) := by simp [scale]

theorem scale_one_num (a : Int) : scale 1 (.num a) = some (.num a) := by simp [scale]

theorem scale_empty_list (k : Int) (hk : k ≠ 0) : scale k (.list []) = none := by simp [scale, hk]

theorem combine_lists_mismatch (f : Int → Int → Int) (a b : List Int) (h : a.length ≠ b.length) :
    combineLists f a b = none := by simp [combineLists, h]

theorem combine_lists_length (f : Int → Int → Int) (a b r : List Int) (h : combineLists f a b = some r) :
    r.length = a.length := by
  unfold combineLists at h; split at h
  · simp at h
  · rename_i hc; simp at h; subst h; simp at hc ⊢; omega

/-! ## Interpolation of typed values -/

/-- `TryInterpolateTypedValue` / `TryInterpolateSvgUnit` / `TryInterpolateNumeric` (progress in percent). -/
def lerp (a b p : Int) : Int := a + (b - a) * p / 100

def interpolate (p : Int) : Value → Value → Option Value
  | .num a, .num b => some (.num (lerp a b p))
  | .len u a, .len w b => if u = w then some (.len u (lerp a b p)) else none
  | .color r g b a, .color r' g' b' a' =>
    some (.color (clampByte (lerp r r' p)) (clampByte (lerp g g' p)) (clampByte (lerp b b' p)) (clampByte (lerp a a' p)))
  | _, _ => none

theorem interpolate_endpoints (a b : Int) : interpolate 0 (.num a) (.num b) = some (.num a) ∧ interpolate 100 (.num a) (.num b) = some (.num b) := by
  simp [interpolate, lerp]; omega

theorem interpolate_mixed_units (u w : Nat) (a b p : Int) (h : u ≠ w) : interpolate p (.len u a) (.len w b) = none := by
  simp [interpolate, h]

theorem interpolate_kind_mismatch (a : Int) (vs : List Int) (p : Int) : interpolate p (.num a) (.list vs) = none := rfl

/-! ## Colours -/

/-- `TryGetColor`: `none`, `inherit` and unset paints have no colour. -/
inductive Paint | none | inherit | notSet | colour (r g b a : Int) | deferred (resolved : Option (Int × Int × Int × Int)) | server
  deriving DecidableEq, Repr

def paintColor : Paint → Option (Int × Int × Int × Int)
  | .colour r g b a => some (r, g, b, a)
  | .deferred c => c
  | _ => none

theorem keyword_paints_colorless : paintColor .none = none ∧ paintColor .inherit = none ∧ paintColor .notSet = none := ⟨rfl, rfl, rfl⟩

theorem server_paint_colorless : paintColor .server = none := rfl

/-- `TryGetColor(string)`: blank strings have no colour. -/
def stringColor (blank : Bool) (parsed : Option Paint) : Option (Int × Int × Int × Int) :=
  if blank then none else parsed.bind paintColor

theorem blank_string_colorless (p : Option Paint) : stringColor true p = none := rfl

/-- `TryGetColor(object, owner)`: only paints and strings carry colours. -/
inductive Obj | paint (p : Paint) | str (blank : Bool) (parsed : Option Paint) | other

def objectColor : Obj → Option (Int × Int × Int × Int)
  | .paint p => paintColor p
  | .str b p => stringColor b p
  | .other => none

theorem other_object_colorless : objectColor .other = none := rfl

/-- `FormatColor`: opaque colours use the 6-digit/named form, translucent ones `#rrggbbaa`. -/
inductive ColorFormat | opaque | withAlpha
  deriving DecidableEq, Repr

def colorFormat (a : Int) : ColorFormat := if a = 255 then .opaque else .withAlpha

theorem translucent_keeps_alpha (a : Int) (h : a ≠ 255) : colorFormat a = .withAlpha := by simp [colorFormat, h]

/-! ## Path-data scanner and conversion -/

/-- `IsPathNumberContinuation`: separators and command letters end a number; a sign continues one
    only directly after an exponent marker. -/
def isCommand (c : Char) : Bool := "MmZzLlHhVvCcSsQqTtAa".toList.contains c

def continues (prev : Option Char) (c : Char) : Bool :=
  if c.isWhitespace || c == ',' || isCommand c then false
  else if (c == '-' || c == '+') && prev.isSome then prev == some 'e' || prev == some 'E'
  else true

theorem sign_after_exponent : continues (some 'e') '-' = true ∧ continues (some '5') '-' = false := by decide

theorem command_ends_number (p : Option Char) : continues p 'L' = false := by
  simp [continues, isCommand]

theorem comma_ends_number (p : Option Char) : continues p ',' = false := by simp [continues]

/-- `TryConvertStringToType`: strings pass through; parsed types need a successful parse; other
    types need a string converter. -/
inductive Target | string | unit | float | double | int | converter (canConvert : Bool)

def convert (t : Target) (parsed : Option Value) (s : String) : Option (Sum String Value) :=
  match t with
  | .string => some (.inl s)
  | .converter false => none
  | _ => parsed.map .inr

theorem string_target_passthrough (p : Option Value) (s : String) : convert .string p s = some (.inl s) := rfl

theorem unparsable_value_rejected (t : Target) (s : String) (h : ∀ b, t ≠ .converter b) (h2 : t ≠ .string) :
    convert t none s = none := by
  cases t with
  | string => exact absurd rfl h2
  | converter b => exact absurd rfl (h b)
  | _ => rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part08.cs"
  [ ⟨``sign_after_exponent, .impl, s, f, "L16-L31", ["paths.PathDataBNF"],
      "A sign continues a path number only after an exponent."⟩,
    ⟨``command_ends_number, .impl, s, f, "L16-L31", ["paths.PathDataBNF"],
      "A command letter ends a path number."⟩,
    ⟨``comma_ends_number, .impl, s, f, "L16-L31", ["paths.PathDataBNF"],
      "A comma ends a path number."⟩,
    ⟨``interpolate_kind_mismatch, .impl, s, f, "L57-L81", [],
      "Values of different kinds do not interpolate."⟩,
    ⟨``interpolate_endpoints, .impl, s, f, "L83-L95", ["animate.ValueAttributes"],
      "Numeric interpolation hits both endpoints."⟩,
    ⟨``interpolate_mixed_units, .impl, s, f, "L97-L124", [],
      "Lengths in different units do not interpolate."⟩,
    ⟨``blank_string_colorless, .impl, s, f, "L134-L144", [],
      "Colour interpolation needs two colours."⟩,
    ⟨``translucent_keeps_alpha, .impl, s, f, "L158-L172", ["color.ColorProperty"],
      "Translucent interpolated colours keep their alpha."⟩,
    ⟨``clamp_byte_range, .impl, s, f, "L174-L187", [],
      "Colour channels are clamped to a byte."⟩,
    ⟨``clamp_byte_monotone, .impl, s, f, "L174-L187", [],
      "Byte clamping is monotone."⟩,
    ⟨``keyword_paints_colorless, .impl, s, f, "L228-L256", ["painting.SpecifyingPaint"],
      "none/inherit/unset paints have no colour."⟩,
    ⟨``server_paint_colorless, .impl, s, f, "L228-L256", [],
      "Gradient/pattern paints have no colour."⟩,
    ⟨``other_object_colorless, .impl, s, f, "L214-L226", [],
      "Only paints and strings carry colours."⟩,
    ⟨``string_target_passthrough, .impl, s, f, "L189-L207", [],
      "Strings convert to the string type verbatim."⟩,
    ⟨``add_same_unit, .impl, s, f, "L258-L304", ["animate.AdditionAttributes"],
      "Same-unit lengths add."⟩,
    ⟨``add_mixed_units, .impl, s, f, "L258-L304", ["animate.AdditionAttributes"],
      "Lengths in different units do not add."⟩,
    ⟨``add_color_clamped, .impl, s, f, "L432-L465", ["animate.AdditionAttributes"],
      "Colour addition is clamped per channel."⟩,
    ⟨``sub_inverts_add_num, .impl, s, f, "L306-L341", ["animate.AdditionAttributes"],
      "Subtraction inverts addition for numbers."⟩,
    ⟨``sub_color_unsupported, .impl, s, f, "L467-L488", [],
      "Typed subtraction does not subtract colours."⟩,
    ⟨``scale_zero, .impl, s, f, "L343-L379", ["animate.AdditionAttributes"],
      "Scaling by 0 gives 0."⟩,
    ⟨``scale_one_num, .impl, s, f, "L490-L511", [],
      "Scaling a number by 1 keeps it."⟩,
    ⟨``scale_empty_list, .impl, s, f, "L412-L430", [],
      "An empty number list does not scale."⟩,
    ⟨``combine_lists_mismatch, .impl, s, f, "L391-L410", [],
      "Number lists of different lengths do not combine."⟩,
    ⟨``combine_lists_length, .impl, s, f, "L391-L410", [],
      "Combined number lists keep their length."⟩,
    ⟨``unparsable_value_rejected, .impl, s, f, "L513-L586", [],
      "Unparsable values do not convert."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerArithmetic
