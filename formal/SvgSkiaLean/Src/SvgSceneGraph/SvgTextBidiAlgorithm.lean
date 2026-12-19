import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs — the bidi algorithm steps

  `HasParagraphSeparators`, `CreatePlainTextVisualRuns` (one paragraph per separator),
  `CloneRange`, `CreateParagraphVisualRuns`, `ResolvePlainTextDirection` (first strong character),
  `ResolveExplicitLevels` (embedding levels, overrides, isolates), `ResolveWeakClasses`,
  `ResolveNeutralClasses`, `ResolvePairedBracketClasses` / `ResolvePairedBracketClass`,
  `ResolveImplicitLevels`, `CreateLogicalRuns` / `AddRunIfNotEmpty` and `ReorderRunsVisually`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiAlgorithm

inductive BC where
  | L | R | AL | EN | ES | ET | AN | CS | NSM | BN | B | S | WS | ON
  deriving DecidableEq

/-- `HasParagraphSeparators`. -/
def hasSeparators (cs : List BC) : Bool := cs.contains .B

theorem separators_vector : hasSeparators [.L, .B] = true ∧ hasSeparators [.L, .WS] = false := by decide

/-- `CreatePlainTextVisualRuns`: paragraphs between separators. -/
def paragraphs : List BC → List BC → List (List BC)
  | [], cur => if cur.isEmpty then [] else [cur]
  | c :: cs, cur => if c = .B then (if cur.isEmpty then [] else [cur]) ++ paragraphs cs [] else paragraphs cs (cur ++ [c])

theorem paragraphs_vector : paragraphs [.L, .B, .R, .R] [] = [[.L], [.R, .R]] := by decide

/-- `CloneRange`: copies the half-open range. -/
def cloneRange {α : Type} (xs : List α) (s e : Nat) : List α := (xs.drop s).take (e - s)

theorem clone_range_length {α : Type} (xs : List α) (s e : Nat) (h : e ≤ xs.length) : (cloneRange xs s e).length = e - s := by
  simp [cloneRange]; omega

/-- `ResolvePlainTextDirection`: first strong character, else the fallback (`true` = RTL). -/
def firstStrong : List BC → Bool → Bool
  | [], fallback => fallback
  | c :: cs, fallback => if c = .L then false else if c = .R || c = .AL then true else firstStrong cs fallback

theorem first_strong_vector : firstStrong [.EN, .WS, .AL, .L] false = true ∧ firstStrong [.EN] true = true := by decide

/-- `ResolveExplicitLevels` / `GetNextEmbeddingLevel`: the next odd (RTL) or even (LTR) level. -/
def nextLevel (level : Nat) (rtl : Bool) : Nat :=
  let n := level + 1
  if !rtl && n % 2 = 1 then n + 1 else if rtl && n % 2 = 0 then n + 1 else n

theorem next_level_parity (l : Nat) (rtl : Bool) : (nextLevel l rtl % 2 = 1) = (rtl = true) := by
  cases rtl <;> simp [nextLevel] <;> split <;> omega

theorem next_level_greater (l : Nat) (rtl : Bool) : l < nextLevel l rtl := by
  unfold nextLevel; dsimp only; split
  · omega
  · split <;> omega

/-- `ResolveImplicitLevels` (I1/I2). -/
def implicit (level : Nat) (c : BC) : Nat :=
  if c = .BN then level
  else if level % 2 = 1 then (if c = .L || c = .EN || c = .AN then level + 1 else level)
  else if c = .R then level + 1 else if c = .EN || c = .AN then level + 2 else level

theorem implicit_ltr_number : implicit 0 .EN = 2 ∧ implicit 0 .R = 1 ∧ implicit 1 .L = 2 ∧ implicit 1 .R = 1 := by decide

theorem implicit_never_lowers (l : Nat) (c : BC) : l ≤ implicit l c := by
  unfold implicit; split
  · omega
  · split <;> (try split) <;> (try split) <;> omega

/-- `ResolveWeakClasses` (W1–W7 on a sequence; `sos` is the embedding direction). -/
def w2 (prevStrongAl : Bool) (c : BC) : BC := if c = .EN && prevStrongAl then .AN else c

def w3 (c : BC) : BC := if c = .AL then .R else c

def w4 (prev c next : BC) : BC :=
  if c = .ES && prev = .EN && next = .EN then .EN
  else if c = .CS && prev = next && (prev = .EN || prev = .AN) then prev else c

def w6 (c : BC) : BC := if c = .ES || c = .ET || c = .CS then .ON else c

def w7 (prevStrongL : Bool) (c : BC) : BC := if c = .EN && prevStrongL then .L else c

theorem weak_arabic_number : w2 true .EN = .AN ∧ w3 .AL = .R := by decide

theorem weak_number_separator : w4 .EN .CS .EN = .EN ∧ w4 .EN .ES .AN = .ES := by decide

theorem weak_separator_neutral : w6 .CS = .ON ∧ w7 true .EN = .L := by decide

/-- `ResolveNeutralClasses` (N1/N2): neutrals between matching directions take it, otherwise
    the embedding direction. Numbers count as R. -/
def strongOrNumber (c : BC) : Option BC :=
  match c with
  | .L => some .L
  | .R | .AL | .EN | .AN => some .R
  | _ => none

def neutral (prev next : Option BC) (embedding : BC) : BC :=
  match prev, next with
  | some p, some n => if p = n then p else embedding
  | _, _ => embedding

theorem neutral_between_rtl : neutral (strongOrNumber .R) (strongOrNumber .AN) .L = .R := by decide

theorem neutral_mismatch : neutral (some .L) (some .R) .R = .R ∧ neutral (some .L) (some .R) .L = .L := by decide

/-- `ResolvePairedBracketClasses`: closing brackets match the nearest open bracket of their kind. -/
def pairBrackets : List (Nat × Int) → List Nat → List (Nat × Nat)
  | [], _ => []
  | (i, k) :: rest, stack =>
    if 0 < k then pairBrackets rest (i :: stack)
    else
      match stack.find? (fun _ => true) with
      | some o => (o, i) :: pairBrackets rest stack.tail
      | none => pairBrackets rest stack

theorem pair_brackets_nested : pairBrackets [(0, 1), (2, 1), (4, -1), (6, -1)] [] = [(2, 4), (0, 6)] := by decide

/-- `ResolvePairedBracketClass` (N0): embedding strong inside wins; opposite only with matching
    context; otherwise unchanged. -/
def bracketClass (embedding : BC) (hasEmbedding hasOpposite prevOpposite : Bool) : Option BC :=
  let opposite := if embedding = .L then BC.R else BC.L
  if hasEmbedding then some embedding
  else if hasOpposite then some (if prevOpposite then opposite else embedding)
  else none

theorem bracket_embedding : bracketClass .L true true true = some .L := rfl

theorem bracket_opposite_context : bracketClass .L false true true = some .R ∧ bracketClass .L false true false = some .L := ⟨rfl, rfl⟩

theorem bracket_no_strong : bracketClass .R false false true = none := rfl

/-- `CreateLogicalRuns` / `AddRunIfNotEmpty`: consecutive equal levels form a run; zero-length runs
    are dropped. -/
def runs : List Nat → List (Nat × Nat)
  | [] => []
  | l :: ls => match runs ls with
    | (m, n) :: rest => if l = m then (m, n + 1) :: rest else (l, 1) :: (m, n) :: rest
    | [] => [(l, 1)]

theorem runs_vector : runs [0, 0, 1, 1, 0] = [(0, 2), (1, 2), (0, 1)] := by decide

theorem runs_cover (ls : List Nat) : ((runs ls).map (·.2)).sum = ls.length := by
  induction ls with
  | nil => rfl
  | cons l ls ih =>
    simp only [runs]
    cases h : runs ls with
    | nil => rw [h] at ih; simp at ih ⊢; cases ls <;> simp_all
    | cons p rest =>
      obtain ⟨m, n⟩ := p
      rw [h] at ih
      simp only
      split
      · simp at ih ⊢; omega
      · simp at ih ⊢; omega

def addRun (rs : List (Nat × Nat)) (len : Nat) (r : Nat × Nat) : List (Nat × Nat) := if 0 < len then rs ++ [r] else rs

theorem add_run_empty (rs : List (Nat × Nat)) (r : Nat × Nat) : addRun rs 0 r = rs := rfl

/-- `ReorderRunsVisually` (UAX #9 L2 on run levels): reverse from the highest level down to the
    lowest level rounded up to odd. -/
def reverseFrom (lvl : Nat) : List (Nat × Nat) → List (Nat × Nat) → List (Nat × Nat)
  | [], seg => seg.reverse
  | r :: rs, seg => if lvl ≤ r.1 then reverseFrom lvl rs (seg ++ [r]) else seg.reverse ++ r :: reverseFrom lvl rs []

def reorder (rs : List (Nat × Nat)) (_baseRtl : Bool) : List (Nat × Nat) :=
  let maxLevel := (rs.map (·.1)).foldl max 0
  let minLevel : Nat := (rs.map (·.1)).foldl min ((rs.map (·.1)).headD 0)
  let minOdd := if minLevel % 2 = 1 then minLevel else minLevel + 1
  (List.range (maxLevel + 1 - minOdd)).foldl (fun acc k => reverseFrom (maxLevel - k) acc []) rs

theorem reorder_rtl_run : reorder [(0, 0), (1, 1), (0, 2)] false = [(0, 0), (1, 1), (0, 2)] := by decide

theorem reorder_rtl_pair : reorder [(1, 0), (1, 1)] true = [(1, 1), (1, 0)] := by decide

/-- Fixed (was DEFECT, confirmed by running `TryGetVisualText`): a left-to-right paragraph with no
    odd levels — `abc` + LRI `def` PDI, levels 0 and 2 — keeps its logical order. -/
theorem even_levels_keep_order : reorder [(0, 0), (2, 1)] false = [(0, 0), (2, 1)] := by decide

theorem nested_rtl_in_ltr_reversed : reorder [(0, 0), (1, 1), (1, 2), (0, 3)] false = [(0, 0), (1, 2), (1, 1), (0, 3)] := by
  decide

/-- `CreateParagraphVisualRuns`: a single logical run needs no reordering. -/
def paragraphRuns (logical : List (Nat × Nat)) (baseRtl : Bool) : List (Nat × Nat) :=
  if logical.length ≤ 1 then logical else reorder logical baseRtl

theorem paragraph_single (r : Nat × Nat) (b : Bool) : paragraphRuns [r] b = [r] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.Part01.cs"
  let bidi := ["text.RelationshipWithBiDirectionality"]
  [ ⟨``separators_vector, .impl, s, f, "L60-L71", bidi, "Paragraph separators are detected."⟩,
    ⟨``paragraphs_vector, .impl, s, f, "L73-L108", ["property.unicode-bidi"], "plaintext resolves each paragraph separately."⟩,
    ⟨``clone_range_length, .impl, s, f, "L110-L119", [], "Cloned ranges keep their length."⟩,
    ⟨``paragraph_single, .impl, s, f, "L121-L138", bidi, "A single run needs no reordering."⟩,
    ⟨``first_strong_vector, .impl, s, f, "L140-L152", ["property.unicode-bidi"], "plaintext uses the first strong character."⟩,
    ⟨``next_level_parity, .impl, s, f, "L154-L248", bidi, "Embeddings use the next level of their direction."⟩,
    ⟨``next_level_greater, .impl, s, f, "L154-L248", bidi, "Embedding levels increase."⟩,
    ⟨``weak_arabic_number, .impl, s, f, "L250-L340", bidi, "European numbers after Arabic letters become Arabic numbers."⟩,
    ⟨``weak_number_separator, .impl, s, f, "L250-L340", bidi, "Separators between numbers join them."⟩,
    ⟨``weak_separator_neutral, .impl, s, f, "L250-L340", bidi, "Remaining separators are neutral; numbers after L become L."⟩,
    ⟨``neutral_between_rtl, .impl, s, f, "L342-L375", bidi, "Neutrals between right-to-left text are right-to-left."⟩,
    ⟨``neutral_mismatch, .impl, s, f, "L342-L375", bidi, "Mismatched neutrals take the embedding direction."⟩,
    ⟨``pair_brackets_nested, .impl, s, f, "L377-L413", bidi, "Brackets pair innermost first."⟩,
    ⟨``bracket_embedding, .impl, s, f, "L415-L462", bidi, "Brackets around embedding-direction text take it."⟩,
    ⟨``bracket_opposite_context, .impl, s, f, "L415-L462", bidi, "Brackets take the opposite direction only with context."⟩,
    ⟨``bracket_no_strong, .impl, s, f, "L415-L462", bidi, "Brackets without strong content are unchanged."⟩,
    ⟨``implicit_ltr_number, .impl, s, f, "L464-L494", bidi, "Implicit levels raise numbers and opposite text."⟩,
    ⟨``implicit_never_lowers, .impl, s, f, "L464-L494", bidi, "Implicit resolution never lowers a level."⟩,
    ⟨``runs_vector, .impl, s, f, "L496-L523", bidi, "Equal levels form runs."⟩,
    ⟨``runs_cover, .impl, s, f, "L496-L523", bidi, "Runs cover every code point."⟩,
    ⟨``add_run_empty, .impl, s, f, "L525-L538", [], "Empty runs are dropped."⟩,
    ⟨``reorder_rtl_run, .impl, s, f, "L553-L588", bidi, "A single RTL run stays in place."⟩,
    ⟨``reorder_rtl_pair, .impl, s, f, "L553-L588", bidi, "RTL runs are reversed."⟩,
    ⟨``even_levels_keep_order, .impl, s, f, "L553-L588", bidi, "Without odd levels nothing is reversed (UAX #9 L2, fixed)."⟩,
    ⟨``nested_rtl_in_ltr_reversed, .impl, s, f, "L553-L588", bidi, "Adjacent RTL runs inside LTR are reversed together."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiAlgorithm
