import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part24.cs — quantified laws

  Splitting CSS shapes at a top-level keyword, ellipse radii and CSS function arguments.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart24Depth

def ws (c : Char) : Bool := c.isWhitespace

def trim (v : List Char) : List Char := ((v.dropWhile ws).reverse.dropWhile ws).reverse

/-- Case-insensitive match of `kw` at position `i`. -/
def matchAt (v : List Char) (i : Nat) (kw : List Char) : Bool :=
  decide (i + kw.length ≤ v.length) && ((v.drop i).take kw.length).map Char.toLower == kw.map Char.toLower

/-- The scan of `TrySplitCssShapeKeyword`: first position outside quotes and parentheses where
    the keyword matches with identifier boundaries (`boundary`) on both sides. -/
def findKeyword (v kw : List Char) (boundary : Int → Bool) : List Char → Nat → Nat → Option Char → Option Nat
  | [], _, _, _ => none
  | c :: cs, i, depth, some q => findKeyword v kw boundary cs (i + 1) depth (if c = q then none else some q)
  | c :: cs, i, depth, none =>
    if c = '\'' ∨ c = '"' then findKeyword v kw boundary cs (i + 1) depth (some c)
    else if c = '(' then findKeyword v kw boundary cs (i + 1) (depth + 1) none
    else if c = ')' ∧ depth > 0 then findKeyword v kw boundary cs (i + 1) (depth - 1) none
    else if depth = 0 ∧ boundary ((i : Int) - 1) ∧ boundary ((i + kw.length : Nat) : Int) ∧ matchAt v i kw then some i
    else findKeyword v kw boundary cs (i + 1) depth none

theorem find_keyword_matches (v kw : List Char) (boundary : Int → Bool) (rest : List Char)
    (i depth : Nat) (q : Option Char) (j : Nat) (h : findKeyword v kw boundary rest i depth q = some j) :
    matchAt v j kw = true ∧ boundary ((j : Int) - 1) = true ∧
      boundary ((j + kw.length : Nat) : Int) = true ∧ i ≤ j := by
  induction rest generalizing i depth q with
  | nil => simp [findKeyword] at h
  | cons c cs ih =>
    cases q with
    | some q => have := ih _ _ _ h; exact ⟨this.1, this.2.1, this.2.2.1, by omega⟩
    | none =>
      simp only [findKeyword] at h
      repeat' split at h
      all_goals first
        | (have := ih _ _ _ h; exact ⟨this.1, this.2.1, this.2.2.1, by omega⟩)
        | (rename_i hm; simp only [Option.some.injEq] at h; subst h
           exact ⟨hm.2.2.2, hm.2.1, hm.2.2.1, Nat.le_refl _⟩)

/-- `TrySplitCssShapeKeyword`: text before and after the first top-level keyword. -/
def splitKeyword (v kw : List Char) (boundary : Int → Bool) : Option (List Char × List Char) :=
  match findKeyword v kw boundary v 0 0 none with
  | some i => some (trim (v.take i), trim (v.drop (i + kw.length)))
  | none => none

/-- A split happens only at an occurrence of the keyword (ignoring case) with identifier
    boundaries on both sides; the parts are the trimmed text around that occurrence. -/
theorem split_keyword_at_occurrence (v kw : List Char) (boundary : Int → Bool) (b a : List Char)
    (h : splitKeyword v kw boundary = some (b, a)) :
    ∃ i occ, v = v.take i ++ occ ++ v.drop (i + kw.length) ∧ occ.map Char.toLower = kw.map Char.toLower ∧
      boundary ((i : Int) - 1) = true ∧ boundary ((i + kw.length : Nat) : Int) = true ∧
      b = trim (v.take i) ∧ a = trim (v.drop (i + kw.length)) := by
  unfold splitKeyword at h
  split at h
  · rename_i i hi
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    obtain ⟨hm, hl, hb, _⟩ := find_keyword_matches v kw boundary v 0 0 none i hi
    simp only [matchAt, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at hm
    refine ⟨i, (v.drop i).take kw.length, ?_, hm.2, hl, hb, rfl, rfl⟩
    rw [List.append_assoc, ← List.drop_drop, List.take_append_drop, List.take_append_drop]
  · simp at h

/-- `GetEllipseShapeRadius` (`closest-side` / `farthest-side`). -/
def ellipseRadius (center near far : Int) (closest : Bool) : Int :=
  let n := (center - near).natAbs
  let f := (far - center).natAbs
  if closest then min n f else max n f

theorem ellipse_radius_bounds (center near far : Int) :
    0 ≤ ellipseRadius center near far true ∧
    ellipseRadius center near far true ≤ ellipseRadius center near far false ∧
    (ellipseRadius center near far true = (center - near).natAbs ∨
      ellipseRadius center near far true = (far - center).natAbs) ∧
    (ellipseRadius center near far false = (center - near).natAbs ∨
      ellipseRadius center near far false = (far - center).natAbs) := by
  simp only [ellipseRadius, ↓reduceIte, Bool.false_eq_true]
  omega

/-- `TryGetCssFunctionArguments`: `name(` (any case) … `)`, arguments trimmed. -/
def functionArguments (v name : List Char) : Option (List Char) :=
  let p := name ++ ['(']
  if decide (p.length ≤ v.length) && (v.take p.length).map Char.toLower == p.map Char.toLower &&
      v.getLast? == some ')' then
    some (trim ((v.drop p.length).dropLast))
  else none

theorem function_arguments_cases (v name : List Char) :
    (v.getLast? ≠ some ')' → functionArguments v name = none) ∧
    ((v.take (name.length + 1)).map Char.toLower ≠ (name ++ ['(']).map Char.toLower →
      functionArguments v name = none) ∧
    (∀ a, functionArguments v name = some a → a = trim ((v.drop (name.length + 1)).dropLast)) := by
  refine ⟨fun h => ?_, fun h => ?_, fun a h => ?_⟩
  · simp [functionArguments, h]
  · simp only [functionArguments, List.length_append, List.length_singleton]
    split
    · rename_i hc; simp only [Bool.and_eq_true, beq_iff_eq] at hc; exact absurd hc.1.2 h
    · rfl
  · simp only [functionArguments, List.length_append, List.length_singleton] at h
    split at h
    · simp only [Option.some.injEq] at h; exact h.symm
    · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part24"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part24.cs"
  [ ⟨``split_keyword_at_occurrence, .impl, s, f, "L189-L238", [], "CSS shapes are split only at a bounded top-level occurrence of the keyword."⟩,
    ⟨``ellipse_radius_bounds, .impl, s, f, "L519-L526", [], "closest-side radii never exceed farthest-side radii; both are side distances."⟩,
    ⟨``function_arguments_cases, .impl, s, f, "L577-L589", [], "CSS function arguments need name( … ) and are the trimmed text between."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart24Depth
