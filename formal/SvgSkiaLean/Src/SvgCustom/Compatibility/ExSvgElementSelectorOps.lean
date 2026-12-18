import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/ExSvgElementOps.cs — CSS selector operations

  The selector adapter filters SVG elements for CSS rules (SVG 1.1 §6.4, CSS Selectors 3):
  type selectors match the element classes registered for a name; attribute selectors
  `[a=v]`, `[a!=v]`, `[a|=v]`, `[a^=v]`, `[a$=v]`, `[a*=v]` (the last four never match an
  empty value); structural pseudo-classes use 1-based positions `an+b`; elements without a
  parent count as first, last and only children; `:root` is the topmost ancestor.

  Elements are records over natural-number ids; sibling lists are explicit.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementSelectorOps

abbrev Str := List Char

/-- `MatchesNthPosition` (shared with `:nth-*`). -/
def matchesNth (pos step offset : Int) : Bool :=
  if step = 0 then pos == offset
  else
    let d := pos - offset
    (if step > 0 then decide (0 ≤ d) else decide (d ≤ 0)) && d % step == 0

/-! ## Type and attribute selectors (L17-L103, L179-L185) -/

/-- `Type(name)`: elements whose class is one of the registered types for the name. -/
def typeSel (registered : Option (List Nat)) (nodes : List (Nat × Nat)) : List (Nat × Nat) :=
  match registered with
  | none => []
  | some ts => nodes.filter (fun n => ts.contains n.2)

theorem type_unknown_name (ns : List (Nat × Nat)) : typeSel none ns = [] := rfl

theorem type_filters : typeSel (some [7]) [(1, 7), (2, 8), (3, 7)] = [(1, 7), (3, 7)] := by decide

def exact (attr : Option Str) (v : Str) : Bool := attr == some v

def notMatch (attr : Option Str) (v : Str) : Bool := match attr with
  | some a => a != v
  | none => false

theorem exact_example : exact (some "a".toList) "a".toList = true ∧ exact none "a".toList = false := by decide

theorem not_match_example : notMatch (some "a".toList) "b".toList = true ∧ notMatch none "b".toList = false := by decide

/-- `AttributeDashMatches`: equal, or the value followed by `-`. -/
def dashMatches (a v : Str) : Bool := a == v || (decide (v.length < a.length) && a[v.length]? == some '-' && a.take v.length == v)

theorem dash_matches_examples :
    dashMatches "en-US".toList "en".toList = true ∧ dashMatches "en".toList "en".toList = true ∧
    dashMatches "english".toList "en".toList = false := by decide

/-- The four substring-style selectors; an empty selector value matches nothing. -/
inductive Op where
  | dash | prefixOp | suffix | substring
  deriving DecidableEq

def isInfix (v a : Str) : Bool := (List.range (a.length + 1)).any fun i => (a.drop i).take v.length == v

def attrOp (op : Op) (attr : Option Str) (v : Str) : Bool :=
  if v.isEmpty then false
  else match attr with
    | none => false
    | some a =>
      match op with
      | .dash => dashMatches a v
      | .prefixOp => a.take v.length == v
      | .suffix => a.drop (a.length - v.length) == v
      | .substring => isInfix v a

theorem attr_ops_empty_value (op : Op) (a : Option Str) : attrOp op a [] = false := rfl

theorem prefix_op_example : attrOp .prefixOp (some "icon-x".toList) "icon".toList = true := by decide

theorem suffix_op_example : attrOp .suffix (some "x_png".toList) "png".toList = true := by decide

theorem substring_op_example : attrOp .substring (some "abcd".toList) "bc".toList = true := by decide

theorem dash_op_example : attrOp .dash (some "en-GB".toList) "en".toList = true := by decide

/-! ## Structural pseudo-classes (L61-L69, L105-L157, L187-L209) -/

/-- `FirstChild` / `LastChild` / `OnlyChild` with `siblings = none` for parentless elements. -/
def firstChild (e : Nat) : Option (List Nat) → Bool
  | none => true
  | some s => s.head? == some e

def lastChild (e : Nat) : Option (List Nat) → Bool
  | none => true
  | some s => s.getLast? == some e

def onlyChild : Option (List Nat) → Bool
  | none => true
  | some s => s.length == 1

theorem first_child_example : firstChild 1 (some [1, 2]) = true ∧ firstChild 5 none = true := by decide

theorem last_child_example : lastChild 1 (some [1, 2]) = false ∧ lastChild 2 (some [1, 2]) = true := by decide

theorem only_child_example : onlyChild none = true ∧ onlyChild (some [1, 2]) = false := by decide

/-- `NthChild` / `NthLastChild` on the 1-based position. -/
def nthChild (e : Nat) (siblings : Option (List Nat)) (step offset : Int) (fromEnd : Bool) : Bool :=
  match siblings with
  | none => false
  | some s =>
    match s.idxOf? e with
    | none => false
    | some i => matchesNth (if fromEnd then (s.length - i : Nat) else (i + 1 : Nat)) step offset

theorem nth_child_example : nthChild 3 (some [1, 2, 3, 4]) 2 1 false = true ∧ nthChild 1 none 0 1 false = false := by decide

theorem nth_last_child_example : nthChild 4 (some [1, 2, 3, 4]) 0 1 true = true := by decide

/-- `GetByTypes`: elements whose position among siblings of the same type matches. -/
def byTypesAux (step offset : Int) : List (Nat × Nat) → List (Nat × Nat) → List Nat
  | [], _ => []
  | (e, t) :: rest, seen =>
    let count := (seen.filter (·.2 == t)).length
    (if matchesNth (count + 1 : Nat) step offset then [e] else []) ++ byTypesAux step offset rest ((e, t) :: seen)

def byTypes (items : List (Nat × Nat)) (step offset : Int) : List Nat := byTypesAux step offset items []

theorem by_types_example : byTypes [(1, 7), (2, 8), (3, 7), (4, 8)] 0 2 = [3, 4] := by decide

/-- `NthType` / `NthLastType`: membership in `GetByTypes` (siblings reversed for the latter). -/
def nthType (e : Nat) (siblings : Option (List (Nat × Nat))) (step offset : Int) (fromEnd : Bool) : Bool :=
  match siblings with
  | none => false
  | some s => (byTypes (if fromEnd then s.reverse else s) step offset).contains e

theorem nth_type_example : nthType 3 (some [(1, 7), (2, 8), (3, 7)]) 0 2 false = true ∧ nthType 1 none 0 1 false = false := by
  decide

theorem nth_last_type_example : nthType 3 (some [(1, 7), (2, 8), (3, 7)]) 0 1 true = true := by decide

/-! ## Root, descendants, following siblings (L159-L177, L222-L248) -/

/-- `Root`: the topmost ancestor of the first node (`up` gives the parent). -/
def rootOf (up : Nat → Option Nat) : Nat → Nat → Nat
  | 0, n => n
  | fuel + 1, n => match up n with
    | none => n
    | some p => rootOf up fuel p

def rootSel (up : Nat → Option Nat) (fuel : Nat) (nodes : List Nat) : List Nat :=
  match nodes with
  | [] => []
  | n :: _ => [rootOf up fuel n]

theorem root_examples :
    rootSel (fun n => if n = 3 then some 2 else if n = 2 then some 1 else none) 5 [3, 9] = [1] ∧
    rootSel (fun _ => none) 5 [] = [] := by decide

inductive Tree where
  | node (id : Nat) (children : List Tree)

/-- `Descendants`: pre-order, excluding the element itself. -/
def descendants : Nat → List Tree → List Nat
  | 0, _ => []
  | _ + 1, [] => []
  | fuel + 1, .node i cs :: rest => i :: descendants fuel (cs ++ rest)

def descendantsOf (fuel : Nat) : Tree → List Nat
  | .node _ cs => descendants fuel cs

theorem descendants_preorder : descendantsOf 10 (.node 0 [.node 1 [.node 3 []], .node 2 []]) = [1, 3, 2] := by
  simp [descendantsOf, descendants]

/-- `ElementsAfterSelf`. -/
def afterSelf (e : Nat) : Option (List Nat) → List Nat
  | none => []
  | some s => s.drop ((s.idxOf e) + 1)

theorem after_self_examples : afterSelf 2 (some [1, 2, 3, 4]) = [3, 4] ∧ afterSelf 2 none = [] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExSvgElementOps"
  let f := "src/Svg.Custom/Compatibility/ExSvgElementOps.cs"
  let r := ["styling.StylingWithCSS"]
  [ ⟨``type_unknown_name, .impl, s, f, "L17-L29", r, "Unknown type names match nothing."⟩,
    ⟨``type_filters, .impl, s, f, "L17-L29", r, "Type selectors filter by class."⟩,
    ⟨``exact_example, .impl, s, f, "L51-L54", r, "[a=v] needs equality."⟩,
    ⟨``not_match_example, .impl, s, f, "L56-L59", r, "[a!=v] needs a differing value."⟩,
    ⟨``nth_type_example, .impl, s, f, "L61-L64", r, "nth-of-type counts per type."⟩,
    ⟨``nth_last_type_example, .impl, s, f, "L66-L69", r, "nth-last-of-type counts from the end."⟩,
    ⟨``dash_op_example, .impl, s, f, "L77-L82", ["styling.StylingWithCSS", "struct.LangSpaceAttrs"], "|= matches hyphen prefixes."⟩,
    ⟨``attr_ops_empty_value, .impl, s, f, "L77-L82", r, "Empty values match nothing."⟩,
    ⟨``prefix_op_example, .impl, s, f, "L84-L89", r, "^= matches prefixes."⟩,
    ⟨``suffix_op_example, .impl, s, f, "L91-L96", r, "$= matches suffixes."⟩,
    ⟨``substring_op_example, .impl, s, f, "L98-L103", r, "*= matches substrings."⟩,
    ⟨``first_child_example, .impl, s, f, "L105-L108", r, "Parentless elements are first children."⟩,
    ⟨``last_child_example, .impl, s, f, "L110-L113", r, "Last child."⟩,
    ⟨``nth_child_example, .impl, s, f, "L115-L120", r, "nth-child uses 1-based positions."⟩,
    ⟨``only_child_example, .impl, s, f, "L122-L125", r, "Only child."⟩,
    ⟨``nth_last_child_example, .impl, s, f, "L152-L157", r, "nth-last-child counts from the end."⟩,
    ⟨``root_examples, .impl, s, f, "L159-L177", r, ":root is the topmost ancestor."⟩,
    ⟨``dash_matches_examples, .impl, s, f, "L179-L185", r, "Dash matching."⟩,
    ⟨``by_types_example, .impl, s, f, "L187-L209", r, "Positions count per type."⟩,
    ⟨``descendants_preorder, .impl, s, f, "L222-L241", r, "Descendants in pre-order."⟩,
    ⟨``after_self_examples, .impl, s, f, "L243-L248", r, "Following siblings."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementSelectorOps
