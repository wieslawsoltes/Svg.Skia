import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part41.cs — quantified laws

  CSS document white space around line breaks, preserved inline breaks, declared white space and
  rotate values in text subtrees.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart41Depth

/-- Spaces/tabs that are trimmed next to a line break (`IsCssDocumentWhiteSpace` minus `\n`). -/
def trimmable (isWs : Char → Bool) (c : Char) : Bool := isWs c && c != '\n'

def dropTrailing (isWs : Char → Bool) (b : List Char) : List Char :=
  (b.reverse.dropWhile (trimmable isWs)).reverse

/-- The builder loop of `TrimCssDocumentWhiteSpaceAroundLineBreaks`. -/
def trimLoop (isWs : Char → Bool) : List Char → List Char → List Char
  | [], b => b
  | c :: cs, b =>
    if c ≠ '\n' then trimLoop isWs cs (b ++ [c])
    else trimLoop isWs (cs.dropWhile (trimmable isWs)) (dropTrailing isWs b ++ ['\n'])
termination_by l => l.length
decreasing_by
  · simp
  · simp only [List.length_cons]
    have := (List.dropWhile_suffix (trimmable isWs) (l := cs)).length_le
    omega

def trimAroundBreaks (isWs : Char → Bool) (v : List Char) : List Char :=
  if '\n' ∉ v then v else trimLoop isWs v []

theorem count_nl_drop_while (isWs : Char → Bool) (l : List Char) :
    (l.dropWhile (trimmable isWs)).count '\n' = l.count '\n' := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    by_cases h : trimmable isWs c = true
    · have hc : c ≠ '\n' := by intro e; subst e; simp [trimmable] at h
      simp [h, ih, hc]
    · simp [h]

theorem count_nl_drop_trailing (isWs : Char → Bool) (b : List Char) :
    (dropTrailing isWs b).count '\n' = b.count '\n' := by
  simp [dropTrailing, List.count_reverse, count_nl_drop_while]

theorem trim_loop_count (isWs : Char → Bool) (v b : List Char) :
    (trimLoop isWs v b).count '\n' = b.count '\n' + v.count '\n' := by
  match v with
  | [] => simp [trimLoop]
  | c :: cs =>
    rw [trimLoop]
    split
    · rename_i hc
      rw [trim_loop_count isWs cs (b ++ [c])]
      simp [List.count_append, hc]
    · rename_i hc
      simp only [Decidable.not_not] at hc
      subst hc
      rw [trim_loop_count isWs _ _, List.count_append, count_nl_drop_trailing, count_nl_drop_while]
      simp
      omega
termination_by v.length
decreasing_by
  all_goals
    simp only [List.length_cons]
    have := (List.dropWhile_suffix (trimmable isWs) (l := cs)).length_le
    omega

/-- Text without line breaks is unchanged, and trimming never adds or removes line breaks. -/
theorem trim_around_breaks_laws (isWs : Char → Bool) (v : List Char) :
    ('\n' ∉ v → trimAroundBreaks isWs v = v) ∧
    (trimAroundBreaks isWs v).count '\n' = v.count '\n' := by
  refine ⟨fun h => by simp [trimAroundBreaks, h], ?_⟩
  unfold trimAroundBreaks
  split
  · rfl
  · rw [trim_loop_count]; simp

inductive WhiteSpace | normal | pre | nowrap | preLine | preWrap | breakSpaces
  deriving DecidableEq

/-- `PreservesInlineLineBreaks`: a declared white-space model decides; otherwise the legacy
    `white-space` value. -/
def preservesInlineBreaks (declared : Bool) (modelPreserves : Bool) (ws : WhiteSpace) : Bool :=
  if declared then modelPreserves else ws = .preLine || ws = .preWrap || ws = .breakSpaces

theorem preserves_inline_breaks_cases (declared modelPreserves : Bool) (ws : WhiteSpace) :
    (declared = true → preservesInlineBreaks declared modelPreserves ws = modelPreserves) ∧
    (declared = false → (preservesInlineBreaks declared modelPreserves ws = true ↔
      ws = .preLine ∨ ws = .preWrap ∨ ws = .breakSpaces)) := by
  constructor
  · rintro rfl; rfl
  · rintro rfl; cases ws <;> simp [preservesInlineBreaks]

/-- One element's own cascaded values for `white-space`, `white-space-collapse`,
    `text-wrap-mode`, `white-space-trim`, in that order. -/
def firstPresent : List (Option String) → Option String
  | [] => none
  | some v :: _ => some v
  | none :: rest => firstPresent rest

/-- `HasDeclaredWhiteSpace` over the element and its ancestors: the first present property of
    an element must be non-blank. -/
def hasDeclaredWhiteSpace (blank : String → Bool) (chain : List (List (Option String))) : Bool :=
  chain.any (fun props => match firstPresent props with | some v => !blank v | none => false)

/-- White space is declared exactly when some element on the ancestor chain has a non-blank
    first present property; a present but blank `white-space` hides that element's later
    properties. -/
theorem has_declared_white_space_iff (blank : String → Bool) (chain : List (List (Option String)))
    (b : String) (rest : List (Option String)) (hb : blank b = true) :
    (hasDeclaredWhiteSpace blank chain = true ↔
      ∃ props ∈ chain, ∃ v, firstPresent props = some v ∧ blank v = false) ∧
    hasDeclaredWhiteSpace blank [some b :: rest] = false := by
  constructor
  · simp only [hasDeclaredWhiteSpace, List.any_eq_true]
    constructor
    · rintro ⟨props, hp, h⟩
      split at h
      · rename_i v hv; exact ⟨props, hp, v, hv, by simpa using h⟩
      · simp at h
    · rintro ⟨props, hp, v, hv, hbv⟩
      exact ⟨props, hp, by simp [hv, hbv]⟩
  · simp [hasDeclaredWhiteSpace, firstPresent, hb]

/-- Text subtrees: own rotate values, and children with their renderability. -/
inductive TNode | mk (rotate : Bool) (children : List (Bool × TNode))

mutual
/-- `ContainsRotateValuesInTextSubtree` (non-renderable children are skipped). -/
def containsRotate : TNode → Bool
  | .mk r ch => r || containsRotateList ch
def containsRotateList : List (Bool × TNode) → Bool
  | [] => false
  | (ok, t) :: rest => (ok && containsRotate t) || containsRotateList rest
end

mutual
/-- Rotating elements reachable through renderable children. -/
def rotateCount : TNode → Nat
  | .mk r ch => (if r then 1 else 0) + rotateCountList ch
def rotateCountList : List (Bool × TNode) → Nat
  | [] => 0
  | (ok, t) :: rest => (if ok then rotateCount t else 0) + rotateCountList rest
end

mutual
theorem contains_rotate_iff : (t : TNode) → (containsRotate t = true ↔ 0 < rotateCount t)
  | .mk r ch => by
    have := contains_rotate_list_iff ch
    cases r <;> simp [containsRotate, rotateCount, this] <;> omega
theorem contains_rotate_list_iff : (ts : List (Bool × TNode)) → (containsRotateList ts = true ↔ 0 < rotateCountList ts)
  | [] => by simp [containsRotateList, rotateCountList]
  | (ok, t) :: rest => by
    have h1 := contains_rotate_iff t
    have h2 := contains_rotate_list_iff rest
    cases ok <;> simp [containsRotateList, rotateCountList, h1, h2] <;> omega
end

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part41"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part41.cs"
  [ ⟨``trim_around_breaks_laws, .impl, s, f, "L221-L250", [], "Trimming white space around line breaks keeps every line break and leaves break-free text alone."⟩,
    ⟨``preserves_inline_breaks_cases, .impl, s, f, "L292-L297", [], "Inline breaks follow the declared white-space model, else pre-line/pre-wrap/break-spaces."⟩,
    ⟨``has_declared_white_space_iff, .impl, s, f, "L320-L335", [], "White space is declared when an ancestor's first present white-space property is non-blank."⟩,
    ⟨``contains_rotate_iff, .impl, s, f, "L525-L544", [], "Rotate values are found exactly when reachable through renderable text children."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart41Depth
