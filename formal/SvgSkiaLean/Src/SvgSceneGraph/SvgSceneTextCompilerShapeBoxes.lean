import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part23.cs — `shape-inside` boxes, spacing and keywords

  CSS Shapes reference boxes for `shape-inside`: `IsCssShapeBoxKeyword`,
  `TrySplitLeadingShapeBoxKeyword` (first white space), `TrySplitTrailingShapeBoxKeyword` (last
  white space outside parentheses and quotes), `TryResolveShapeBoxKeyword`,
  `ResolveSvgShapeBoxKeyword`, `ResolveShapeStrokeBox` (geometry inflated by half the stroke
  width), `GetShapeTextBounds` (union of the effective shape bounds),
  `GetShapeInsideFirstBaselineOffset`, `TryResolveShapeTextBounds`, `ResolveShapeSpacing`,
  `TryGetComputedShapeSpacing`, `TryResolveShapeSpacingValue` (clamped at 0),
  `ResolveShapeImageThreshold` (clamped to [0, 1]), `TryParseImageShapeToken` and
  `TryParseInsetShape`. Keywords arrive lower-cased; unit resolution and URL parsing are opaque.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeBoxes

structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat
  deriving DecidableEq, Repr

def Rect.isEmpty (x : Rect) : Bool := decide (x.r ≤ x.l) || decide (x.b ≤ x.t)
def Rect.positive (x : Rect) : Bool := decide (0 < x.r - x.l) && decide (0 < x.b - x.t)

def boxKeywords : List String :=
  ["view-box", "fill-box", "stroke-box", "margin-box", "border-box", "padding-box", "content-box"]

/-- `IsCssShapeBoxKeyword`. -/
def isBoxKeyword (k : String) : Bool := boxKeywords.contains k

theorem box_keyword_vectors : isBoxKeyword "fill-box" = true ∧ isBoxKeyword "circle" = false ∧
    boxKeywords.length = 7 := by decide

/-- `ResolveShapeStrokeBox`. -/
def strokeBox (validStroke : Bool) (strokeWidth : Rat) (g : Rect) : Rect :=
  if !validStroke || strokeWidth ≤ 0 then g
  else ⟨g.l - strokeWidth / 2, g.t - strokeWidth / 2, g.r + strokeWidth / 2, g.b + strokeWidth / 2⟩

/-- The stroke box always contains the geometry box. -/
theorem stroke_box_contains (v : Bool) (w : Rat) (g : Rect) :
    (strokeBox v w g).l ≤ g.l ∧ (strokeBox v w g).t ≤ g.t ∧ g.r ≤ (strokeBox v w g).r ∧ g.b ≤ (strokeBox v w g).b := by
  unfold strokeBox; split
  · grind
  · rename_i h; simp only [Bool.or_eq_true, Bool.not_eq_true', decide_eq_true_eq, not_or] at h
    refine ⟨?_, ?_, ?_, ?_⟩ <;> simp <;> grind

/-- `ResolveSvgShapeBoxKeyword`: stroke, border and margin boxes use the stroke box. -/
def svgBox (k : String) (stroke g : Rect) : Rect :=
  if k = "stroke-box" ∨ k = "border-box" ∨ k = "margin-box" then stroke else g

theorem svg_box_fill (s g : Rect) : svgBox "fill-box" s g = g ∧ svgBox "content-box" s g = g ∧
    svgBox "margin-box" s g = s := by
  refine ⟨?_, ?_, ?_⟩ <;> simp (config := { decide := true }) [svgBox]

/-- `TryResolveShapeBoxKeyword`: `view-box` uses the viewport, the other boxes the (non-empty)
    geometry, falling back to the viewport; the box must have positive size. -/
def resolveBox (k : String) (viewport g : Rect) (svgBoxOf : String → Rect) : Option Rect :=
  if k = "view-box" then (if viewport.positive then some viewport else none)
  else if !isBoxKeyword k then none
  else if !g.isEmpty && g.positive then (if (svgBoxOf k).positive then some (svgBoxOf k) else none)
  else if viewport.positive then some viewport else none

theorem resolve_box_positive (k : String) (v g : Rect) (f : String → Rect) (r : Rect)
    (h : resolveBox k v g f = some r) : r.positive = true := by
  unfold resolveBox at h
  repeat' split at h
  all_goals simp_all

theorem resolve_box_unknown (v g : Rect) (f : String → Rect) : resolveBox "circle" v g f = none := by
  simp [resolveBox, isBoxKeyword, boxKeywords]

/-- `TrySplitLeadingShapeBoxKeyword`: the token before the first white space must be a box. -/
def splitLeading (v : List Char) : Option (String × List Char) :=
  match v.findIdx? Char.isWhitespace with
  | none => none
  | some i =>
    let cand := String.ofList (v.take i)
    if isBoxKeyword cand then some (cand, v.drop (i + 1)) else none

theorem split_leading_vector : splitLeading "fill-box circle(5px)".toList = some ("fill-box", "circle(5px)".toList) ∧
    splitLeading "circle(5px)".toList = none := by decide +kernel

/-- The scan of `TrySplitTrailingShapeBoxKeyword`: the last white space at depth 0 outside
    quotes. State: (index, depth, quote, lastSeparator). -/
def lastSeparator : Nat → Nat → Option Char → Option Nat → List Char → Option Nat
  | _, _, _, last, [] => last
  | i, d, some q, last, c :: cs => lastSeparator (i + 1) d (if c = q then none else some q) last cs
  | i, d, none, last, c :: cs =>
    if c = '\'' ∨ c = '"' then lastSeparator (i + 1) d (some c) last cs
    else if c = '(' then lastSeparator (i + 1) (d + 1) none last cs
    else if c = ')' ∧ d > 0 then lastSeparator (i + 1) (d - 1) none last cs
    else if d = 0 ∧ c.isWhitespace then lastSeparator (i + 1) d none (some i) cs
    else lastSeparator (i + 1) d none last cs

def splitTrailing (v : List Char) : Option (List Char × String) :=
  match lastSeparator 0 0 none none v with
  | none => none
  | some i =>
    let cand := String.ofList (v.drop (i + 1))
    if isBoxKeyword cand then some (v.take i, cand) else none

/-- White space inside the function arguments is not a separator. -/
theorem split_trailing_vector :
    splitTrailing "circle(5px at 1px 2px) fill-box".toList = some ("circle(5px at 1px 2px)".toList, "fill-box") ∧
    splitTrailing "circle(5px at 1px fill-box)".toList = none ∧
    lastSeparator 0 0 none none "url('a b')".toList = none := by decide +kernel

/-- `GetShapeTextBounds`: union of each shape's effective bounds (its bounds when empty). -/
def pick (s : Rect × Rect) : Rect := if s.2.isEmpty then s.1 else s.2

def unionR (x y : Rect) : Rect := ⟨min x.l y.l, min x.t y.t, max x.r y.r, max x.b y.b⟩

def shapeBounds : List (Rect × Rect) → Option Rect
  | [] => none
  | s :: ss => some (ss.foldl (fun acc x => unionR acc (pick x)) (pick s))

def contains (o i : Rect) : Prop := o.l ≤ i.l ∧ o.t ≤ i.t ∧ i.r ≤ o.r ∧ i.b ≤ o.b

theorem fold_contains_acc (ss : List (Rect × Rect)) : ∀ acc, contains (ss.foldl (fun a x => unionR a (pick x)) acc) acc := by
  induction ss with
  | nil => intro acc; simp [contains] <;> grind
  | cons s ss ih =>
    intro acc
    have := ih (unionR acc (pick s))
    simp only [List.foldl_cons]; unfold contains unionR at *; grind

theorem fold_contains_mem (ss : List (Rect × Rect)) (s : Rect × Rect) (h : s ∈ ss) :
    ∀ acc, contains (ss.foldl (fun a x => unionR a (pick x)) acc) (pick s) := by
  induction ss with
  | nil => simp at h
  | cons x xs ih =>
    intro acc
    simp only [List.foldl_cons]
    rcases List.mem_cons.mp h with rfl | h'
    · have := fold_contains_acc xs (unionR acc (pick s))
      unfold contains unionR at *; grind
    · exact ih h' _

theorem shape_bounds_contains (ss : List (Rect × Rect)) (s : Rect × Rect) (h : s ∈ ss) :
    ∃ r, shapeBounds ss = some r ∧ contains r (pick s) := by
  cases ss with
  | nil => simp at h
  | cons s0 ss =>
    refine ⟨_, rfl, ?_⟩
    rcases List.mem_cons.mp h with rfl | h'
    · exact fold_contains_acc ss _
    · exact fold_contains_mem ss s h' _

/-- `GetShapeInsideFirstBaselineOffset` (no run: 0). -/
def firstBaselineOffset (hasRun : Bool) (ascent lineAdvance : Rat) : Rat :=
  if hasRun then max (-ascent) (lineAdvance * (17/20)) else 0

theorem first_baseline_below_ascent (a l : Rat) :
    -a ≤ firstBaselineOffset true a l ∧ l * (17/20) ≤ firstBaselineOffset true a l ∧ firstBaselineOffset false a l = 0 := by
  simp only [firstBaselineOffset, ite_true]; refine ⟨?_, ?_, rfl⟩ <;> grind

/-- `TryResolveShapeTextBounds`. -/
def shapeTextBounds (shape : Option Rect) : Option Rect :=
  match shape with | some r => if r.positive then some r else none | none => none

theorem shape_text_bounds_positive (s : Option Rect) (r : Rect) (h : shapeTextBounds s = some r) : r.positive = true := by
  unfold shapeTextBounds at h
  split at h
  · split at h <;> simp_all
  · simp at h

/-- `TryGetComputedShapeSpacing`. -/
def computedSpacing (attr : String) (padding margin : Option String) : Option String :=
  (if attr = "shape-padding" then padding else if attr = "shape-margin" then margin else none).filter (!·.isEmpty)

theorem computed_spacing_other (p m : Option String) : computedSpacing "letter-spacing" p m = none := by
  simp [computedSpacing]

/-- `TryResolveShapeSpacingValue` / `ResolveShapeSpacing`: parsed value clamped at 0, else 0. -/
def shapeSpacing (parsed : Option Rat) : Rat := match parsed with | some v => max 0 v | none => 0

theorem shape_spacing_nonneg (p : Option Rat) : 0 ≤ shapeSpacing p := by
  unfold shapeSpacing; split <;> grind

theorem shape_spacing_default : shapeSpacing none = 0 ∧ shapeSpacing (some (-3)) = 0 := by
  simp [shapeSpacing]; decide +kernel

/-- `ResolveShapeImageThreshold`. -/
def imageThreshold (parsed : Option Rat) : Rat := match parsed with | some v => max 0 (min 1 v) | none => 0

theorem image_threshold_unit (p : Option Rat) : 0 ≤ imageThreshold p ∧ imageThreshold p ≤ 1 := by
  unfold imageThreshold; split <;> constructor <;> grind

/-- `TryParseImageShapeToken`: a leading box, a trailing box, or a bare URL. -/
def imageToken (leading trailing : Option (String × Option String)) (bare : Option String) : Option (String × String) :=
  match leading with
  | some (k, some href) => some (href, k)
  | _ => match trailing with
    | some (k, some href) => some (href, k)
    | _ => bare.map (·, "")

theorem image_token_bare (b : Option String) : imageToken none none b = b.map (·, "") := rfl

/-- `TryParseInsetShape`: the offsets must parse; `round` radii are optional. -/
def insetOk (offsetsOk : Bool) (radius : Option Bool) : Bool :=
  offsetsOk && match radius with | none => true | some ok => ok

theorem inset_ok_iff (o : Bool) (r : Option Bool) : insetOk o r = true ↔ o = true ∧ r ≠ some false := by
  cases o <;> cases r with
  | none => simp [insetOk]
  | some b => cases b <;> simp [insetOk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part23.cs"
  [ ⟨``image_token_bare, .impl, s, f, "L21-L41", [], "TryParseImageShapeToken falls back to a bare URL."⟩,
    ⟨``shape_bounds_contains, .impl, s, f, "L43-L67", [], "GetShapeTextBounds contains every shape's effective bounds."⟩,
    ⟨``first_baseline_below_ascent, .impl, s, f, "L78-L104", [], "The first shape-inside baseline is at least the ascent below the top."⟩,
    ⟨``shape_text_bounds_positive, .impl, s, f, "L106-L120", [], "TryResolveShapeTextBounds yields positive-size bounds."⟩,
    ⟨``shape_spacing_default, .impl, s, f, "L185-L196", [], "ResolveShapeSpacing defaults to 0 and never goes negative."⟩,
    ⟨``computed_spacing_other, .impl, s, f, "L212-L222", [], "Only shape-padding and shape-margin are computed spacings."⟩,
    ⟨``shape_spacing_nonneg, .impl, s, f, "L224-L249", [], "TryResolveShapeSpacingValue clamps at 0."⟩,
    ⟨``image_threshold_unit, .impl, s, f, "L251-L258", [], "shape-image-threshold is clamped to [0, 1]."⟩,
    ⟨``resolve_box_positive, .impl, s, f, "L376-L407", [], "TryResolveShapeBoxKeyword yields a positive-size box."⟩,
    ⟨``resolve_box_unknown, .impl, s, f, "L376-L407", [], "Unknown box keywords are rejected."⟩,
    ⟨``svg_box_fill, .impl, s, f, "L409-L419", [], "Stroke, border and margin boxes use the stroke box."⟩,
    ⟨``stroke_box_contains, .impl, s, f, "L421-L439", ["property.stroke-width"], "The stroke box contains the geometry box."⟩,
    ⟨``split_leading_vector, .impl, s, f, "L441-L469", [], "A leading box keyword is split at the first white space."⟩,
    ⟨``split_trailing_vector, .impl, s, f, "L471-L530", [], "A trailing box keyword is split at top-level white space only."⟩,
    ⟨``box_keyword_vectors, .impl, s, f, "L532-L541", [], "IsCssShapeBoxKeyword accepts the seven box keywords."⟩,
    ⟨``inset_ok_iff, .impl, s, f, "L543-L571", [], "inset() needs offsets; round radii are optional."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeBoxes
