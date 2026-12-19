import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgPatternPaintStateResolver.cs — pattern tiles through `href` chains

  Pattern attributes and children are inherited through the `xlink:href` chain: each comes from
  the first pattern that specifies it (SVG 1.1 §13.3). A pattern needs children, a width and a
  height, a positive tile and an invertible `patternTransform`; `patternUnits` defaults to
  `objectBoundingBox`, `patternContentUnits` to `userSpaceOnUse` (ignored when a `viewBox` is
  given), and `overflow` to `hidden`, which clips the tile (`auto`, `visible` and `inherit` do
  not). The chain stops at the first repeated pattern.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgPatternPaintStateLinks

/-! ## TryCreate (L58-L199) -/

/-- The first pattern in the chain that specifies the attribute. -/
def pickFirst {α : Type} (chain : List (Option α)) : Option α := chain.findSome? id

theorem pick_first_own {α : Type} (a : α) (rest : List (Option α)) : pickFirst (some a :: rest) = some a := rfl

theorem pick_first_inherited {α : Type} (rest : List (Option α)) : pickFirst (none :: rest) = pickFirst rest := rfl

/-- `rect` is the resolved tile (`CalculateRect`); `invertible` the `patternTransform` test. -/
def canCreate (hasChildren hasWidth hasHeight : Bool) (rect : Option (Rat × Rat)) (invertible : Bool) : Bool :=
  hasChildren && hasWidth && hasHeight &&
    (match rect with
     | some (w, h) => decide (0 < w) && decide (0 < h)
     | none => false) && invertible

theorem create_needs_size (c h : Bool) (r : Option (Rat × Rat)) (i : Bool) : canCreate c false h r i = false := by
  simp [canCreate]

theorem create_needs_children (w h : Bool) (r : Option (Rat × Rat)) (i : Bool) : canCreate false w h r i = false := by
  simp [canCreate]

theorem create_singular_transform (r : Option (Rat × Rat)) : canCreate true true true r false = false := by
  simp [canCreate]

theorem create_ok : canCreate true true true (some (10, 5)) true = true := by decide +kernel

inductive Overflow where
  | visible | hidden | scroll | auto | inherit
  deriving DecidableEq

def clipTile (o : Option Overflow) : Bool :=
  match o.getD .hidden with
  | .auto | .visible | .inherit => false
  | _ => true

theorem clip_tile_default : clipTile none = true := rfl

theorem clip_tile_visible : clipTile (some .visible) = false ∧ clipTile (some .scroll) = true := ⟨rfl, rfl⟩

inductive Content where
  | viewBox
  | bboxScale
  | identity
  deriving DecidableEq

/-- Picture transform: the `viewBox` wins over `patternContentUnits`. -/
def pictureTransform (hasViewBox : Bool) (contentUnitsBBox : Option Bool) : Content :=
  if hasViewBox then .viewBox else if contentUnitsBBox.getD false then .bboxScale else .identity

theorem picture_viewbox_wins (c : Option Bool) : pictureTransform true c = .viewBox := rfl

theorem picture_default_user_space : pictureTransform false none = .identity := rfl

/-! ## GetLinkedPatternServers (L201-L219) -/

def linked (next : Nat → Option Nat) : Nat → List Nat → Nat → List Nat
  | 0, acc, _ => acc
  | fuel + 1, acc, cur =>
    if cur ∈ acc then acc
    else match next cur with
      | none => acc ++ [cur]
      | some n => linked next fuel (acc ++ [cur]) n

theorem linked_patterns_nodup (next : Nat → Option Nat) (fuel : Nat) (acc : List Nat) (cur : Nat) (h : acc.Nodup) :
    (linked next fuel acc cur).Nodup := by
  induction fuel generalizing acc cur with
  | zero => exact h
  | succ n ih =>
    simp only [linked]
    split
    · exact h
    · next hc =>
      have : (acc ++ [cur]).Nodup := List.nodup_append.mpr ⟨h, by simp, by simp; intro x hx e; exact hc (e ▸ hx)⟩
      split
      · exact this
      · exact ih _ _ this

theorem linked_patterns_self_reference : linked (fun _ => some 7) 5 [] 7 = [7] := by decide

/-! ## TryGetSpecifiedOverflow (L221-L237), TryParseOverflow (L239-L255) -/

/-- A parsable cascaded declaration wins over a parsable attribute. -/
def specifiedOverflow (parse : List Char → Option Overflow) (declared attr : Option (List Char)) : Option Overflow :=
  match declared.bind parse with
  | some o => some o
  | none => attr.bind parse

theorem overflow_declaration_wins (p : List Char → Option Overflow) (d a : List Char) (o : Overflow) (h : p d = some o) :
    specifiedOverflow p (some d) (some a) = some o := by simp [specifiedOverflow, h]

theorem overflow_invalid_declaration_falls_back (p : List Char → Option Overflow) (d a : List Char) (h : p d = none) :
    specifiedOverflow p (some d) (some a) = p a := by simp [specifiedOverflow, h]

def parseOverflow (v : List Char) : Option Overflow :=
  let v := v.map Char.toLower
  if v == "visible".toList then some .visible
  else if v == "hidden".toList then some .hidden
  else if v == "scroll".toList then some .scroll
  else if v == "auto".toList then some .auto
  else if v == "inherit".toList then some .inherit
  else none

theorem parse_overflow_examples :
    parseOverflow "Visible".toList = some .visible ∧ parseOverflow "clip".toList = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgPatternPaintStateResolver"
  let f := "src/Svg.Model/Services/SvgPatternPaintStateResolver.cs"
  [ ⟨``pick_first_own, .impl, s, f, "L58-L199", ["pservers.Patterns"], "Own pattern attributes win."⟩,
    ⟨``pick_first_inherited, .impl, s, f, "L58-L199", ["pservers.Patterns"], "Missing attributes are inherited."⟩,
    ⟨``create_needs_size, .impl, s, f, "L58-L199", ["pservers.Patterns"], "Patterns need a width and height."⟩,
    ⟨``create_needs_children, .impl, s, f, "L58-L199", ["pservers.Patterns"], "Patterns need content."⟩,
    ⟨``create_singular_transform, .impl, s, f, "L58-L199", ["pservers.Patterns"], "Singular transforms disable patterns."⟩,
    ⟨``create_ok, .impl, s, f, "L58-L199", ["pservers.Patterns"], "Complete patterns are created."⟩,
    ⟨``clip_tile_default, .impl, s, f, "L58-L199", ["masking.OverflowAndClipProperties"], "Tiles clip by default."⟩,
    ⟨``clip_tile_visible, .impl, s, f, "L58-L199", ["masking.OverflowAndClipProperties"], "overflow:visible does not clip."⟩,
    ⟨``picture_viewbox_wins, .impl, s, f, "L58-L199", ["attribute.viewBox"], "viewBox overrides content units."⟩,
    ⟨``picture_default_user_space, .impl, s, f, "L58-L199", ["pservers.Patterns"], "Content defaults to user space."⟩,
    ⟨``linked_patterns_nodup, .impl, s, f, "L201-L219", ["pservers.Patterns"], "Pattern chains have no repeats."⟩,
    ⟨``linked_patterns_self_reference, .impl, s, f, "L201-L219", ["pservers.Patterns"], "Self references stop."⟩,
    ⟨``overflow_declaration_wins, .impl, s, f, "L221-L237", ["masking.OverflowAndClipProperties"], "CSS overflow wins."⟩,
    ⟨``overflow_invalid_declaration_falls_back, .impl, s, f, "L221-L237", ["masking.OverflowAndClipProperties"], "Invalid CSS falls back."⟩,
    ⟨``parse_overflow_examples, .impl, s, f, "L239-L255", ["masking.OverflowAndClipProperties"], "overflow keywords parse."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgPatternPaintStateLinks
