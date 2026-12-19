import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part23.cs — quantified laws

  `shape-margin`/spacing resolution and splitting a `<shape-box>` keyword off a CSS shape.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart23Depth

/-- `ResolveShapeSpacing`: the computed raw value resolved to a length, else 0. -/
def resolveShapeSpacing (raw : Option String) (resolve : String → Option Int) : Int :=
  match raw with
  | some r => (resolve r).getD 0
  | none => 0

theorem resolve_shape_spacing_default (raw : Option String) (resolve : String → Option Int) :
    resolveShapeSpacing raw resolve = ((raw.bind resolve).getD 0) ∧
    (raw = none → resolveShapeSpacing raw resolve = 0) := by
  cases raw <;> simp [resolveShapeSpacing]

def ws (c : Char) : Bool := c.isWhitespace

def trim (v : List Char) : List Char := ((v.dropWhile ws).reverse.dropWhile ws).reverse

/-- `TrySplitLeadingShapeBoxKeyword`: split at the first whitespace; the head must be a box. -/
def splitLeading (isBox : List Char → Bool) (v : List Char) : Option (List Char × List Char) :=
  match v.dropWhile (fun c => !ws c) with
  | [] => none
  | _ :: post =>
    if isBox (trim (v.takeWhile (fun c => !ws c))) then
      some (trim (v.takeWhile (fun c => !ws c)), trim post) else none

/-- A leading box keyword is the text before the first whitespace (it contains none), and the
    shape is the trimmed rest; without whitespace nothing is split. -/
theorem split_leading_shape (isBox : List Char → Bool) (v : List Char) (k s : List Char)
    (h : splitLeading isBox v = some (k, s)) :
    ∃ pre c post, v = pre ++ c :: post ∧ ws c = true ∧ (∀ x ∈ pre, ws x = false) ∧
      k = trim pre ∧ isBox k = true ∧ s = trim post := by
  unfold splitLeading at h
  split at h
  · simp at h
  · rename_i c post hd
    split at h
    · rename_i hb
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl⟩ := h
      have hc : ws c = true := by
        have := List.head?_dropWhile_not (fun c => !ws c) v
        rw [hd] at this; simpa using this
      refine ⟨v.takeWhile (fun c => !ws c), c, post, ?_, hc, ?_, rfl, hb, rfl⟩
      · rw [← hd, List.takeWhile_append_dropWhile]
      · intro x hx
        simpa using List.all_eq_true.mp List.all_takeWhile x hx
    · simp at h

/-- The top-level scan of `TrySplitTrailingShapeBoxKeyword`: tracks quotes and parenthesis
    depth and remembers the last whitespace position outside both. -/
def lastSep : List Char → Nat → Nat → Option Char → Option Nat → Option Nat
  | [], _, _, _, last => last
  | c :: cs, i, depth, some q, last => lastSep cs (i + 1) depth (if c = q then none else some q) last
  | c :: cs, i, depth, none, last =>
    if c = '\'' ∨ c = '"' then lastSep cs (i + 1) depth (some c) last
    else if c = '(' then lastSep cs (i + 1) (depth + 1) none last
    else if c = ')' ∧ depth > 0 then lastSep cs (i + 1) (depth - 1) none last
    else if depth = 0 ∧ ws c then lastSep cs (i + 1) depth none (some i)
    else lastSep cs (i + 1) depth none last

theorem last_sep_ws (v : List Char) (rest : List Char) (i depth : Nat) (q : Option Char) (last : Option Nat)
    (hrest : rest = v.drop i) (hlast : ∀ j, last = some j → ∃ h : j < v.length, ws v[j] = true) :
    ∀ j, lastSep rest i depth q last = some j → ∃ h : j < v.length, ws v[j] = true := by
  induction rest generalizing i depth q last with
  | nil => simpa [lastSep] using hlast
  | cons c cs ih =>
    have hi : i < v.length := by
      have : (v.drop i).length = cs.length + 1 := by rw [← hrest]; simp
      simp at this; omega
    have hc : v[i] = c := by
      have : (v.drop i)[0]? = some c := by rw [← hrest]; rfl
      simp [hi] at this; exact this
    have hcs : cs = v.drop (i + 1) := by
      have : (v.drop i).drop 1 = cs := by rw [← hrest]; rfl
      rw [← this, List.drop_drop, Nat.add_comm]
    cases q with
    | some q => exact ih _ _ _ _ hcs hlast
    | none =>
      simp only [lastSep]
      repeat' split
      all_goals first
        | exact ih _ _ _ _ hcs hlast
        | (apply ih _ _ _ _ hcs; rintro j hj; simp only [Option.some.injEq] at hj; subst hj
           rename_i hw; exact ⟨hi, hc ▸ hw.2⟩)

/-- `TrySplitTrailingShapeBoxKeyword`: the tail after the last top-level whitespace must be a box. -/
def splitTrailing (isBox : List Char → Bool) (v : List Char) : Option (List Char × List Char) :=
  match lastSep v 0 0 none none with
  | none => none
  | some j => if isBox (trim (v.drop (j + 1))) then some (trim (v.take j), trim (v.drop (j + 1))) else none

/-- A trailing box keyword is split at a whitespace character of the value (outside quotes and
    parentheses), with the box after it and the shape before it. -/
theorem split_trailing_shape (isBox : List Char → Bool) (v : List Char) (s k : List Char)
    (h : splitTrailing isBox v = some (s, k)) :
    ∃ j, ∃ hj : j < v.length, ws v[j] = true ∧ s = trim (v.take j) ∧ k = trim (v.drop (j + 1)) ∧ isBox k = true := by
  unfold splitTrailing at h
  split at h
  · simp at h
  · rename_i j hj
    obtain ⟨hl, hw⟩ := last_sep_ws v v 0 0 none none (by simp) (by simp) j hj
    split at h
    · rename_i hb
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl⟩ := h
      exact ⟨j, hl, hw, rfl, rfl, hb⟩
    · simp at h

def boxKeywords : List String :=
  ["view-box", "fill-box", "stroke-box", "margin-box", "border-box", "padding-box", "content-box"]

/-- `IsCssShapeBoxKeyword` (`lower` folds case). -/
def isCssShapeBox (lower : String → String) (v : String) : Bool := boxKeywords.contains (lower v)

theorem is_css_shape_box_iff (lower : String → String) (v : String) :
    (isCssShapeBox lower v = true ↔ lower v ∈ boxKeywords) ∧
    (lower v = "margin" → isCssShapeBox lower v = false) ∧
    (lower v = "box" → isCssShapeBox lower v = false) := by
  refine ⟨by simp [isCssShapeBox], fun h => by simp [isCssShapeBox, boxKeywords, h],
    fun h => by simp [isCssShapeBox, boxKeywords, h]⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part23"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part23.cs"
  [ ⟨``resolve_shape_spacing_default, .impl, s, f, "L185-L196", [], "Shape spacing is the resolved computed value, or 0 when missing or unresolvable."⟩,
    ⟨``split_leading_shape, .impl, s, f, "L441-L469", [], "A leading shape-box keyword is the whitespace-free head before the first space."⟩,
    ⟨``split_trailing_shape, .impl, s, f, "L471-L530", [], "A trailing shape-box keyword follows a top-level whitespace character of the value."⟩,
    ⟨``is_css_shape_box_iff, .impl, s, f, "L532-L541", [], "Shape-box keywords are exactly the seven CSS <shape-box> values."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart23Depth
