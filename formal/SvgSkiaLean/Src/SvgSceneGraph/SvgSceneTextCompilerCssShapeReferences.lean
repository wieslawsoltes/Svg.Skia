import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part23.cs / Part25.cs — shape references and CSS values

  Part23: the three `TryResolveShapeTextShape` overloads (url reference, own `shape-margin` of the
  referenced element), `TryResolveShapeSpacing`, `TryResolveBasicShapeTextShape` with its local
  `TryBuildBasicShapePath`, and `TryResolveShapeBox`.
  Part25: `SplitCssShapeReferenceList` (top-level splitting) with its local `AddPart` (a box keyword
  joins the adjacent shape), `TryResolveCssShapeCenter`, `TryResolveCssPositionPair`,
  `TryResolveCssShapeLength` and `TryCreateCssReferenceUris`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeReferences

/-- `TryResolveShapeTextShape(string)`: needs a url reference. -/
def fromValue {S : Type} (uri : Option Nat) (resolve : Nat → Option S) : Option S := uri.bind resolve

theorem from_value_no_uri {S : Type} (r : Nat → Option S) : fromValue none r = none := rfl

/-- Referenced shapes keep their own `shape-margin` when an asset loader is available. -/
def referencedMargin (hasLoader : Bool) (own : Option Rat) (margin : Rat) : Rat :=
  if hasLoader then own.getD margin else margin

theorem referenced_margin_own (o m : Rat) : referencedMargin true (some o) m = o := rfl

theorem referenced_margin_no_loader (o : Option Rat) (m : Rat) : referencedMargin false o m = m := rfl

def shapeOk (width height : Rat) : Bool := decide (0 < width) && decide (0 < height)

theorem shape_flat (w : Rat) : shapeOk w 0 = false := by simp [shapeOk]

/-- `TryResolveShapeSpacing`: computed and resolved, or nothing. -/
def spacing (computed : Option Rat) (valid : Rat → Bool) : Option Rat :=
  match computed with
  | some v => if valid v then some v else none
  | none => none

theorem spacing_missing (f : Rat → Bool) : spacing none f = none := rfl

/-- `TryBuildBasicShapePath`: empty text is the reference box; otherwise inset, circle, ellipse
    and polygon are tried in order. -/
inductive Built where
  | box
  | inset
  | circle
  | ellipse
  | polygon
  deriving DecidableEq

def buildShape (empty inset circle ellipse polygon : Bool) : Option Built :=
  if empty then some .box else if inset then some .inset else if circle then some .circle
  else if ellipse then some .ellipse else if polygon then some .polygon else none

theorem build_empty_is_box (i c e p : Bool) : buildShape true i c e p = some .box := rfl

theorem build_inset_before_circle (e p : Bool) : buildShape false true true e p = some .inset := rfl

/-- `TryResolveBasicShapeTextShape`: a failed build retries against the viewport box. -/
def basicShape (first : Option Built) (boxIsViewport : Bool) (retry : Option Built) : Option Built :=
  match first with
  | some b => some b
  | none => if boxIsViewport then none else retry

theorem basic_shape_retry (r : Option Built) : basicShape none false r = r := rfl

theorem basic_shape_no_retry_on_viewport (r : Option Built) : basicShape none true r = none := rfl

/-- `TryResolveShapeBox`: a keyword needs a shape on its other side. -/
inductive BoxForm where
  | keywordOnly
  | leading (shapeEmpty : Bool)
  | trailing (shapeEmpty : Bool)
  | plain

def shapeBox (blank : Bool) (form : BoxForm) (keywordOk : Bool) : Bool :=
  if blank then false else
  match form with
  | .keywordOnly => keywordOk
  | .leading e => !e && keywordOk
  | .trailing e => !e && keywordOk
  | .plain => true

theorem shape_box_plain : shapeBox false .plain false = true := rfl

theorem shape_box_leading_empty (k : Bool) : shapeBox false (.leading true) k = false := rfl

/-- `AddPart`: a box keyword joins the preceding shape, and a shape joins a preceding keyword. -/
inductive Part where
  | shape
  | box
  | other
  | joined
  deriving DecidableEq

def addPart (parts : List Part) (p : Part) : List Part :=
  match parts.getLast?, p with
  | some .shape, .box => parts.dropLast ++ [.joined]
  | some .box, .shape => parts.dropLast ++ [.joined]
  | _, _ => parts ++ [p]

theorem add_part_joins : addPart [.shape] .box = [.joined] ∧ addPart [.box] .shape = [.joined] := by decide

theorem add_part_length (ps : List Part) (p : Part) : (addPart ps p).length ≤ ps.length + 1 := by
  unfold addPart; split <;> simp

/-- `SplitCssShapeReferenceList`: split at top-level whitespace and commas. -/
def splitTop : List Char → Nat → List Char → List (List Char)
  | [], _, cur => if cur.isEmpty then [] else [cur.reverse]
  | c :: cs, d, cur =>
    if c = '(' then splitTop cs (d + 1) (c :: cur)
    else if c = ')' then splitTop cs (d - 1) (c :: cur)
    else if d = 0 ∧ (c = ' ' ∨ c = ',') then
      (if cur.isEmpty then [] else [cur.reverse]) ++ splitTop cs d []
    else splitTop cs d (c :: cur)

theorem split_keeps_function : splitTop "circle(1 2) b".toList 0 [] = ["circle(1 2)".toList, "b".toList] := by decide

/-- `TryResolveCssShapeLength`: keywords and percentages. -/
inductive Axis where
  | horizontal
  | vertical
  | other
  deriving DecidableEq

inductive Tok where
  | left
  | right
  | top
  | bottom
  | center
  | percent (p : Rat)
  | length (v : Rat)

def shapeLength (w h : Rat) (axis : Axis) : Tok → Rat
  | .percent p => (if axis = .vertical then h else if axis = .horizontal then w else min w h) * p / 100
  | .center => if axis = .vertical then h * (1 / 2) else w * (1 / 2)
  | .left => 0
  | .top => 0
  | .right => w
  | .bottom => h
  | .length v => v

theorem shape_length_full_percent (w h : Rat) : shapeLength w h .horizontal (.percent 100) = w := by
  simp [shapeLength]; grind

theorem shape_length_other_basis (w h p : Rat) :
    shapeLength w h .other (.percent p) = min w h * p / 100 := by simp [shapeLength]

/-- `TryResolveCssPositionPair`: near edges add the offset, far edges subtract it. -/
def positionPair (side : Tok) (offset near far : Rat) : Option Rat :=
  match side with
  | .left => some (near + offset)
  | .top => some (near + offset)
  | .right => some (far - offset)
  | .bottom => some (far - offset)
  | _ => none

theorem position_pair_far (o n f : Rat) : positionPair .right o n f = some (f - o) := rfl

theorem position_pair_bad_side (o n f : Rat) : positionPair .center o n f = none := rfl

/-- `IsCssVerticalFirstKeywordPair`: a vertical keyword first, or a horizontal keyword second. -/
def isVertical : Tok → Bool | .top | .bottom => true | _ => false
def isHorizontal : Tok → Bool | .left | .right => true | _ => false
def isKeyword : Tok → Bool | .center => true | t => isVertical t || isHorizontal t

def swapPair (a b : Tok) : Bool := (isVertical a && isKeyword b) || (isHorizontal b && isKeyword a)

/-- `TryResolveCssShapeCenter` with two tokens: keyword pairs written vertical-first are swapped
    (CSS Values 4 `<position>`), then the first is horizontal and the second vertical. -/
def center2 (left top w h : Rat) (a b : Tok) : Rat × Rat :=
  let (x, y) := if swapPair a b then (b, a) else (a, b)
  (left + shapeLength w h .horizontal x, top + shapeLength w h .vertical y)

theorem center_two_lengths (l t w h x y : Rat) : center2 l t w h (.length x) (.length y) = (l + x, t + y) := by
  simp [center2, swapPair, isVertical, isHorizontal, isKeyword, shapeLength]

theorem vertical_first_pair_swapped : swapPair .top .right = true ∧ swapPair .bottom .center = true := by decide
theorem horizontal_first_pair_kept : swapPair .right .top = false ∧ swapPair .center .top = false := by decide
theorem vertical_keywords : isVertical .top = true ∧ isVertical .left = false := by decide
theorem horizontal_keywords : isHorizontal .right = true ∧ isHorizontal .bottom = false := by decide
theorem center_is_keyword : isKeyword .center = true := rfl

/-- Fixed (was DEFECT): `at top right` resolves to the top-right corner, like `at right top`. -/
theorem center_keyword_order_independent (l t w h : Rat) :
    center2 l t w h .top .right = center2 l t w h .right .top := by
  simp [center2, swapPair, isVertical, isHorizontal, isKeyword]

/-- `TryCreateCssReferenceUris`: quotes around a url are removed. -/
def stripQuotes (s : List Char) : List Char :=
  match s with
  | q :: rest =>
    if (q = '\'' ∨ q = '"') ∧ rest.getLast? = some q then rest.dropLast else s
  | [] => []

theorem strip_quotes_single : stripQuotes "'#a'".toList = "#a".toList := by decide

theorem strip_quotes_unquoted : stripQuotes "#a".toList = "#a".toList := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f3 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part23.cs"
  let f5 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part25.cs"
  [ ⟨``from_value_no_uri, .impl, s, f3, "L122-L135", [], "Shape references need a url."⟩,
    ⟨``referenced_margin_own, .impl, s, f3, "L146-L183", [], "Referenced shapes use their own shape-margin."⟩,
    ⟨``referenced_margin_no_loader, .impl, s, f3, "L146-L183", [], "Without a loader the inherited margin is used."⟩,
    ⟨``shape_flat, .impl, s, f3, "L146-L183", [], "Flat referenced shapes are rejected."⟩,
    ⟨``spacing_missing, .impl, s, f3, "L198-L210", [], "Missing shape spacing does not resolve."⟩,
    ⟨``basic_shape_retry, .impl, s, f3, "L260-L327", [], "Failed basic shapes retry against the viewport."⟩,
    ⟨``basic_shape_no_retry_on_viewport, .impl, s, f3, "L260-L327", [], "Viewport-boxed shapes are not retried."⟩,
    ⟨``build_empty_is_box, .impl, s, f3, "L300-L326", [], "A bare box keyword shapes the reference box."⟩,
    ⟨``build_inset_before_circle, .impl, s, f3, "L300-L326", [], "Inset is parsed before circle."⟩,
    ⟨``shape_box_plain, .impl, s, f3, "L329-L374", [], "Shapes without a box keyword use the viewport."⟩,
    ⟨``shape_box_leading_empty, .impl, s, f3, "L329-L374", [], "A box keyword needs a shape after it."⟩,
    ⟨``split_keeps_function, .impl, s, f5, "L54-L132", [], "Shape lists split only at the top level."⟩,
    ⟨``add_part_joins, .impl, s, f5, "L61-L90", [], "Box keywords join their shape."⟩,
    ⟨``add_part_length, .impl, s, f5, "L61-L90", [], "Adding a part adds at most one entry."⟩,
    ⟨``center_two_lengths, .impl, s, f5, "L151-L232", [], "Two lengths position the shape centre."⟩,
    ⟨``vertical_first_pair_swapped, .impl, s, f5, "L236-L240", [], "Vertical-first keyword pairs are swapped."⟩,
    ⟨``horizontal_first_pair_kept, .impl, s, f5, "L236-L240", [], "Horizontal-first keyword pairs are kept."⟩,
    ⟨``vertical_keywords, .impl, s, f5, "L242-L246", [], "top and bottom are vertical keywords."⟩,
    ⟨``horizontal_keywords, .impl, s, f5, "L248-L252", [], "left and right are horizontal keywords."⟩,
    ⟨``center_is_keyword, .impl, s, f5, "L254-L259", [], "center is a position keyword."⟩,
    ⟨``center_keyword_order_independent, .spec, s, f5, "L151-L232", [], "`at top right` equals `at right top` (CSS <position>)."⟩,
    ⟨``position_pair_far, .impl, s, f5, "L261-L293", [], "Far edge offsets are subtracted."⟩,
    ⟨``position_pair_bad_side, .impl, s, f5, "L261-L293", [], "Only edge keywords take offsets."⟩,
    ⟨``shape_length_full_percent, .impl, s, f5, "L295-L361", [], "100% spans the reference width."⟩,
    ⟨``shape_length_other_basis, .impl, s, f5, "L295-L361", [], "Radii percentages use the smaller side."⟩,
    ⟨``strip_quotes_single, .impl, s, f5, "L363-L403", [], "Quoted url references are unquoted."⟩,
    ⟨``strip_quotes_unquoted, .impl, s, f5, "L363-L403", [], "Unquoted url references are kept."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeReferences
