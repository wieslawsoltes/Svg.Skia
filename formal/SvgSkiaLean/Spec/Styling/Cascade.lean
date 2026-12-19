import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.3–6.16 Styling: presentation attributes, CSS, `style`, inheritance

  * presentation attributes count as author rules of specificity 0 at the *start* of the author
    style sheet: overridden by every author CSS rule and by the `style` attribute, but they
    override the UA style sheet; `!important` user rules beat `!important` author rules (CSS2);
  * the declaration with the greatest (band, specificity, order) key wins;
  * computed values: `inherit` takes the parent's computed value (even for non-inherited
    properties); an unspecified inherited property takes the parent's value, a non-inherited one
    its initial value;
  * presentation attribute names are case-sensitive, CSS keywords are not;
  * `class` is a white-space separated list of class names.
-/

namespace SvgSkiaLean.Spec.Styling.Cascade

inductive Origin | ua | user | presentation | author | styleAttr
  deriving Repr, DecidableEq

/-- Precedence band (normal declarations 0–4, important 5–7). -/
def band (o : Origin) (important : Bool) : Nat :=
  match important, o with
  | false, .ua => 0 | false, .user => 1 | false, .presentation => 2
  | false, .author => 3 | false, .styleAttr => 4
  | true, .author => 5 | true, .styleAttr => 6 | true, .user => 7
  | true, .ua => 0 | true, .presentation => 2

structure Decl (α : Type) where
  origin : Origin
  important : Bool
  specificity : Nat
  order : Nat
  value : α

/-- Cascade key (specificity and order assumed `< 2^20`). -/
def Decl.key {α : Type} (d : Decl α) : Nat :=
  band d.origin d.important * 2 ^ 40 + d.specificity * 2 ^ 20 + d.order

def pick {α : Type} (best d : Decl α) : Decl α := if best.key ≤ d.key then d else best

/-- The winning declaration. -/
def cascade {α : Type} : List (Decl α) → Option (Decl α)
  | [] => none
  | d :: ds => some (ds.foldl pick d)

theorem fold_pick_max {α : Type} (ds : List (Decl α)) (b : Decl α) :
    b.key ≤ (ds.foldl pick b).key ∧ ∀ d ∈ ds, d.key ≤ (ds.foldl pick b).key := by
  induction ds generalizing b with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons, List.mem_cons]
    obtain ⟨h1, h2⟩ := ih (pick b x)
    have hb : b.key ≤ (pick b x).key ∧ x.key ≤ (pick b x).key := by
      unfold pick; split <;> omega
    refine ⟨Nat.le_trans hb.1 h1, fun d hd => ?_⟩
    rcases hd with rfl | hd
    · exact Nat.le_trans hb.2 h1
    · exact h2 d hd

/-- The winner has the greatest key of all declarations. -/
theorem cascade_winner_max {α : Type} (d : Decl α) (ds : List (Decl α)) :
    ∃ w, cascade (d :: ds) = some w ∧ ∀ e ∈ d :: ds, e.key ≤ w.key := by
  refine ⟨ds.foldl pick d, rfl, fun e he => ?_⟩
  obtain ⟨h1, h2⟩ := fold_pick_max ds d
  simp only [List.mem_cons] at he
  rcases he with rfl | he
  · exact h1
  · exact h2 e he

def winnerValue {α : Type} (ds : List (Decl α)) : Option α := (cascade ds).map (·.value)

/-- Precedence examples: CSS rule (even later/less specific) beats the presentation attribute,
    the `style` attribute beats CSS, presentation attributes beat the UA sheet, specificity then
    order decide among author rules, and user `!important` beats author `!important`. -/
theorem precedence_examples :
    winnerValue [⟨.presentation, false, 0, 5, "red"⟩, ⟨.author, false, 0, 1, "blue"⟩] = some "blue" ∧
    winnerValue [⟨.author, false, 100, 9, "blue"⟩, ⟨.styleAttr, false, 0, 0, "green"⟩] = some "green" ∧
    winnerValue [⟨.ua, false, 10, 9, "black"⟩, ⟨.presentation, false, 0, 0, "red"⟩] = some "red" ∧
    winnerValue [⟨.author, false, 11, 1, "a"⟩, ⟨.author, false, 1, 2, "b"⟩] = some "a" ∧
    winnerValue [⟨.author, false, 1, 1, "a"⟩, ⟨.author, false, 1, 2, "b"⟩] = some "b" ∧
    winnerValue [⟨.user, true, 0, 0, "u"⟩, ⟨.author, true, 9, 9, "a"⟩] = some "u" := by decide

/-- A specified value: a concrete value or the `inherit` keyword. -/
inductive Specified (α : Type) | value (v : α) | inherit

def computedValue {α : Type} (inherited : Bool) (initial parent : α) : Option (Specified α) → α
  | some (.value v) => v
  | some .inherit => parent
  | none => if inherited then parent else initial

theorem computed_value_rules {α : Type} (init parent v : α) (inh : Bool) :
    computedValue inh init parent (some (.value v)) = v ∧
    computedValue inh init parent (some .inherit) = parent ∧
    computedValue true init parent none = parent ∧
    computedValue false init parent none = init := by
  simp [computedValue]

/-- Presentation attribute names match case-sensitively; CSS property names do not. -/
def presentationAttrMatches (attr prop : String) : Bool := attr == prop
def cssPropertyMatches (decl prop : String) : Bool :=
  decl.toList.map Char.toLower == prop.toList.map Char.toLower

theorem case_sensitivity :
    presentationAttrMatches "FILL" "fill" = false ∧ cssPropertyMatches "FILL" "fill" = true := by
  decide

/-- `class` attribute: the element matches `.c` iff `c` is one of its white-space separated
    class names. -/
def classNames (v : String) : List String :=
  (v.toList.splitBy (fun a b => (a == ' ') == (b == ' '))).filterMap
    (fun cs => if cs.all (· == ' ') then none else some (String.ofList cs))

def hasClass (v c : String) : Bool := (classNames v).contains c

theorem class_matching :
    hasClass "big  red" "red" = true ∧ hasClass "big red" "re" = false ∧
    classNames "a b" = ["a", "b"] := by decide

/-- `style` element / `contentStyleType`: missing `type` uses the document's
    `contentStyleType` (default `text/css`); `media` defaults to `all`. -/
def styleType (typeAttr : Option String) (contentStyleType : String) : String :=
  typeAttr.getD contentStyleType

def styleApplies (media : Option (List String)) (medium : String) : Bool :=
  (media.getD ["all"]).any (fun m => m == "all" || m == medium)

theorem style_element_defaults :
    styleType none "text/css" = "text/css" ∧ styleApplies none "screen" = true ∧
    styleApplies (some ["print"]) "screen" = false ∧
    styleApplies (some ["aural"]) "screen" = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Styling"
  [ ⟨``cascade_winner_max, .spec, s, "spec:styling.html#SVGUseOfCSS", "-",
      ["styling.AlternativesForStyling#2", "styling.SVGUseOfCSS#1", "conform.ConformingSVGViewers#25", "styling.SVGUseOfCSS", "styling.StylingWithCSS", "styling.Chapter",
       "styling.StylingScenarios"],
      "The cascade winner has the greatest (band, specificity, order) key."⟩,
    ⟨``precedence_examples, .spec, s, "spec:styling.html#UsingPresentationAttributes", "-",
      ["styling.AlternativesForStyling#1", "styling.UsingPresentationAttributes#1", "styling.UsingPresentationAttributes#2", "styling.StylingWithCSS#2", "styling.UAStyleSheet#1", "conform.ConformingSVGViewers#24", "styling.UsingPresentationAttributes", "styling.StyleAttribute", "attribute.style",
       "styling.AlternativesForStyling", "styling.StylingWithXSL", "styling.UAStyleSheet",
       "styling.ReferencingExternalStyleSheets", "concepts.Stylable"],
      "Presentation attributes < author CSS < style attribute; UA < presentation."⟩,
    ⟨``computed_value_rules, .spec, s, "spec:styling.html#Inheritance", "-",
      ["styling.Inheritance", "styling.Scope"],
      "inherit takes the parent's computed value; unspecified values inherit or reset."⟩,
    ⟨``case_sensitivity, .spec, s, "spec:styling.html#CaseSensitivity", "-",
      ["styling.CaseSensitivity#1", "styling.CaseSensitivity#2", "styling.CaseSensitivity#5", "styling.CaseSensitivity"],
      "Presentation attributes are case-sensitive, CSS property names are not."⟩,
    ⟨``class_matching, .spec, s, "spec:styling.html#ClassAttribute", "-",
      ["styling.ClassAttribute#1", "styling.ClassAttribute", "attribute.class", "types.InterfaceSVGStylable"],
      "class is a white-space separated list of names matched exactly."⟩,
    ⟨``style_element_defaults, .spec, s, "spec:styling.html#StyleElement", "-",
      ["styling.StyleElement#2", "styling.StyleElement", "element.style", "styling.DefaultStyleSheetLanguage",
       "attribute.type", "attribute.media", "attribute.title", "attribute.contentStyleType",
       "styling.InterfaceSVGStyleElement", "styling.DOMInterfaces", "styling.AuralStyleSheets"],
      "style type defaults to contentStyleType (text/css), media to all; aural rules do not apply."⟩ ]

end SvgSkiaLean.Spec.Styling.Cascade
