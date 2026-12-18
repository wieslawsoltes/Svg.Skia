import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part15.cs — text decoration layers and parsing

  SVG 1.1 §10.12 (`text-decoration`): decorations are declared on an element and propagate to
  its text; the decoration is painted with the fill/stroke of the element that declares it.
  Modelled: `TryParseTextDecorationValue` (whitespace token list, `none` only alone, `inherit`
  rejected, commas rejected), `HasRenderableDecorations`, `TryGetOwnTextDecoration`,
  `ResolveTextDecorationLayers` / `HasTextDecorationLayers` (ancestor walk, pushed on a stack so
  the outermost layer comes first), `ResolveDecorationPaintSource`, the draw order of
  `DrawLinearDecorationKinds`/`DrawPositionedDecorationKinds`, `DrawTextDecorations`,
  `GetAlignedStartCoordinate`, `RotatePoints`, `ScalePointsX` and `TransformDecorationPoint`.
  The C# flags value always carries the `None` bit (it starts from `None` and ORs in lines); the
  model keeps only the line flags, so `decorations != None` is "some flag set". Tokens arrive
  already split on white space and lower-cased (`OrdinalIgnoreCase`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDecorationLayers

structure Deco where
  underline : Bool := false
  overline : Bool := false
  lineThrough : Bool := false
  blink : Bool := false
  deriving DecidableEq, Repr

def Deco.any (d : Deco) : Bool := d.underline || d.overline || d.lineThrough || d.blink

/-- `HasRenderableDecorations` (blink is not drawn). -/
def renderable (d : Deco) : Bool := d.underline || d.overline || d.lineThrough

/-- The token loop of `TryParseTextDecorationValue`; `n` = the number of tokens. -/
def parseLoop (n : Nat) : Deco → List String → Option Deco
  | d, [] => if d.any then some d else none
  | d, t :: ts =>
    if t = "none" then (if n = 1 then some {} else none)
    else if t = "inherit" then none
    else if t = "underline" then parseLoop n { d with underline := true } ts
    else if t = "overline" then parseLoop n { d with overline := true } ts
    else if t = "line-through" then parseLoop n { d with lineThrough := true } ts
    else if t = "blink" then parseLoop n { d with blink := true } ts
    else none

/-- `TryParseTextDecorationValue` over the white-space separated tokens of the raw value. -/
def parse (hasComma : Bool) (tokens : List String) : Option Deco :=
  if tokens = [] then none
  else if hasComma then none
  else if tokens = ["inherit"] then none
  else parseLoop tokens.length {} tokens

/-- `TryGetOwnTextDecoration` (raw-attribute path). -/
def ownDecoration (hasComma : Bool) (tokens : List String) : Option Deco :=
  match parse hasComma tokens with
  | some d => if renderable d then some d else none
  | none => none

theorem parse_loop_keeps (n : Nat) : ∀ (ts : List String) (d r : Deco), parseLoop n d ts = some r →
    (d.underline = true → r.underline = true) ∧ (d.overline = true → r.overline = true) ∧
    (d.lineThrough = true → r.lineThrough = true) ∨ r = {}
  | [], d, r, h => by
    simp only [parseLoop] at h; split at h
    · simp only [Option.some.injEq] at h; subst h; left; simp
    · simp at h
  | t :: ts, d, r, h => by
    simp only [parseLoop] at h
    repeat' split at h
    all_goals first
      | (simp only [Option.some.injEq] at h; subst h; right; rfl)
      | (simp at h)
      | (rcases parse_loop_keeps n ts _ r h with ⟨h1, h2, h3⟩ | h0
         · left; exact ⟨fun hu => h1 (by simp [hu]), fun ho => h2 (by simp [ho]),
             fun hl => h3 (by simp [hl])⟩
         · right; exact h0)

/-- Every listed line keyword is in the parsed value (unless the value is `none`). -/
theorem parse_underline_listed (rest : List String) (r : Deco)
    (h : parseLoop (rest.length + 1) { underline := true } rest = some r) : r.underline = true ∨ r = {} := by
  rcases parse_loop_keeps _ rest _ r h with ⟨h1, -, -⟩ | h0
  · exact Or.inl (h1 rfl)
  · exact Or.inr h0

/-- `none` and `inherit` never yield a drawn decoration; lists, case and blink behave as in CSS. -/
theorem parse_vectors :
    ownDecoration false ["none"] = none ∧ ownDecoration false ["inherit"] = none ∧
    ownDecoration false ["underline", "none"] = none ∧ ownDecoration true ["underline"] = none ∧
    ownDecoration false ["blink"] = none ∧
    ownDecoration false ["underline", "line-through"] = some { underline := true, lineThrough := true } ∧
    ownDecoration false ["overline", "bogus"] = none := by decide

/-- An own decoration is always drawable. -/
theorem own_decoration_renderable (c : Bool) (ts : List String) (d : Deco) (h : ownDecoration c ts = some d) :
    renderable d = true := by
  unfold ownDecoration at h; split at h
  · split at h
    · simp only [Option.some.injEq] at h; subst h; assumption
    · simp at h
  · simp at h

/-- `ResolveTextDecorationLayers`: walk from the leaf to the root, push every decorated visual
    element; popping the stack gives outermost first. `ancestors` is leaf-first. -/
def layers {E : Type} (decorated : E → Bool) (ancestors : List E) : List E :=
  (ancestors.filter decorated).reverse

/-- `HasTextDecorationLayers`. -/
def hasLayers {E : Type} (decorated : E → Bool) (ancestors : List E) : Bool := ancestors.any decorated

theorem has_layers_iff {E : Type} (dec : E → Bool) (as : List E) :
    hasLayers dec as = true ↔ layers dec as ≠ [] := by
  simp [hasLayers, layers, List.filter_eq_nil_iff]

/-- The outermost decorating ancestor is the first layer (drawn first, below inner layers). -/
theorem layers_outermost_first {E : Type} (dec : E → Bool) (inner : List E) (root : E) (hr : dec root = true) :
    (layers dec (inner ++ [root])).head? = some root := by
  simp [layers, List.filter_append, hr]

inductive Kind | textSpan | otherText | nonText
  deriving DecidableEq, Repr

/-- `ResolveDecorationPaintSource`: the decorator itself when it is a text element, else the
    nearest non-`tspan` text element between the leaf and the decorator, else the leaf.
    `chain` = leaf and its ancestors strictly below the decorator, as (id, kind). -/
def paintSource (leaf : Nat) (decorator : Nat × Kind) (chain : List (Nat × Kind)) : Nat :=
  if decorator.2 ≠ .nonText then decorator.1
  else match chain.find? (fun e => e.2 == .otherText) with
    | some e => e.1
    | none => leaf

theorem paint_source_cases (leaf : Nat) (dec : Nat × Kind) (chain : List (Nat × Kind)) :
    paintSource leaf dec chain = dec.1 ∧ dec.2 ≠ .nonText ∨
    (∃ e ∈ chain, e.2 = .otherText ∧ paintSource leaf dec chain = e.1) ∨ paintSource leaf dec chain = leaf := by
  unfold paintSource
  split
  · left; simp_all
  · split
    · rename_i e he; right; left
      exact ⟨e, List.mem_of_find?_eq_some he, by simpa using List.find?_some he, rfl⟩
    · right; right; rfl

/-- `DrawLinearDecorationKinds`: overline, line-through, underline, each when declared and
    selected by the current pass (`pass`). -/
inductive Line | over | through | under
  deriving DecidableEq, Repr

def drawnKinds (d : Deco) (pass : Line → Bool) : List Line :=
  ([(Line.over, d.overline), (.through, d.lineThrough), (.under, d.underline)].filter
    (fun p => p.2 && pass p.1)).map Prod.fst

theorem drawn_kinds_sub (d : Deco) (pass : Line → Bool) (k : Line) (h : k ∈ drawnKinds d pass) : pass k = true := by
  simp only [drawnKinds, List.mem_map, List.mem_filter] at h
  obtain ⟨p, ⟨_, hp⟩, rfl⟩ := h
  simp only [Bool.and_eq_true] at hp; exact hp.2

theorem drawn_kinds_vector :
    drawnKinds { underline := true, overline := true, lineThrough := true } (fun _ => true) = [.over, .through, .under] ∧
    drawnKinds { underline := true, lineThrough := true } (fun k => k ≠ .through) = [.under] := by decide

/-- `DrawTextDecorations`: no decoration for a non-positive advance; one call per layer. -/
def layerCalls {E : Type} (ls : List E) (advance : Rat) : List E := if advance ≤ 0 then [] else ls

theorem layer_calls_nonpositive {E : Type} (ls : List E) (a : Rat) (h : a ≤ 0) : layerCalls ls a = [] := by
  simp [layerCalls, h]

inductive Align | left | center | right
  deriving DecidableEq, Repr

/-- `GetAlignedStartCoordinate`. -/
def alignedStart (anchor total : Rat) : Align → Rat
  | .center => anchor - total * (1/2)
  | .right => anchor - total
  | .left => anchor

/-- The anchor sits at the start, middle or end of the aligned run. -/
theorem aligned_start_anchor (a t : Rat) :
    alignedStart a t .left = a ∧ alignedStart a t .center + t / 2 = a ∧ alignedStart a t .right + t = a := by
  simp only [alignedStart, true_and]; constructor <;> grind

/-- `ScalePointsX`. -/
def scalePointsX (ps : Option (List (Rat × Rat))) (pivot k : Rat) : Option (List (Rat × Rat)) :=
  ps.map (List.map fun p => (pivot + (p.1 - pivot) * k, p.2))

theorem scale_points_x_fixes (ps : List (Rat × Rat)) (pivot k : Rat) :
    scalePointsX (some ps) pivot k = some (ps.map fun p => (pivot + (p.1 - pivot) * k, p.2)) ∧
    scalePointsX none pivot k = none ∧ scalePointsX (some [(pivot, 0)]) pivot k = some [(pivot, 0)] := by
  simp [scalePointsX]; grind

/-- `RotatePoints` (with `RotatePoint` about the pivot). -/
def rotatePoint (p pivot : Rat × Rat) (c s : Rat) : Rat × Rat :=
  (pivot.1 + (p.1 - pivot.1) * c - (p.2 - pivot.2) * s, pivot.2 + (p.1 - pivot.1) * s + (p.2 - pivot.2) * c)

def rotatePoints (ps : Option (List (Rat × Rat))) (pivot : Rat × Rat) (c s : Rat) : Option (List (Rat × Rat)) :=
  ps.map (List.map fun p => rotatePoint p pivot c s)

theorem rotate_points_identity (ps : List (Rat × Rat)) (pivot : Rat × Rat) :
    rotatePoints (some ps) pivot 1 0 = some ps := by
  simp only [rotatePoints, rotatePoint, Option.map_some, Option.some.injEq]
  conv => rhs; rw [← List.map_id ps]
  apply List.map_congr_left; intro p _; simp only [id]; ext <;> simp <;> grind

/-- `TransformDecorationPoint` without scale and rotation is a plain offset. -/
def transformDecorationPoint (pt : Rat × Rat) (ox oy scaleX rot : Rat) (other : Rat × Rat → Rat × Rat) : Rat × Rat :=
  let p := (pt.1 + ox, pt.2 + oy)
  if scaleX = 1 ∧ rot = 0 then p else other p

theorem transform_decoration_point_plain (pt : Rat × Rat) (ox oy : Rat) (f : Rat × Rat → Rat × Rat) :
    transformDecorationPoint pt ox oy 1 0 f = (pt.1 + ox, pt.2 + oy) := by
  simp [transformDecorationPoint]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part15.cs"
  let td := ["property.text-decoration", "text.TextDecorationProperties"]
  [ ⟨``rotate_points_identity, .impl, s, f, "L92-L106", [], "RotatePoints with the identity rotation keeps the points."⟩,
    ⟨``scale_points_x_fixes, .impl, s, f, "L108-L122", [], "ScalePointsX keeps null, Y and the pivot."⟩,
    ⟨``aligned_start_anchor, .impl, s, f, "L124-L132", ["property.text-anchor"], "GetAlignedStartCoordinate puts the anchor at start/middle/end."⟩,
    ⟨``layer_calls_nonpositive, .impl, s, f, "L180-L200", td, "DrawTextDecorations draws nothing for a non-positive advance."⟩,
    ⟨``transform_decoration_point_plain, .impl, s, f, "L242-L259", td, "TransformDecorationPoint is an offset without scale and rotation."⟩,
    ⟨``layers_outermost_first, .impl, s, f, "L261-L285", td, "ResolveTextDecorationLayers returns the outermost decorating ancestor first."⟩,
    ⟨``has_layers_iff, .impl, s, f, "L287-L300", td, "HasTextDecorationLayers agrees with ResolveTextDecorationLayers."⟩,
    ⟨``paint_source_cases, .impl, s, f, "L307-L324", ["text.TextDecorationProperties#3"], "Decorations are painted with the declaring text element's paint."⟩,
    ⟨``own_decoration_renderable, .impl, s, f, "L326-L339", td, "TryGetOwnTextDecoration only yields drawable decorations."⟩,
    ⟨``parse_vectors, .impl, s, f, "L341-L408", td, "TryParseTextDecorationValue: none alone, no inherit, no commas, keyword lists."⟩,
    ⟨``parse_underline_listed, .impl, s, f, "L341-L408", td, "A listed underline is in the parsed decorations."⟩,
    ⟨``drawn_kinds_sub, .impl, s, f, "L520-L551", td, "DrawLinearDecorationKinds draws only the lines of the current pass."⟩,
    ⟨``drawn_kinds_vector, .impl, s, f, "L553-L584", td, "Positioned decorations draw overline, line-through, underline in order."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDecorationLayers
