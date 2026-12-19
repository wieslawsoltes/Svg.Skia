import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/ExCssQuery.cs — selector evaluation

  Parsed CSS selectors (SVG 1.1 §6.4 with CSS Selectors 3) become filter functions over element
  sets: compound selectors compose their parts left to right, selector lists take the distinct
  union of their branches, complex selectors interleave combinators (child, descendant,
  adjacent, general sibling). Interactive pseudo-classes (`:hover`, `:active`, `:focus`,
  `:visited`) never match in a static renderer; `:link` keeps anchors with an `href`;
  `:lang(r)` matches the inherited `xml:lang`/`lang` equal to `r` or starting with `r-`.
  Unsupported selector kinds throw, which drops the rule.

  Element sets are lists of natural numbers; filters are functions.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQuerySelectors

abbrev Str := List Char

abbrev Filter := List Nat → List Nat

def lower (s : Str) : Str := s.map Char.toLower

def blank (s : Str) : Bool := s.all Char.isWhitespace

/-! ## Composition (L44-L55, L97-L117, L220-L290) -/

/-- `GetFunc(CompoundSelector, …)`: parts applied left to right after `inFunc`. -/
def compound (inFunc : Filter) (parts : List Filter) : Filter := parts.foldl (fun acc p => p ∘ acc) inFunc

theorem compound_order (a b : Filter) (xs : List Nat) : compound id [a, b] xs = b (a xs) := rfl

/-- `GetFunc(ListSelector, …)`: distinct union of the branches over the same input. -/
def listSel (inFunc : Option Filter) (branches : List Filter) : Filter :=
  fun xs => let ys := (inFunc.getD id) xs; (branches.flatMap (· ys)).eraseDups

theorem list_union_distinct : listSel none [fun xs => xs.filter (· < 3), fun xs => xs.filter (· > 1)] [1, 2, 3] = [1, 2, 3] := by
  decide

inductive Comb where
  | child | descendant | adjacent | sibling | deep | pipe | column | none
  deriving DecidableEq

/-- Supported combinators; the others throw. -/
def combinator (child desc adj sib : Filter) : Comb → Option (Option Filter)
  | .child => some (some child)
  | .descendant => some (some desc)
  | .adjacent => some (some adj)
  | .sibling => some (some sib)
  | .none => some none
  | _ => none

/-- `GetFunc(ComplexSelector, …)`: each part followed by its combinator. -/
def complexSel (child desc adj sib : Filter) : Option Filter → List (Filter × Comb) → Option Filter
  | acc, [] => some (acc.getD id)
  | acc, (p, c) :: rest =>
    match combinator child desc adj sib c with
    | none => none
    | some cf =>
      let a : Filter := match acc with
        | none => p
        | some f => p ∘ f
      complexSel child desc adj sib (some (match cf with
        | none => a
        | some g => g ∘ a)) rest

theorem complex_unsupported_combinator (c d a s p : Filter) : complexSel c d a s none [(p, .column)] = none := rfl

theorem complex_child (c d a s p q : Filter) (xs : List Nat) :
    (complexSel c d a s none [(p, .child), (q, .none)]).map (· xs) = some (q (c (p xs))) := rfl

/-! ## Selector dispatch (L292-L336) -/

inductive Kind where
  | universal | attribute | className | id | typeSel | firstChild | lastChild | firstType | lastType | childSel
  | composite | pseudoClass | notSelector | namespaceSel | pseudoElement | unknown | page | column
  deriving DecidableEq

/-- Kinds that build a filter; the rest throw `NotImplementedException`. ExCSS 4.3.2 parses
    `:not(…)` into a `NotSelector`, handled by `GetNotFunc` (it used to fall to the default throw). -/
def supported : Kind → Bool
  | .namespaceSel | .pseudoElement | .unknown | .page | .column => false
  | _ => true

/-- A rule matches nothing when any selector node in it is unsupported (the exception drops it). -/
def ruleMatches (nodes : List Kind) (matched : List Nat) : List Nat := if nodes.all supported then matched else []

/-- `rect:not(.a)` (type + `NotSelector`) is no longer dropped. -/
theorem not_selector_rule_kept (m : List Nat) : ruleMatches [.typeSel, .notSelector] m = m := rfl

/-- `GetNotFunc` (Selectors 3 §6.6.7): keep the candidates the inner selector did not match, where
    the inner matches are computed once over the candidate's whole tree. -/
def notFilter (innerMatches : List Nat) (candidates : List Nat) : List Nat :=
  candidates.filter (fun e => !innerMatches.contains e)

theorem not_excludes_inner (inner cs : List Nat) (e : Nat) (h : e ∈ notFilter inner cs) : e ∉ inner := by
  simp [notFilter] at h
  exact h.2

theorem not_keeps_unmatched (inner cs : List Nat) (e : Nat) (hc : e ∈ cs) (hi : e ∉ inner) :
    e ∈ notFilter inner cs := by
  simp [notFilter, hc, hi]

theorem double_negation_composes (a b cs : List Nat) :
    notFilter a (notFilter b cs) = notFilter (b ++ a) cs := by
  simp [notFilter, List.filter_filter, Bool.and_comm]

theorem dispatch_unsupported : supported .pseudoElement = false ∧ supported .namespaceSel = false ∧ supported .id = true := by
  decide

/-! ## Pseudo-classes (L119-L218, L343-L429) -/

inductive Pseudo where
  | structural | never | link | negation | lang | root | unsupported
  deriving DecidableEq

def interactive : List Str := ["hover", "active", "focus", "visited"].map String.toList

def structural : List Str :=
  ["first-child", "last-child", "empty", "only-child", "first-of-type", "last-of-type", "only-of-type"].map String.toList

/-- Classification of the pseudo-class text. -/
def classify (c : Str) : Pseudo :=
  if structural.contains (lower c) then .structural
  else if interactive.contains (lower c) then .never
  else if lower c == "link".toList then .link
  else if c.take 3 == "not".toList then .negation
  else if lower (c.take 5) == "lang(".toList then .lang
  else if c.take 4 == "root".toList then .root
  else .unsupported

theorem classify_examples :
    classify "HOVER".toList = .never ∧ classify "link".toList = .link ∧ classify "lang(en)".toList = .lang ∧
    classify "only-of-type".toList = .structural ∧ classify "checked".toList = .unsupported := by decide

/-- `IsLinkAnchor`: an anchor with a non-blank `href`. -/
def isLinkAnchor (isAnchor : Bool) (href : Str) : Bool := isAnchor && !blank href

theorem link_anchor_examples : isLinkAnchor true "#a".toList = true ∧ isLinkAnchor true " ".toList = false := by decide

/-- `TryGetPseudoArgument`: `name(arg)` with a non-blank argument. -/
def pseudoArgument (c name : Str) : Option Str :=
  let pfx := name ++ ['(']
  if lower (c.take pfx.length) == lower pfx && c.getLast? == some ')' then
    let a := (c.drop pfx.length).dropLast
    if blank a then none else some a
  else none

theorem pseudo_argument_examples :
    pseudoArgument "LANG(en)".toList "lang".toList = some "en".toList ∧ pseudoArgument "lang( )".toList "lang".toList = none := by
  decide

/-- `TryGetLanguage`: `xml:lang`, `lang`, namespaced or any `…:lang`, non-blank. -/
def ownLanguage (candidates : List (Option Str)) : Option Str := candidates.findSome? fun c => c.filter (!blank ·)

theorem own_language_skips_blank : ownLanguage [some " ".toList, none, some "fr".toList] = some "fr".toList := by decide

/-- `GetEffectiveLanguage`: the nearest ancestor with a language. -/
def effectiveLanguage (chain : List (Option Str)) : Str := (chain.findSome? id).getD []

theorem effective_language_inherited : effectiveLanguage [none, some "en-GB".toList] = "en-GB".toList := by decide

/-- `MatchesLanguage`: equal, or a prefix followed by `-`, case-insensitively. -/
def matchesLanguage (lang range : Str) : Bool :=
  if blank range || blank lang then false
  else
    let r := lower range
    let l := lower lang
    l == r || l.take (r.length + 1) == r ++ ['-']

theorem matches_language_examples :
    matchesLanguage "en-US".toList "EN".toList = true ∧ matchesLanguage "english".toList "en".toList = false ∧
    matchesLanguage [] "en".toList = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExCssQuery"
  let f := "src/Svg.Custom/Compatibility/ExCssQuery.cs"
  let r := ["styling.StylingWithCSS"]
  [ ⟨``compound_order, .impl, s, f, "L44-L55", r, "Compound parts apply in order."⟩,
    ⟨``list_union_distinct, .impl, s, f, "L97-L117", r, "Selector lists unite distinct matches."⟩,
    ⟨``classify_examples, .impl, s, f, "L119-L218", ["interact.PointerEvents"], "Interactive pseudo-classes never match."⟩,
    ⟨``complex_unsupported_combinator, .impl, s, f, "L220-L290", r, "Unsupported combinators throw."⟩,
    ⟨``complex_child, .impl, s, f, "L220-L290", r, "Combinators follow their part."⟩,
    ⟨``dispatch_unsupported, .impl, s, f, "L292-L337", r, "Unsupported selector kinds throw."⟩,
    ⟨``not_selector_rule_kept, .impl, s, f, "L292-L337", r, ":not() rules are kept (fixed)."⟩,
    ⟨``not_excludes_inner, .impl, s, f, "L345-L370", r, ":not(X) never matches what X matches."⟩,
    ⟨``not_keeps_unmatched, .impl, s, f, "L345-L370", r, ":not(X) keeps every candidate X misses."⟩,
    ⟨``double_negation_composes, .impl, s, f, "L345-L370", r, "Chained :not() excludes both."⟩,
    ⟨``link_anchor_examples, .impl, s, f, "L377-L380", ["linking.Links"], ":link needs an href."⟩,
    ⟨``pseudo_argument_examples, .impl, s, f, "L382-L394", r, "Pseudo arguments must be non-blank."⟩,
    ⟨``matches_language_examples, .impl, s, f, "L396-L415", ["struct.LangSpaceAttrs"], ":lang matches subtags."⟩,
    ⟨``effective_language_inherited, .impl, s, f, "L417-L428", ["struct.LangSpaceAttrs"], "Languages are inherited."⟩,
    ⟨``own_language_skips_blank, .impl, s, f, "L430-L463", ["struct.LangSpaceAttrs"], "Blank languages are skipped."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExCssQuerySelectors
