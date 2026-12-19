import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Styling.Cascade

/-!
  # SVG 1.1 §6.4–6.10 Styling, quantified over all declarations

  * the UA style sheet is the lowest-precedence origin; presentation attributes beat it and
    are themselves beaten by every author rule (they sit at the start of the author sheets
    with specificity 0); inline `style` beats author style sheet rules;
  * with no competing author rules, the presentation attribute's value is applied;
  * presentation attribute names match exactly (case-sensitively);
  * a `style` element outside the outermost `svg` without `type` defaults to `text/css`;
  * `class` is a list of names separated by white space.
-/

namespace SvgSkiaLean.Spec.Styling.CascadePart2
open SvgSkiaLean.Spec.Styling.Cascade

/-- Specificity and source order fit in their key fields. -/
def Bounded {α : Type} (d : Decl α) : Prop := d.specificity < 2 ^ 20 ∧ d.order < 2 ^ 20

theorem key_lt_of_band_lt {α : Type} (a b : Decl α) (ha : Bounded a)
    (h : band a.origin a.important < band b.origin b.important) : a.key < b.key := by
  unfold Decl.key
  unfold Bounded at ha
  simp only [Nat.reducePow] at *
  omega

private theorem fold_pick_mem {α : Type} (ds : List (Decl α)) (b : Decl α) :
    ds.foldl pick b = b ∨ ds.foldl pick b ∈ ds := by
  induction ds generalizing b with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons, List.mem_cons]
    have hp : pick b x = b ∨ pick b x = x := by unfold pick; split <;> simp
    rcases ih (pick b x) with h | h
    · rcases hp with hp | hp <;> rw [hp] at h ⊢
      · exact Or.inl h
      · exact Or.inr (Or.inl h)
    · exact Or.inr (Or.inr h)

/-- If one declaration's key beats all others, it wins the cascade. -/
theorem cascade_unique_max {α : Type} (ds : List (Decl α)) (d : Decl α) (hd : d ∈ ds)
    (h : ∀ e ∈ ds, e.key < d.key ∨ e = d) : cascade ds = some d := by
  cases ds with
  | nil => simp at hd
  | cons x xs =>
    obtain ⟨w, hw, hmax⟩ := cascade_winner_max x xs
    rw [hw]
    have hwm : w ∈ x :: xs := by
      simp only [cascade, Option.some.injEq] at hw; subst hw
      rcases fold_pick_mem xs x with e | e
      · rw [e]; simp
      · simp [e]
    rcases h w hwm with hl | he
    · have := hmax d hd; omega
    · rw [he]

/-- The UA style sheet has the lowest precedence: any other origin's declaration beats it. -/
theorem ua_sheet_lowest {α : Type} (u d : Decl α) (hu : u.origin = .ua) (hb : Bounded u)
    (hd : d.origin ≠ .ua) : u.key < d.key := by
  apply key_lt_of_band_lt _ _ hb
  rw [hu]; cases hi : u.important <;> cases hj : d.important <;> cases ho : d.origin <;>
    simp_all [band]

theorem ua_below_presentation {α : Type} (u p : Decl α) (hu : u.origin = .ua)
    (hp : p.origin = .presentation) (hb : Bounded u) : u.key < p.key :=
  key_lt_of_band_lt _ _ hb (by rw [hu, hp]; cases u.important <;> cases p.important <;> decide)

/-- Presentation attributes override the UA sheet but every normal author rule and inline
  `style` declaration overrides them, whatever its specificity or position. -/
theorem presentation_attribute_precedence {α : Type} (p d : Decl α)
    (hp : p.origin = .presentation) (hpb : Bounded p) :
    (∀ u : Decl α, u.origin = .ua → Bounded u → u.key < p.key) ∧
    ((d.origin = .author ∨ d.origin = .styleAttr) → d.key > p.key) := by
  refine ⟨fun u hu hb => ua_below_presentation u p hu hp hb, fun hd => key_lt_of_band_lt _ _ hpb ?_⟩
  rw [hp]; rcases hd with hd | hd <;> rw [hd] <;>
      cases p.important <;> cases d.important <;> decide

/-- A viewer applies presentation attributes: with only UA declarations competing, the
  presentation attribute's value is the cascaded value. -/
theorem presentation_attribute_applied {α : Type} (uas : List (Decl α)) (p : Decl α)
    (hp : p.origin = .presentation) (hu : ∀ u ∈ uas, u.origin = .ua ∧ Bounded u) :
    winnerValue (uas ++ [p]) = some p.value := by
  unfold winnerValue
  rw [cascade_unique_max _ p (by simp)]
  · rfl
  · intro e he
    simp only [List.mem_append, List.mem_singleton] at he
    rcases he with he | rfl
    · have ⟨h1, h2⟩ := hu e he
      exact Or.inl (ua_below_presentation e p h1 hp h2)
    · exact Or.inr rfl

/-- CSS inline style: a normal `style` attribute declaration beats every normal author
  style sheet rule. -/
theorem inline_style_beats_author {α : Type} (a s : Decl α) (ha : a.origin = .author)
    (hs : s.origin = .styleAttr) (hai : a.important = false) (hb : Bounded a) : a.key < s.key :=
  key_lt_of_band_lt _ _ hb (by rw [ha, hs, hai]; cases s.important <;> decide)

/-- Presentation attribute names are XML names: matched exactly, case-sensitively. -/
theorem presentation_attr_exact (attr prop : String) :
    presentationAttrMatches attr prop = true ↔ attr = prop := by
  simp [presentationAttrMatches]

/-- `style` outside the outermost `svg`: no `type` means `text/css`; a given type is kept. -/
def effectiveStyleType (insideSvg : Bool) (typeAttr : Option String) (contentStyleType : String) :
    String :=
  match typeAttr with
  | some t => t
  | none => if insideSvg then contentStyleType else "text/css"

theorem style_type_default_outside (cst t : String) (inside : Bool) :
    effectiveStyleType false none cst = "text/css" ∧ effectiveStyleType inside (some t) cst = t ∧
    effectiveStyleType true none cst = styleType none cst := by
  simp [effectiveStyleType, styleType]

/-! ### `class`: names separated by white space -/

def isWsp (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r'

def wsSplitAux : List Char → List Char → List (List Char)
  | [], acc => if acc.isEmpty then [] else [acc.reverse]
  | c :: cs, acc =>
    if isWsp c then (if acc.isEmpty then wsSplitAux cs [] else acc.reverse :: wsSplitAux cs [])
    else wsSplitAux cs (c :: acc)

/-- The class names of a `class` attribute value. -/
def classList (v : List Char) : List (List Char) := wsSplitAux v []

private theorem ws_split_word (t r acc : List Char) (ht : ∀ c ∈ t, isWsp c = false) :
    wsSplitAux (t ++ r) acc = wsSplitAux r (t.reverse ++ acc) := by
  induction t generalizing acc with
  | nil => rfl
  | cons c cs ih =>
    simp only [List.cons_append, wsSplitAux, ht c (by simp), Bool.false_eq_true, ite_false]
    rw [ih _ (fun x hx => ht x (by simp [hx]))]
    simp

private theorem ws_split_seps (sep r : List Char) (hs : ∀ c ∈ sep, isWsp c = true) :
    wsSplitAux (sep ++ r) [] = wsSplitAux r [] := by
  induction sep with
  | nil => rfl
  | cons c cs ih =>
    simp only [List.cons_append, wsSplitAux, hs c (by simp), ite_true, List.isEmpty_nil]
    exact ih (fun x hx => hs x (by simp [hx]))

/-- A class name followed by a non-empty white-space run, then anything. -/
theorem class_list_cons (name sep r : List Char) (hn : name ≠ [] ∧ ∀ c ∈ name, isWsp c = false)
    (hs : sep ≠ [] ∧ ∀ c ∈ sep, isWsp c = true) :
    classList (name ++ sep ++ r) = name :: classList r := by
  obtain ⟨c, cs, rfl⟩ : ∃ c cs, sep = c :: cs := by
    cases sep with
    | nil => exact absurd rfl hs.1
    | cons c cs => exact ⟨c, cs, rfl⟩
  unfold classList
  rw [List.append_assoc, ws_split_word _ _ _ hn.2, List.append_nil, List.cons_append]
  have hne : name.reverse.isEmpty = false := by simpa using hn.1
  simp only [wsSplitAux, hs.2 c (by simp), ite_true, hne, Bool.false_eq_true, ite_false,
    List.reverse_reverse, List.cons.injEq, true_and]
  exact ws_split_seps cs r (fun x hx => hs.2 x (by simp [hx]))

/-- Any sequence of names, each followed by white space, yields exactly those class names;
  the element has class `c` iff `c` is one of them. -/
theorem class_names_white_space_separated (items : List (List Char × List Char))
    (h : ∀ x ∈ items, (x.1 ≠ [] ∧ ∀ c ∈ x.1, isWsp c = false) ∧
      (x.2 ≠ [] ∧ ∀ c ∈ x.2, isWsp c = true)) (c : List Char) :
    classList (items.flatMap fun x => x.1 ++ x.2) = items.map (·.1) ∧
    (c ∈ classList (items.flatMap fun x => x.1 ++ x.2) ↔ ∃ x ∈ items, x.1 = c) := by
  have key : classList (items.flatMap fun x => x.1 ++ x.2) = items.map (·.1) := by
    induction items with
    | nil => rfl
    | cons x xs ih =>
      have ⟨h1, h2⟩ := h x (by simp)
      rw [List.flatMap_cons, class_list_cons _ _ _ h1 h2, ih (fun y hy => h y (by simp [hy]))]
      rfl
  refine ⟨key, ?_⟩
  rw [key]; simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Styling"
  [ ⟨``ua_sheet_lowest, .spec, s, "spec:styling.html#UAStyleSheet", "-", ["styling.UAStyleSheet#1"],
      "The UA style sheet is the lowest-precedence origin: every other declaration beats it."⟩,
    ⟨``presentation_attribute_precedence, .spec, s, "spec:styling.html#UsingPresentationAttributes", "-",
      ["styling.UsingPresentationAttributes#2", "styling.UsingPresentationAttributes#1",
       "styling.AlternativesForStyling#1"],
      "Presentation attributes beat the UA sheet and lose to every author rule and inline style."⟩,
    ⟨``presentation_attribute_applied, .spec, s, "spec:styling.html#UsingPresentationAttributes", "-",
      ["conform.ConformingSVGViewers#24", "styling.AlternativesForStyling#1",
       "styling.UsingPresentationAttributes#1"],
      "Absent author rules, the presentation attribute's value is applied over UA defaults."⟩,
    ⟨``cascade_unique_max, .spec, s, "spec:styling.html#SVGUseOfCSS", "-", ["styling.SVGUseOfCSS#1"],
      "A declaration whose cascade key beats all others is the cascaded value."⟩,
    ⟨``inline_style_beats_author, .spec, s, "spec:styling.html#StylingWithCSS", "-",
      ["styling.StylingWithCSS#2", "attribute.style"],
      "Inline style declarations are supported and beat normal author style sheet rules."⟩,
    ⟨``presentation_attr_exact, .spec, s, "spec:styling.html#CaseSensitivity", "-",
      ["styling.CaseSensitivity#1", "styling.CaseSensitivity#2"],
      "A presentation attribute matches a property only under its exact (case-sensitive) name."⟩,
    ⟨``class_names_white_space_separated, .spec, s, "spec:styling.html#ClassAttribute", "-",
      ["styling.ClassAttribute#1", "attribute.class"],
      "For all class values: white-space separated names are exactly the element's class names."⟩,
    ⟨``style_type_default_outside, .spec, s, "spec:styling.html#StyleElement", "-",
      ["styling.StyleElement#2", "element.style"],
      "A style element outside the outermost svg without type defaults to text/css."⟩ ]

end SvgSkiaLean.Spec.Styling.CascadePart2
