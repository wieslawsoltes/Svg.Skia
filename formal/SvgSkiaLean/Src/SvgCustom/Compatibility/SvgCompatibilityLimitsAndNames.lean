import SvgSkiaLean.Core.LawEntry

/-!
  # Compatibility limits, style names and id references (src/Svg.Custom/Compatibility)

  Processing limits bound nesting and work (`CheckDepth`, the processing-depth scope, which
  resets the reference counter when the outermost scope ends). Style attribute names are
  matched case-insensitively once they contain an upper-case ASCII letter; `isolation` and
  `mix-blend-mode` are CSS-only. Paint properties are the colour/paint ones (SVG 1.1 §11.2,
  §12.2). `GetElementById(Uri)` only resolves references with a fragment (§5.3.2). Limit
  exceptions say which kind of limit was exceeded.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLimitsAndNames

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

/-! ## SvgProcessingLimits (L32-L38, L55-L79, L124-L131) -/

/-- `CheckDepth`: `none` when the limit is exceeded (the exception). -/
def checkDepth (depth maximum : Nat) : Option Unit := if depth > maximum then none else some ()

theorem check_depth_boundary : checkDepth 256 256 = some () ∧ checkDepth 257 256 = none := ⟨rfl, rfl⟩

/-- `Enter`: `(new depth, reference counter)`; the outermost scope resets the counter. -/
def enter (depth counter maximum : Nat) (stackOk : Bool) : Option (Nat × Nat) :=
  if depth + 1 > maximum || !stackOk then none
  else some (depth + 1, if depth = 0 then 0 else counter)

theorem enter_outermost_resets (c : Nat) : enter 0 c 256 true = some (1, 0) := rfl

theorem enter_limits (c : Nat) : enter 256 c 256 true = none ∧ enter 3 c 256 false = none := by
  constructor <;> simp [enter]

/-- `RecursionScope.Dispose`: restores the previous depth; leaving the outermost scope resets. -/
def dispose (previous counter : Nat) : Nat × Nat := (previous, if previous = 0 then 0 else counter)

theorem dispose_outermost (c : Nat) : dispose 0 c = (0, 0) ∧ dispose 2 c = (2, c) := ⟨rfl, rfl⟩

/-! ## SvgStyleAttributeNames (L128-L251) -/

def styleNames : List Str :=
  ["alignment-baseline", "baseline-shift", "clip", "clip-path", "clip-rule", "color", "color-interpolation",
   "color-interpolation-filters", "color-profile", "color-rendering", "cx", "cy", "cursor", "d", "direction", "display",
   "dominant-baseline", "enable-background", "fill", "fill-opacity", "fill-rule", "filter", "flood-color",
   "flood-opacity", "font", "font-family", "font-feature-settings", "font-kerning", "font-size", "font-size-adjust",
   "font-stretch", "font-style", "font-variant", "font-variant-ligatures", "font-weight",
   "glyph-orientation-horizontal", "glyph-orientation-vertical", "height", "image-rendering", "inline-size",
   "isolation", "kerning", "letter-spacing", "line-break", "line-height", "lighting-color", "marker", "marker-end",
   "marker-mid", "marker-start", "mask", "mask-type", "mix-blend-mode", "opacity", "overflow", "overflow-wrap",
   "paint-order", "pointer-events", "r", "rx", "ry", "shape-rendering", "shape-inside", "shape-subtract",
   "shape-padding", "shape-margin", "shape-image-threshold", "stop-color", "stop-opacity", "stroke",
   "stroke-dasharray", "stroke-dashoffset", "stroke-linecap", "stroke-linejoin", "stroke-miterlimit",
   "stroke-opacity", "stroke-width", "text-anchor", "text-decoration", "text-overflow", "text-rendering",
   "text-transform", "text-wrap-mode", "transform-box", "transform-origin", "unicode-bidi", "vector-effect",
   "visibility", "white-space", "white-space-collapse", "white-space-trim", "width", "word-break", "word-spacing",
   "writing-mode", "x", "y"].map String.toList

/-- `ContainsIgnoreCase` (L148-L251). -/
def containsIgnoreCase (n : Str) : Bool := styleNames.contains (lower n)

theorem contains_ignore_case_examples :
    containsIgnoreCase "Stroke-Width".toList = true ∧ containsIgnoreCase "FILL".toList = true ∧
    containsIgnoreCase "href".toList = false := by decide

/-- `ContainsAsciiUppercase` (L135-L146). -/
def hasAsciiUpper (n : Str) : Bool := n.any fun c => 'A' ≤ c ∧ c ≤ 'Z'

