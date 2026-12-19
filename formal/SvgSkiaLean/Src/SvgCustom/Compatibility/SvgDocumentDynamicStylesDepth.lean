import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgDocument.DynamicStyles.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentDynamicStylesDepth

/-- `UpdateCompatibilityStyleAttribute`. -/
inductive Update | ignored | removed | set deriving DecidableEq

def updateAction (isStyleName blank : Bool) : Update :=
  if !isStyleName then .ignored else if blank then .removed else .set

theorem update_action_spec (n b : Bool) :
    (updateAction n b = .ignored ↔ n = false) ∧ (updateAction n b = .removed ↔ n = true ∧ b = true) := by
  cases n <;> cases b <;> decide

/-- `ApplyCompatibilityStyles`: the CSS processor runs exactly when there are style sources. -/
def runsCssProcessor {S : Type} (sources : Option (List S)) : Bool :=
  match sources with
  | some l => !l.isEmpty
  | none => false

theorem runs_css_processor_spec {S : Type} (sources : Option (List S)) :
    runsCssProcessor sources = true ↔ ∃ l, sources = some l ∧ l ≠ [] := by
  cases sources with
  | none => simp [runsCssProcessor]
  | some l => cases l <;> simp [runsCssProcessor]

/-- `CopyTrackedElements`: mapped elements are added once (the mark succeeds only once). -/
def copyTracked {S T : Type} [DecidableEq T] (map : S → Option T) : List T → List S → List T
  | _, [] => []
  | marked, s :: r =>
    match map s with
    | some t => if t ∈ marked then copyTracked map marked r else t :: copyTracked map (t :: marked) r
    | none => copyTracked map marked r

theorem copy_tracked_fresh {S T : Type} [DecidableEq T] (map : S → Option T) (src : List S) (marked : List T) :
    (copyTracked map marked src).Nodup ∧ ∀ t ∈ copyTracked map marked src, t ∉ marked := by
  induction src generalizing marked with
  | nil => simp [copyTracked]
  | cons s r ih =>
    simp only [copyTracked]
    split
    · rename_i t _
      split
      · exact ih marked
      · rename_i hm
        obtain ⟨h1, h2⟩ := ih (t :: marked)
        refine ⟨List.nodup_cons.2 ⟨fun ht => h2 t ht List.mem_cons_self, h1⟩, ?_⟩
        intro x hx
        rcases List.mem_cons.1 hx with rfl | hx
        · exact hm
        · exact fun h => h2 x hx (List.mem_cons_of_mem _ h)
    · exact ih marked

/-- `HasCompatibilityInlineStyle`. -/
def hasInlineStyle (style : Option String) (blank : String → Bool) : Bool :=
  match style with
  | some s => !blank s
  | none => false

theorem has_inline_style_spec (style : Option String) (blank : String → Bool) :
    hasInlineStyle style blank = true ↔ ∃ s, style = some s ∧ blank s = false := by
  cases style <;> simp [hasInlineStyle]

/-- `EnumerateElements`: pre-order traversal of the element tree. -/
inductive Tree | node (cs : List Tree)

mutual
def preorder : Tree → List Tree
  | .node cs => .node cs :: preorderList cs
def preorderList : List Tree → List Tree
  | [] => []
  | t :: r => preorder t ++ preorderList r
end

theorem preorder_root (t : Tree) : (preorder t).head? = some t := by
  cases t; simp [preorder]

theorem preorder_children (cs : List Tree) : ∀ c ∈ cs, c ∈ preorder (.node cs) := by
  intro c hc
  simp only [preorder, List.mem_cons]
  right
  induction cs with
  | nil => simp at hc
  | cons x r ih =>
    simp only [preorderList, List.mem_append]
    rcases List.mem_cons.1 hc with rfl | hr
    · left; cases c; simp [preorder]
    · right; exact ih hr

/-- `SvgCompatibilityStyleSnapshot` presentation attributes (keys already case-folded). -/
inductive Snap (V : Type) | empty | one (k : String) (v : V) | many (l : List (String × V))

def look {V : Type} : List (String × V) → String → Option V
  | [], _ => none
  | (k', v) :: r, k => if k' = k then some v else look r k

def lookup {V : Type} : Snap V → String → Option V
  | .empty, _ => none
  | .one k' v, k => if k' = k then some v else none
  | .many l, k => look l k

def replaceOrAdd {V : Type} (l : List (String × V)) (k : String) (v : V) : List (String × V) :=
  if (l.map Prod.fst).contains k then l.map (fun p => if p.1 = k then (p.1, v) else p) else l ++ [(k, v)]

/-- `SetPresentationAttribute`. -/
def setAttr {V : Type} (s : Snap V) (k : String) (v : V) : Snap V :=
  match s with
  | .many l => .many (replaceOrAdd l k v)
  | .empty => .one k v
  | .one k' v' => if k' = k then .one k v else .many [(k', v'), (k, v)]

theorem look_map_replace {V : Type} (l : List (String × V)) (k : String) (v : V) (h : k ∈ l.map Prod.fst) :
    look (l.map (fun p => if p.1 = k then (p.1, v) else p)) k = some v := by
  induction l with
  | nil => simp at h
  | cons p r ih =>
    obtain ⟨k', v'⟩ := p
    by_cases hk : k' = k
    · simp [look, hk]
    · simp only [List.map_cons, List.mem_cons] at h
      rcases h with h | h
      · exact absurd h.symm hk
      · simp only [List.map_cons, hk, ↓reduceIte, look]
        exact ih h

theorem look_append_new {V : Type} (l : List (String × V)) (k : String) (v : V) (h : k ∉ l.map Prod.fst) :
    look (l ++ [(k, v)]) k = some v := by
  induction l with
  | nil => simp [look]
  | cons p r ih =>
    obtain ⟨k', v'⟩ := p
    simp only [List.map_cons, List.mem_cons, not_or] at h
    simp only [List.cons_append, look, Ne.symm h.1, ↓reduceIte]
    exact ih h.2

/-- Reading an attribute right after setting it returns the new value. -/
theorem set_then_lookup {V : Type} (s : Snap V) (k : String) (v : V) : lookup (setAttr s k v) k = some v := by
  cases s with
  | empty => simp [setAttr, lookup]
  | one k' v' =>
    by_cases hk : k' = k
    · simp [setAttr, lookup, hk]
    · simp [setAttr, lookup, look, hk]
  | many l =>
    simp only [setAttr, lookup, replaceOrAdd]
    split
    · rename_i hc; exact look_map_replace l k v (by simpa using hc)
    · rename_i hc; exact look_append_new l k v (by simpa using hc)

/-- `RemovePresentationAttribute`. -/
def eraseKey {V : Type} : List (String × V) → String → List (String × V)
  | [], _ => []
  | (k', v) :: r, k => if k' = k then r else (k', v) :: eraseKey r k

def removeAttr {V : Type} (s : Snap V) (k : String) : Snap V :=
  match s with
  | .many l => .many (eraseKey l k)
  | .one k' v => if k' = k then .empty else .one k' v
  | .empty => .empty

theorem look_none_of_not_mem {V : Type} (l : List (String × V)) (k : String) (h : k ∉ l.map Prod.fst) :
    look l k = none := by
  induction l with
  | nil => rfl
  | cons p r ih =>
    obtain ⟨k', v'⟩ := p
    simp only [List.map_cons, List.mem_cons, not_or] at h
    simp [look, Ne.symm h.1, ih h.2]

/-- With unique keys, a removed attribute is gone. -/
theorem remove_then_lookup {V : Type} (s : Snap V) (k : String)
    (hnd : ∀ l, s = .many l → (l.map Prod.fst).Nodup) : lookup (removeAttr s k) k = none := by
  cases s with
  | empty => rfl
  | one k' v => by_cases hk : k' = k <;> simp [removeAttr, lookup, hk]
  | many l =>
    have hn := hnd l rfl
    simp only [removeAttr, lookup]
    induction l with
    | nil => rfl
    | cons p r ih =>
      obtain ⟨k', v'⟩ := p
      simp only [List.map_cons, List.nodup_cons] at hn
      by_cases hk : k' = k
      · subst hk; simp only [eraseKey, ↓reduceIte]; exact look_none_of_not_mem r k' hn.1
      · simp only [eraseKey, hk, ↓reduceIte, look]
        exact ih (fun l' h => by cases h; exact hn.2) hn.2

/-- `IndexOfPresentationAttribute` agrees with `look`: found exactly for present keys. -/
theorem index_of_spec {V : Type} (l : List (String × V)) (k : String) :
    (look l k).isSome = (l.map Prod.fst).contains k := by
  induction l with
  | nil => rfl
  | cons p r ih =>
    obtain ⟨k', v'⟩ := p
    by_cases hk : k' = k
    · simp [look, hk]
    · simp [look, hk, ih, Ne.symm hk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocument.DynamicStyles"
  let f := "src/Svg.Custom/Compatibility/SvgDocument.DynamicStyles.cs"
  [ ⟨``update_action_spec, .impl, s, f, "L194-L212", [], "Non-style names are ignored; blank values remove; others set."⟩,
    ⟨``runs_css_processor_spec, .impl, s, f, "L240-L251", [], "The CSS processor runs exactly when style sources exist."⟩,
    ⟨``copy_tracked_fresh, .impl, s, f, "L504-L531", [], "Copied tracking lists never duplicate an element."⟩,
    ⟨``has_inline_style_spec, .impl, s, f, "L601-L605", [], "An element has an inline style exactly for a non-blank style attribute."⟩,
    ⟨``preorder_root, .impl, s, f, "L614-L634", [], "Element enumeration starts at the scope root."⟩,
    ⟨``preorder_children, .impl, s, f, "L614-L634", [], "Element enumeration visits every child."⟩,
    ⟨``set_then_lookup, .impl, s, f, "L757-L789", [], "A presentation attribute reads back the value just set."⟩,
    ⟨``remove_then_lookup, .impl, s, f, "L791-L809", [], "A removed presentation attribute is gone."⟩,
    ⟨``index_of_spec, .impl, s, f, "L841-L857", [], "Attribute lookup finds exactly the present keys."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentDynamicStylesDepth
