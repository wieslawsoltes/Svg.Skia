import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Text/SvgText2Properties.cs — `white-space` attribute round trip.

  `SvgWhiteSpaceConverter` uses kebab-case names but overrides `NoWrap` to the CSS keyword
  `nowrap`; the `WhiteSpace` getter defaults to `Normal` when no computed value exists.
-/

namespace SvgSkiaLean.Src.SvgCustom.Text.SvgText2WhiteSpaceSerialization

inductive WhiteSpace | normal | pre | noWrap | preWrap | breakSpaces | preLine
  deriving DecidableEq, Repr

/-- `ConvertTo` with the `NoWrap` override. -/
def serialize : WhiteSpace → String
  | .normal => "normal" | .pre => "pre" | .noWrap => "nowrap" | .preWrap => "pre-wrap"
  | .breakSpaces => "break-spaces" | .preLine => "pre-line"

/-- The generic kebab-case name the base converter would produce. -/
def kebab : WhiteSpace → String
  | .noWrap => "no-wrap" | w => serialize w

def parse (s : String) : Option WhiteSpace :=
  if s = "normal" then some .normal else if s = "pre" then some .pre
  else if s = "nowrap" then some .noWrap else if s = "pre-wrap" then some .preWrap
  else if s = "break-spaces" then some .breakSpaces else if s = "pre-line" then some .preLine
  else none

theorem serialize_round_trip (w : WhiteSpace) : parse (serialize w) = some w := by
  cases w <;> simp [serialize, parse]

/-- The override is needed: the kebab-case form of `NoWrap` is not a CSS keyword. -/
theorem nowrap_override_needed : parse (kebab .noWrap) = none := by
  simp [kebab, parse]

theorem serialize_injective (a b : WhiteSpace) (h : serialize a = serialize b) : a = b := by
  have := congrArg parse h
  simpa [serialize_round_trip] using this

/-- Getter default (`TryGetWhiteSpace` failed → `Normal`). -/
def getWhiteSpace (computed : Option WhiteSpace) : WhiteSpace := computed.getD .normal

theorem white_space_defaults_to_normal : getWhiteSpace none = .normal := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Text/SvgText2Properties"
  let f := "src/Svg.Custom/Text/SvgText2Properties.cs"
  [
    ⟨``serialize_round_trip, .impl, s, f, "L19-L35", ["text.WhiteSpace"],
      "white-space keywords round-trip through serialization."⟩,
    ⟨``nowrap_override_needed, .impl, s, f, "L25-L33", ["text.WhiteSpace"],
      "NoWrap must serialize as nowrap, not the kebab-case no-wrap."⟩,
    ⟨``serialize_injective, .impl, s, f, "L19-L35", ["text.WhiteSpace"],
      "Distinct white-space values serialize differently."⟩,
    ⟨``white_space_defaults_to_normal, .impl, s, f, "L52-L61", ["text.WhiteSpace"],
      "white-space defaults to normal."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Text.SvgText2WhiteSpaceSerialization