theorem ascii_upper_examples : hasAsciiUpper "fill".toList = false ∧ hasAsciiUpper "fIll".toList = true := by decide

/-- `IsCssOnlyProperty` (L128-L133). -/
def isCssOnly (n : Option Str) : Bool := match n with
  | some s => lower s == "isolation".toList || lower s == "mix-blend-mode".toList
  | none => false

theorem css_only_examples : isCssOnly (some "Isolation".toList) = true ∧ isCssOnly none = false ∧
    isCssOnly (some "opacity".toList) = false := by decide

/-! ## SvgCssPaintDeclarationValidator.IsPaintProperty (L29-L37) -/

def paintNames : List Str := ["color", "fill", "flood-color", "lighting-color", "stop-color", "stroke"].map String.toList

def isPaintProperty (n : Str) : Bool := paintNames.contains (lower n)

theorem paint_property_examples : isPaintProperty "Fill".toList = true ∧ isPaintProperty "fill-opacity".toList = false := by
  decide

/-! ## SvgDocument.GetElementById(Uri) (L21-L41) -/

/-- `none` for a null URI; absolute URIs need a non-blank fragment, relative ones a `#`. -/
def resolvable (uri : Option (Bool × Str × Str)) : Bool :=
  match uri with
  | none => false
  | some (absolute, fragment, original) =>
    if absolute then !(fragment.all Char.isWhitespace) else original.contains '#'

theorem resolvable_examples :
    resolvable none = false ∧ resolvable (some (false, [], "#a".toList)) = true ∧
    resolvable (some (false, [], "a_svg".toList)) = false ∧ resolvable (some (true, [], [])) = false := by decide

/-! ## SvgProcessingLimitException.CreateMessage (L50-L59) -/

inductive LimitKind where
  | depth | referenceCount | executionStack | other
  deriving DecidableEq

/-- The message family per kind; unknown kinds throw (`none`). -/
def messageKind : LimitKind → Option Str
  | .depth => some "depth limit".toList
  | .referenceCount => some "reference count limit".toList
  | .executionStack => some "execution stack".toList
  | .other => none

theorem message_kinds : messageKind .depth = some "depth limit".toList ∧ messageKind .other = none := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let d := "src/Svg.Custom/Compatibility/"
  let r := ["conform.ConformingSVGViewers"]
  [ ⟨``check_depth_boundary, .impl, "Svg.Custom/SvgProcessingLimits", d ++ "SvgProcessingLimits.cs", "L32-L38", r, "Depth equal to the limit passes."⟩,
    ⟨``enter_outermost_resets, .impl, "Svg.Custom/SvgProcessingLimits", d ++ "SvgProcessingLimits.cs", "L55-L79", r, "The outermost scope resets the counter."⟩,
    ⟨``enter_limits, .impl, "Svg.Custom/SvgProcessingLimits", d ++ "SvgProcessingLimits.cs", "L55-L79", r, "Too deep or no stack fails."⟩,
    ⟨``dispose_outermost, .impl, "Svg.Custom/SvgProcessingLimits", d ++ "SvgProcessingLimits.cs", "L124-L131", r, "Leaving restores the depth."⟩,
    ⟨``css_only_examples, .impl, "Svg.Custom/SvgStyleAttributeNames", d ++ "SvgStyleAttributeNames.cs", "L128-L133",
      ["styling.UsingPresentationAttributes"], "isolation and mix-blend-mode are CSS-only."⟩,
    ⟨``ascii_upper_examples, .impl, "Svg.Custom/SvgStyleAttributeNames", d ++ "SvgStyleAttributeNames.cs", "L135-L146",
      ["styling.CaseSensitivity"], "Upper-case detection."⟩,
    ⟨``contains_ignore_case_examples, .impl, "Svg.Custom/SvgStyleAttributeNames", d ++ "SvgStyleAttributeNames.cs", "L148-L251",
      ["styling.CaseSensitivity"], "Style names match case-insensitively."⟩,
    ⟨``paint_property_examples, .impl, "Svg.Custom/SvgCssPaintDeclarationValidator", d ++ "SvgCssPaintDeclarationValidator.cs",
      "L29-L37", ["painting.SpecifyingPaint"], "Paint properties are listed."⟩,
    ⟨``resolvable_examples, .impl, "Svg.Custom/SvgDocument", d ++ "SvgDocument.ReferenceResolution.cs", "L21-L41",
      ["linking.IRIReference"], "References need a fragment."⟩,
    ⟨``message_kinds, .impl, "Svg.Custom/SvgProcessingLimitException", d ++ "SvgProcessingLimitException.cs", "L50-L59", r,
      "Messages name the limit kind."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityLimitsAndNames
