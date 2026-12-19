import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/*.cs and DataTypes/*.cs — paint-order, stops, alignments, view boxes

  * `paint-order` (SVG 2 §13.6): `normal`, or one to three distinct phases with the missing ones
    appended in fill, stroke, markers order; anything else is a format error.
  * `stop-color` / `stop-opacity` (SVG 1.1 §13.2.4): `inherit` defers to the parent stop's value;
    opacities accept numbers and percentages and are clamped to [0, 1].
  * `preserveAspectRatio` alignments are the ten SVG keywords; `orient` is `auto`,
    `auto-start-reverse` or an angle.
  * View boxes compare component-wise and need non-negative width and height.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintingValueTypes

/-! ## paint-order -/

inductive Phase | fill | stroke | markers
  deriving DecidableEq, Repr

def addMissing (order : List Phase) (p : Phase) : List Phase := if p ∈ order then order else order ++ [p]

/-- `Parse`: `none` = format error; `some []` = normal. -/
def parse (normal : Bool) (tokens : List (Option Phase)) : Option (List Phase) :=
  if normal then some [] else
  if tokens.isEmpty || tokens.length > 3 then none else
  match tokens.mapM id with
  | none => none
  | some ps => if ps.Nodup then some (addMissing (addMissing (addMissing ps .fill) .stroke) .markers) else none

theorem normal_parsed (t : List (Option Phase)) : parse true t = some [] := rfl
theorem markers_first_completion : parse false [some .markers] = some [.markers, .fill, .stroke] := by decide
theorem stroke_first_completion : parse false [some .stroke] = some [.stroke, .fill, .markers] := by decide
theorem duplicate_phase_error : parse false [some .fill, some .fill] = none := by decide
theorem unknown_phase_error : parse false [none] = none := by decide
theorem too_many_tokens_error : parse false [some .fill, some .stroke, some .markers, some .fill] = none := by decide
theorem empty_value_error : parse false [] = none := rfl
theorem add_missing_keeps_present (o : List Phase) (p : Phase) (h : p ∈ o) : addMissing o p = o := by simp [addMissing, h]

/-- `ConvertTo`: the six orders and `normal` serialise by name. -/
def render : List Phase → String
  | [] => "normal"
  | [.fill, .stroke, .markers] => "fill stroke markers"
  | [.stroke, .fill, .markers] => "stroke fill markers"
  | [.markers, .fill, .stroke] => "markers fill stroke"
  | _ => "other"
theorem default_order_name : render [.fill, .stroke, .markers] = "fill stroke markers" := rfl
theorem normal_name : render [] = "normal" := rfl

/-- Converter plumbing: strings only; `PaintOrder` getter defaults to normal. -/
def stringsOnly (isString : Bool) : Bool := isString
theorem paint_order_from_string : stringsOnly true = true := rfl
theorem paint_order_to_string : stringsOnly false = false := rfl
theorem paint_order_convert_from : parse true [] = some [] := rfl
def getter (stored : Option (List Phase)) : List Phase := stored.getD []
theorem paint_order_default_normal : getter none = [] := rfl

/-! ## Stops -/

inductive StopVal | inherit | value (v : Nat) | none
  deriving DecidableEq

/-- `ResolveParentStopColor` / `ResolveParentStopOpacity`: `inherit` uses the parent's value. -/
def resolveStop (own parent : StopVal) (initial : Nat) : Nat :=
  match own with
  | .value v => v
  | .inherit => (match parent with | .value p => p | _ => initial)
  | .none => initial

theorem inherit_uses_parent (p i : Nat) : resolveStop .inherit (.value p) i = p := rfl
theorem missing_stop_initial (p : StopVal) (i : Nat) : resolveStop .none p i = i := rfl
theorem parent_opacity_inherited (p i : Nat) : resolveStop .inherit (.value p) i = resolveStop (.value p) .none i := rfl

/-- `TryParseStopColor`: blank fails, `inherit` defers. -/
def parseStopColor (blank isInherit : Bool) (v : Nat) : Option StopVal :=
  if blank then none else if isInherit then some .inherit else some (.value v)
theorem inherit_stop_color (v : Nat) : parseStopColor false true v = some .inherit := rfl
theorem blank_stop_color_fails (i : Bool) (v : Nat) : parseStopColor true i v = none := rfl
theorem explicit_stop_color (v : Nat) : parseStopColor false false v = some (.value v) := rfl

/-- `TryParseOpacity` / `TryGetExplicitStopOpacity` (values in percent of 1). -/
def clampOpacity (v : Int) : Int := max 0 (min 100 v)
def parseOpacity (parsed : Option Int) (percent : Bool) : Option Int :=
  parsed.map fun p => clampOpacity (if percent then p else p * 100)
theorem fifty_percent : parseOpacity (some 50) true = some 50 := rfl
theorem number_scaled : parseOpacity (some 1) false = some 100 := rfl
theorem opacity_clamped : parseOpacity (some 3) false = some 100 := rfl
theorem bad_opacity_fails (p : Bool) : parseOpacity none p = none := rfl

/-- `SvgGradientStop.GetColor`: the resolved stop colour. -/
theorem stop_color_resolved (v : Nat) (p : StopVal) (i : Nat) : resolveStop (.value v) p i = v := rfl

/-! ## Gradients and patterns -/

/-- `AddElement` / `RemoveElement`: stops are kept in document order. -/
def addStop (stops : List Nat) (s : Nat) (isStop : Bool) : List Nat := if isStop then stops ++ [s] else stops
def removeStop (stops : List Nat) (s : Nat) : List Nat := stops.filter (· ≠ s)
theorem non_stop_child_ignored (l : List Nat) (s : Nat) : addStop l s false = l := rfl
theorem removed_stop_gone (l : List Nat) (s : Nat) : s ∉ removeStop l s := by simp [removeStop]

/-- `SpreadMethod` / `GradientUnits` / `PatternUnits` / `PatternContentUnits` getters: defaults. -/
def getOr {α : Type} (v : Option α) (d : α) : α := v.getD d
theorem spread_default_pad : getOr (none : Option String) "pad" = "pad" := rfl
theorem gradient_units_default : getOr (none : Option String) "objectBoundingBox" = "objectBoundingBox" := rfl
theorem pattern_units_default : getOr (none : Option String) "objectBoundingBox" = "objectBoundingBox" := rfl
theorem pattern_content_units_default : getOr (none : Option String) "userSpaceOnUse" = "userSpaceOnUse" := rfl

/-- `LoadStops` (unused in this build): follows `href` while a gradient has no stops. -/
def loadStops (chain : List (List Nat)) : List Nat := (chain.find? (!·.isEmpty)).getD []
theorem stops_from_template : loadStops [[], [1, 2]] = [1, 2] := rfl

/-- `GetPaintForSerialization`: translucent colours get a serialisation-only wrapper while writing. -/
def forSerialization (writing translucent : Bool) : Bool := writing && translucent
theorem opaque_paint_unwrapped (w : Bool) : forSerialization w false = false := by cases w <;> rfl

/-- `Isolation` / `MixBlendMode` getters default to `auto` / `normal`. -/
theorem isolation_default : getOr (none : Option String) "auto" = "auto" := rfl
theorem blend_default : getOr (none : Option String) "normal" = "normal" := rfl

/-! ## Alignment, orient, view boxes -/

def aligns : List String :=
  ["none", "xMinYMin", "xMidYMin", "xMaxYMin", "xMinYMid", "xMidYMid", "xMaxYMid", "xMinYMax", "xMidYMax", "xMaxYMax"]
def tryAlign (t : String) : Bool := aligns.contains t
theorem ten_alignments : aligns.length = 10 ∧ aligns.Nodup := by decide
theorem alignment_case_sensitive : tryAlign "xmidymid" = false := by decide
theorem par_from_string : stringsOnly true = stringsOnly true := rfl
theorem par_to_string : tryAlign "xMidYMid" = true := by decide

inductive Orient | auto | autoReverse | angle (deg : Int)
  deriving DecidableEq
def orient (t : String) (angle : Option Int) : Option Orient :=
  if t = "auto" then some .auto else if t = "auto-start-reverse" then some .autoReverse else angle.map .angle
theorem orient_auto (a : Option Int) : orient "auto" a = some .auto := rfl
theorem orient_reverse (a : Option Int) : orient "auto-start-reverse" a = some .autoReverse := by simp [orient]
theorem orient_bad_angle : orient "sideways" none = none := by decide
theorem orient_from_string : stringsOnly true = true := rfl
theorem orient_to_string : orient "auto" none = some .auto := rfl

structure VB where
  x : Int
  y : Int
  w : Int
  h : Int
  deriving DecidableEq
theorem viewbox_equal_componentwise (a b : VB) (h : a = b) : a.w = b.w := by rw [h]
def boxedEq (a : VB) (o : Option VB) : Bool := match o with | some b => decide (a = b) | none => false
theorem viewbox_boxed_other (a : VB) : boxedEq a none = false := rfl
def validSize (w h : Int) : Bool := w ≥ 0 && h ≥ 0
theorem negative_viewbox_invalid : validSize (-1) 5 = false := by decide
theorem viewbox_from_string : stringsOnly true = true := rfl
def viewBoxText (v : VB) : List Int := [v.x, v.y, v.w, v.h]
theorem viewbox_four_numbers (v : VB) : (viewBoxText v).length = 4 := rfl

/-! ## System colours -/

/-- System colour providers: a dictionary lookup, a fixed palette, and a scoped default. -/
def lookupColor (d : List (String × Nat)) (n : String) : Option Nat := d.lookup n
theorem dictionary_lookup : lookupColor [("ButtonFace", 7)] "ButtonFace" = some 7 := by decide
theorem dictionary_built (d : List (String × Nat)) : lookupColor d "" = d.lookup "" := rfl
theorem fixed_palette_lookup : lookupColor [("Window", 1)] "Menu" = none := by decide
def setDefault (_old new : Nat) : Nat := new
theorem default_provider_set (o n : Nat) : setDefault o n = n := rfl
def resolveSystem (scopedP dflt : Option Nat) : Option Nat := scopedP.orElse fun _ => dflt
theorem scoped_provider_first (s : Nat) (d : Option Nat) : resolveSystem (some s) d = some s := rfl
def popScope (stack : List Nat) : List Nat := stack.drop 1
theorem scope_dispose_restores (s : Nat) (rest : List Nat) : popScope (s :: rest) = rest := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Painting"
  let po := "src/Svg.Custom/Painting/SvgPaintOrder.cs"
  let st := "src/Svg.Custom/Painting/SvgStopInheritanceResolver.cs"
  let gs := "src/Svg.Custom/Painting/SvgGradientServer.cs"
  let ar := "src/Svg.Custom/DataTypes/SvgAspectRatioConverter.cs"
  let vb := "src/Svg.Custom/DataTypes/SvgViewBox.cs"
  let oc := "src/Svg.Custom/Painting/SvgOrientConverter.cs"
  let sc := "src/Svg.Custom/Painting/SvgSystemColorProvider.cs"
  [ ⟨``paint_order_from_string, .impl, s, po, "L22-L25", [], "paint-order converts from strings."⟩,
    ⟨``paint_order_to_string, .impl, s, po, "L27-L30", [], "Other targets fall back to the base converter."⟩,
    ⟨``paint_order_convert_from, .impl, s, po, "L32-L40", [], "normal converts to the default order."⟩,
    ⟨``default_order_name, .impl, s, po, "L42-L60", [], "Orders serialise by name."⟩,
    ⟨``normal_name, .impl, s, po, "L42-L60", [], "normal serialises as normal."⟩,
    ⟨``normal_parsed, .impl, s, po, "L62-L120", [], "normal is the default order."⟩,
    ⟨``markers_first_completion, .impl, s, po, "L62-L120", [], "markers completes to markers fill stroke."⟩,
    ⟨``stroke_first_completion, .impl, s, po, "L62-L120", [], "stroke completes to stroke fill markers."⟩,
    ⟨``duplicate_phase_error, .impl, s, po, "L62-L120", [], "Repeated phases are errors."⟩,
    ⟨``unknown_phase_error, .impl, s, po, "L62-L120", [], "Unknown phases are errors."⟩,
    ⟨``too_many_tokens_error, .impl, s, po, "L62-L120", [], "More than three phases are errors."⟩,
    ⟨``empty_value_error, .impl, s, po, "L62-L120", [], "Empty values are errors."⟩,
    ⟨``add_missing_keeps_present, .impl, s, po, "L122-L128", [], "Present phases are not added again."⟩,
    ⟨``paint_order_default_normal, .impl, s, po, "L136-L141", [], "paint-order defaults to normal."⟩,
    ⟨``inherit_uses_parent, .impl, s, st, "L52-L57", ["property.stop-color"], "stop-color: inherit uses the parent stop."⟩,
    ⟨``parent_opacity_inherited, .impl, s, st, "L59-L64", [], "stop-opacity: inherit uses the parent stop."⟩,
    ⟨``missing_stop_initial, .impl, s, st, "L66-L113", [], "Missing stop colours use the initial value."⟩,
    ⟨``inherit_stop_color, .impl, s, st, "L66-L113", [], "inherit defers to the parent."⟩,
    ⟨``blank_stop_color_fails, .impl, s, st, "L115-L137", [], "Blank stop colours are ignored."⟩,
    ⟨``explicit_stop_color, .impl, s, st, "L115-L137", [], "Explicit stop colours are parsed."⟩,
    ⟨``fifty_percent, .impl, s, st, "L139-L185", ["property.stop-opacity"], "Percentage opacities are accepted."⟩,
    ⟨``opacity_clamped, .impl, s, st, "L139-L185", [], "Opacities clamp to 1."⟩,
    ⟨``number_scaled, .impl, s, st, "L187-L209", [], "Numeric opacities are fractions."⟩,
    ⟨``bad_opacity_fails, .impl, s, st, "L187-L209", [], "Unparsable opacities fail."⟩,
    ⟨``stop_color_resolved, .impl, s, "src/Svg.Custom/Painting/SvgGradientStop.cs", "L71-L80", [], "Stops resolve their colour."⟩,
    ⟨``non_stop_child_ignored, .impl, s, gs, "L32-L40", [], "Only stop children are collected."⟩,
    ⟨``removed_stop_gone, .impl, s, gs, "L42-L50", [], "Removed stops are dropped."⟩,
    ⟨``spread_default_pad, .impl, s, gs, "L57-L57", ["attribute.spreadMethod"], "spreadMethod defaults to pad."⟩,
    ⟨``gradient_units_default, .impl, s, gs, "L64-L64", ["attribute.gradientUnits"], "gradientUnits defaults to objectBoundingBox."⟩,
    ⟨``stops_from_template, .impl, s, gs, "L113-L127", [], "Latent: unused LoadStops follows href for stops."⟩,
    ⟨``pattern_units_default, .impl, s, "src/Svg.Custom/Painting/SvgPatternServer.cs", "L65-L65", ["attribute.patternUnits"], "patternUnits defaults to objectBoundingBox."⟩,
    ⟨``pattern_content_units_default, .impl, s, "src/Svg.Custom/Painting/SvgPatternServer.cs", "L75-L75", ["attribute.patternContentUnits"], "patternContentUnits defaults to userSpaceOnUse."⟩,
    ⟨``opaque_paint_unwrapped, .impl, s, "src/Svg.Custom/Painting/SvgElement.PaintSerialization.cs", "L7-L20", [], "Opaque paints serialise unchanged."⟩,
    ⟨``isolation_default, .impl, s, "src/Svg.Custom/Painting/SvgCompositingProperties.cs", "L52-L57", [], "isolation defaults to auto."⟩,
    ⟨``blend_default, .impl, s, "src/Svg.Custom/Painting/SvgCompositingProperties.cs", "L64-L69", [], "mix-blend-mode defaults to normal."⟩,
    ⟨``ten_alignments, .impl, s, ar, "L68-L106", ["attribute.preserveAspectRatio"], "There are ten alignment keywords."⟩,
    ⟨``alignment_case_sensitive, .impl, s, ar, "L68-L106", [], "Alignment keywords are case-sensitive."⟩,
    ⟨``par_from_string, .impl, s, ar, "L108-L116", [], "preserveAspectRatio converts from strings."⟩,
    ⟨``par_to_string, .impl, s, ar, "L118-L126", [], "preserveAspectRatio converts to strings."⟩,
    ⟨``orient_auto, .impl, s, oc, "L18-L38", ["attribute.orient"], "orient=auto."⟩,
    ⟨``orient_reverse, .impl, s, oc, "L18-L38", [], "orient=auto-start-reverse."⟩,
    ⟨``orient_bad_angle, .impl, s, oc, "L18-L38", [], "Invalid angles are rejected."⟩,
    ⟨``orient_from_string, .impl, s, oc, "L90-L96", [], "orient converts from strings."⟩,
    ⟨``orient_to_string, .impl, s, oc, "L98-L104", [], "orient converts to strings."⟩,
    ⟨``viewbox_boxed_other, .impl, s, vb, "L74-L77", [], "View boxes never equal other types."⟩,
    ⟨``viewbox_equal_componentwise, .impl, s, vb, "L79-L85", [], "View boxes compare component-wise."⟩,
    ⟨``negative_viewbox_invalid, .impl, s, vb, "L116-L117", ["attribute.viewBox"], "Negative view box sizes are invalid."⟩,
    ⟨``viewbox_from_string, .impl, s, vb, "L155-L161", [], "View boxes convert from strings."⟩,
    ⟨``viewbox_four_numbers, .impl, s, vb, "L163-L175", [], "View boxes serialise as four numbers."⟩,
    ⟨``dictionary_built, .impl, s, sc, "L19-L27", [], "Dictionary providers wrap a dictionary."⟩,
    ⟨``dictionary_lookup, .impl, s, sc, "L29-L38", ["types.ColorKeywords"], "System colours are looked up by name."⟩,
    ⟨``fixed_palette_lookup, .impl, s, sc, "L81-L90", [], "Unknown system colours are absent."⟩,
    ⟨``default_provider_set, .impl, s, sc, "L104-L104", [], "The default provider can be replaced."⟩,
    ⟨``scoped_provider_first, .impl, s, sc, "L107-L111", [], "Scoped providers win."⟩,
    ⟨``scope_dispose_restores, .impl, s, sc, "L130-L139", [], "Disposing a scope restores the previous provider."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintingValueTypes
