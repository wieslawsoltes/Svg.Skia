import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.4 The `desc` and `title` elements

  * In conforming fragments any `title` should be the first child element of its parent.
  * Authors should give the outermost `svg` of a stand-alone document a `title` child, and
    make titles context-rich ("Introduction to Medieval Bee-Keeping", not "Introduction").
  * User agents should make the outermost `svg`'s title available to users.
  * When several `desc`/`title` elements compete (e.g. for a tooltip), the first is chosen.
-/

namespace SvgSkiaLean.Spec.Struct.DescriptionAndTitleElements

inductive Child | title (text : List String) | desc (text : String) | other (name : String)
  deriving DecidableEq, Repr

def isTitle : Child → Bool | .title _ => true | _ => false

/-- A `title`, if present, is the first child element. -/
def titleFirst : List Child → Bool
  | [] => true
  | _ :: rest => !rest.any isTitle

theorem title_first_child (cs : List Child) (h : titleFirst cs = true) :
    ∀ i (hi : i < cs.length), isTitle cs[i] = true → i = 0 := by
  intro i hi ht
  match cs, i with
  | [], _ => simp at hi
  | _ :: _, 0 => rfl
  | c :: rest, j + 1 =>
    simp only [titleFirst, Bool.not_eq_true', List.any_eq_false] at h
    have hj : j < rest.length := by simp at hi; omega
    exact absurd ht (by simpa using h (rest[j]'hj) (List.getElem_mem hj))

/-- The title exposed by the user agent for a stand-alone document: the first `title` child
  of the outermost `svg`. -/
def documentTitle (rootChildren : List Child) : Option (List String) :=
  rootChildren.findSome? fun | .title t => some t | _ => none

def hasTitle (rootChildren : List Child) : Bool := (documentTitle rootChildren).isSome

theorem first_title_chosen (pre post : List Child) (t : List String)
    (h : ∀ c ∈ pre, isTitle c = false) :
    documentTitle (pre ++ .title t :: post) = some t ∧ hasTitle (pre ++ .title t :: post) = true := by
  have hp : pre.findSome? (fun | .title t => some t | _ => none) = none := by
    rw [List.findSome?_eq_none_iff]; intro c hc; have := h c hc; cases c <;> simp_all [isTitle]
  simp [documentTitle, hasTitle, List.findSome?_append, hp]

/-- The first `desc` likewise. -/
def firstDesc (cs : List Child) : Option String := cs.findSome? fun | .desc d => some d | _ => none

theorem first_desc_chosen (d e : String) (rest : List Child) :
    firstDesc (.desc d :: .desc e :: rest) = some d := by simp [firstDesc]

/-- Context-richness: the title mentions every topic word of the document. -/
def contextRich (topic title : List String) : Bool := topic.all (· ∈ title)

theorem context_rich_titles (topic title extra : List String) (h : contextRich topic title = true) :
    contextRich topic (title ++ extra) = true ∧
    contextRich ["Medieval", "Bee-Keeping"] ["Introduction"] = false ∧
    contextRich ["Medieval", "Bee-Keeping"] ["Introduction", "to", "Medieval", "Bee-Keeping"] = true := by
  refine ⟨?_, by decide, by decide⟩
  simp only [contextRich, List.all_eq_true, decide_eq_true_eq] at h ⊢
  exact fun x hx => List.mem_append_left _ (h x hx)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  let a := "spec:struct.html#DescriptionAndTitleElements"
  [ ⟨``title_first_child, .spec, s, a, "-", ["struct.DescriptionAndTitleElements#1", "element.title"],
      "In a conforming child list a title can only be the first child."⟩,
    ⟨``first_title_chosen, .spec, s, a, "-",
      ["struct.DescriptionAndTitleElements#2", "struct.DescriptionAndTitleElements#5",
       "struct.DescriptionAndTitleElements#6"],
      "The outermost svg's first title is the document title exposed to users."⟩,
    ⟨``first_desc_chosen, .spec, s, a, "-", ["struct.DescriptionAndTitleElements#6", "element.desc"],
      "Among several desc elements the first is chosen."⟩,
    ⟨``context_rich_titles, .spec, s, a, "-",
      ["struct.DescriptionAndTitleElements#3", "struct.DescriptionAndTitleElements#4"],
      "Context-rich titles mention the document's topic; 'Introduction' alone does not."⟩ ]

end SvgSkiaLean.Spec.Struct.DescriptionAndTitleElements
