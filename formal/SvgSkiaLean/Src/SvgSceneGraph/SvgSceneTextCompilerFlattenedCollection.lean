import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs / Part43.cs — flattened textLength layout

  The flattened (single-line, multi-style) `textLength` layout: `TryCreateFlattenedTextLengthRuns`
  (pen walk over the adjusted step advances), `CreateFlattenedText`,
  `MeasureFlattenedNaturalAdvances` / `MeasureFlattenedNaturalAdvancesRange` (one advance per code
  point, run shaping with per-code-point fallback), `ApplyDescendantFlattenedTextLengthAdjustments`,
  `ApplyFlattenedTextLengthAdjustment` (glyph scaling reaches the target),
  `TryApplyAncestorTextLengthToNestedChunks` (the extra is split over the eligible chunks),
  the code point collectors `TryCollectFlattenedTextCodepoints*` (text paths and `tref` abort,
  collapsed leading spaces after a space), `InjectCollapsedSiblingSpaces`,
  `ApplyExplicitPositionsToFlattenedRange`, `CountRenderedTextCodepoints` and
  `EndsWithCollapsedSpace`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFlattenedCollection

/-- `TextLengthTolerance`. -/
def tolerance : Rat := 3 / 2

/-- `TryCreateFlattenedTextLengthRuns` pen walk: each placement is followed by its step advance. -/
def pens : Rat → List Rat → List Rat
  | x, [] => [x]
  | x, s :: ss => x :: pens (x + s) ss

theorem pens_last (ss : List Rat) : ∀ x : Rat, (pens x ss).getLast? = some (x + ss.sum) := by
  induction ss with
  | nil => intro x; simp [pens]; grind
  | cons s ss ih =>
    intro x
    simp only [pens, List.getLast?_cons, ih, Option.getD_some, List.sum_cons]
    grind

theorem pens_length (ss : List Rat) : ∀ x : Rat, (pens x ss).length = ss.length + 1 := by
  induction ss with
  | nil => intro x; rfl
  | cons s ss ih => intro x; simp [pens, ih]

/-- `CreateFlattenedText`: concatenation of the code points in `[start, start + count)`. -/
def flatText (cps : List String) (start count : Nat) : String := String.join ((cps.drop start).take count)

theorem flat_text_empty_range (cps : List String) (s : Nat) : flatText cps s 0 = "" := by simp [flatText]

theorem flat_text_past_end (cps : List String) (s c : Nat) (h : cps.length ≤ s) : flatText cps s c = "" := by
  simp [flatText, List.drop_eq_nil_of_le h]

/-- `MeasureFlattenedNaturalAdvancesRange`: the run advances are used when they match the count,
    otherwise every code point is measured on its own. -/
def measureRange (count : Nat) (runAdvances : List Rat) (single : Nat → Rat) : List Rat :=
  if runAdvances.length = count then runAdvances else (List.range count).map single

theorem measure_range_length (c : Nat) (r : List Rat) (f : Nat → Rat) : (measureRange c r f).length = c := by
  unfold measureRange; split <;> simp_all

/-- `MeasureFlattenedNaturalAdvances`: style runs are measured one after the other. -/
def measureAll (runs : List (Nat × List Rat)) (single : Nat → Rat) : List Rat :=
  (runs.map fun (c, r) => measureRange c r single).flatten

theorem measure_all_length (runs : List (Nat × List Rat)) (f : Nat → Rat) :
    (measureAll runs f).length = (runs.map Prod.fst).sum := by
  induction runs with
  | nil => rfl
  | cons r rs ih => simp_all [measureAll, measure_range_length]

/-- `ApplyDescendantFlattenedTextLengthAdjustments`: which style runs are adjusted. -/
def descendantAdjusts (isRoot hasOwn : Bool) (length : Option Rat) : Bool :=
  !isRoot && hasOwn && match length with | some l => decide (0 < l) | none => false

theorem descendant_root_skipped (h : Bool) (l : Option Rat) : descendantAdjusts true h l = false := rfl

/-- `ApplyFlattenedTextLengthAdjustment` (glyph scaling): all steps but the last and the last
    glyph are scaled by `target / natural`. -/
def scaleRange (steps : List Rat) (last g : Rat) : Rat := (steps.map (· * g)).sum + last * g

theorem scale_range_eq (steps : List Rat) (last g : Rat) : scaleRange steps last g = (steps.sum + last) * g := by
  unfold scaleRange
  induction steps with
  | nil => simp; grind
  | cons s ss ih => simp only [List.map_cons, List.sum_cons] at ih ⊢; grind

theorem glyph_scale_hits_target (steps : List Rat) (last target : Rat) (h : steps.sum + last ≠ 0) :
    scaleRange steps last (target / (steps.sum + last)) = target := by
  rw [scale_range_eq]; grind

/-- The adjustment is skipped within the tolerance. -/
def needsAdjust (count : Nat) (natural target : Rat) : Bool :=
  count > 0 && decide (0 < target) && decide (tolerance < natural) && decide (tolerance < max (natural - target) (target - natural))

theorem needs_adjust_equal (c : Nat) (n : Rat) : needsAdjust c n n = false := by
  simp [needsAdjust, tolerance]; intros; grind

/-- `TryApplyAncestorTextLengthToNestedChunks`: the missing length is shared by the eligible chunks. -/
def chunkExtra (natural target : Rat) (k : Nat) : Rat := (target - natural) / k

theorem chunk_extra_total (n t : Rat) (k : Nat) (h : 0 < k) : n + k * chunkExtra n t k = t := by
  unfold chunkExtra
  have : (k : Rat) ≠ 0 := by exact_mod_cast (Nat.pos_iff_ne_zero.mp h)
  grind

/-- A chunk is eligible when it has several code points, starts inside and belongs to a descendant
    with its own `textLength`. -/
def chunkEligible (count start total : Nat) (isRoot hasOwn : Bool) : Bool :=
  decide (1 < count) && decide (start < total) && !isRoot && hasOwn

theorem chunk_single_ineligible (s t : Nat) (r h : Bool) : chunkEligible 1 s t r h = false := by
  simp [chunkEligible]

/-- Content kinds seen by the flattened collector. -/
inductive Node where
  | text (chars : List Char)
  | textPath
  | tref
  deriving DecidableEq

/-- `TryCollectFlattenedTextCodepoints` (node walk): text paths and `tref` abort the flattening. -/
def collect : List Node → Option (List Char)
  | [] => some []
  | .text cs :: ns => (collect ns).map (cs ++ ·)
  | .textPath :: _ => none
  | .tref :: _ => none

theorem collect_rejects_text_path (ns : List Node) (h : Node.textPath ∈ ns) : collect ns = none := by
  induction ns with
  | nil => simp at h
  | cons n ns ih =>
    cases n with
    | text cs => simp only [List.mem_cons, reduceCtorEq, false_or] at h; simp [collect, ih h]
    | textPath => rfl
    | tref => rfl

/-- `TryCollectFlattenedTextCodepoints*` wrappers: success needs at least one code point. -/
def wrapperOk (collected : Option (List Char)) : Bool := match collected with | some cs => !cs.isEmpty | none => false

theorem wrapper_empty : wrapperOk (some []) = false ∧ wrapperOk none = false := ⟨rfl, rfl⟩

theorem wrapper_rotations_ok (c : Char) (cs : List Char) : wrapperOk (some (c :: cs)) = true := rfl

/-- Leading spaces are dropped after a collapsed space. -/
def afterSpace (prev collapse : Bool) (t : List Char) : List Char :=
  if prev && collapse then t.dropWhile (· == ' ') else t

theorem after_space_no_leading (t : List Char) : (afterSpace true true t).head? ≠ some ' ' := by
  unfold afterSpace
  simp only [Bool.and_self, ite_true]
  induction t with
  | nil => simp
  | cons c cs ih =>
    by_cases hc : c = ' '
    · simp [hc, ih]
    · simp [hc]

/-- `InjectCollapsedSiblingSpaces`: whitespace between rendered siblings becomes one space. -/
inductive Inject where
  | child (count : Nat)
  | space
  deriving DecidableEq

def inject : List Inject → List Char → List Char
  | [], cs => cs
  | .child n :: ns, cs => cs.take n ++ inject ns (cs.drop n)
  | .space :: ns, cs => ' ' :: inject ns cs

def spaces (ns : List Inject) : Nat := (ns.filter (· == .space)).length

theorem inject_length (ns : List Inject) : ∀ cs : List Char, (inject ns cs).length = cs.length + spaces ns := by
  induction ns with
  | nil => intro cs; simp [inject, spaces]
  | cons n ns ih =>
    intro cs
    cases n with
    | child k => simp only [inject, List.length_append, ih, spaces, List.length_take, List.length_drop] at *; simp; omega
    | space => simp only [inject, List.length_cons, ih, spaces] at *; simp; omega

/-- `ApplyExplicitPositionsToFlattenedRange`: the i-th value goes to the i-th code point of the range. -/
def setFrom : List Rat → List (Option Rat) → List (Option Rat)
  | x :: xs, _ :: cs => some x :: setFrom xs cs
  | [], cs => cs
  | _ :: _, [] => []

def applyPositions (xs : List Rat) (cps : List (Option Rat)) (start count : Nat) : List (Option Rat) :=
  cps.take start ++ setFrom (xs.take count) (cps.drop start)

theorem set_from_length : ∀ (xs : List Rat) (cs : List (Option Rat)), (setFrom xs cs).length = cs.length
  | x :: xs, _ :: cs => by simp [setFrom, set_from_length xs cs]
  | [], _ => rfl
  | _ :: _, [] => rfl

theorem set_from_nil (xs : List Rat) : setFrom xs [] = [] := by cases xs <;> rfl

theorem apply_positions_length (xs : List Rat) (cps : List (Option Rat)) (s c : Nat) :
    (applyPositions xs cps s c).length = cps.length := by
  simp [applyPositions, set_from_length]; omega

theorem apply_positions_prefix (xs : List Rat) (cps : List (Option Rat)) (s c : Nat) :
    (applyPositions xs cps s c).take s = cps.take s := by
  unfold applyPositions
  rw [List.take_append]
  by_cases h : s ≤ cps.length
  · simp [Nat.min_eq_left h, List.take_take]
  · have hd : cps.drop s = [] := List.drop_eq_nil_of_le (by omega)
    rw [hd, set_from_nil]; simp [List.take_take]

theorem apply_positions_zero (xs : List Rat) (cps : List (Option Rat)) (s : Nat) :
    applyPositions xs cps s 0 = cps := by simp [applyPositions, setFrom]

/-- `CountRenderedTextCodepoints`: rendered text nodes are counted after trimming; text paths reset
    the whitespace state and count nothing. -/
inductive Count where
  | text (chars : List Char)
  | textPath

def countRendered : Bool → List Count → Nat
  | _, [] => 0
  | trim, .text cs :: ns =>
    let t := if trim then cs.dropWhile (· == ' ') else cs
    t.length + countRendered (trim && t.isEmpty) ns
  | _, .textPath :: ns => countRendered false ns

def chars : List Count → Nat
  | [] => 0
  | .text cs :: ns => cs.length + chars ns
  | .textPath :: ns => chars ns

theorem dw_length_le (p : Char → Bool) : ∀ l : List Char, (l.dropWhile p).length ≤ l.length
  | [] => by simp
  | a :: as => by
    by_cases h : p a
    · simp only [List.dropWhile_cons, h, ite_true, List.length_cons]; have := dw_length_le p as; omega
    · simp [h]

theorem count_rendered_le (ns : List Count) : ∀ trim : Bool, countRendered trim ns ≤ chars ns := by
  induction ns with
  | nil => intro; simp [countRendered, chars]
  | cons n ns ih =>
    intro trim
    cases n with
    | text cs =>
      simp only [countRendered, chars]
      have h1 := ih (trim && (if trim then cs.dropWhile (· == ' ') else cs).isEmpty)
      have h2 : (if trim then cs.dropWhile (· == ' ') else cs).length ≤ cs.length := by
        split
        · exact dw_length_le _ cs
        · exact Nat.le_refl _
      omega
    | textPath => simp only [countRendered, chars]; exact ih false

/-- `EndsWithCollapsedSpace`: the last non-empty prepared text decides. -/
def endsSpace (isTextBase : Bool) (texts : List (List Char)) : Bool :=
  isTextBase && match texts.reverse.find? (· ≠ []) with
    | some s => s.getLast? == some ' '
    | none => false

theorem ends_space_not_text (ts : List (List Char)) : endsSpace false ts = false := rfl

theorem ends_space_last (ts : List (List Char)) (s : List Char) (h : s ≠ []) :
    endsSpace true (ts ++ [s]) = (s.getLast? == some ' ') := by
  simp [endsSpace, h]

theorem ends_space_trailing_empty (ts : List (List Char)) : endsSpace true (ts ++ [[]]) = endsSpace true ts := by
  simp [endsSpace]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f2 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part42.cs"
  let f3 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part43.cs"
  let tl := ["attribute.textLength"]
  [ ⟨``pens_last, .impl, s, f2, "L21-L176", tl, "The flattened pen ends at the anchor plus all step advances."⟩,
    ⟨``pens_length, .impl, s, f2, "L21-L176", tl, "One flattened placement per code point."⟩,
    ⟨``flat_text_empty_range, .impl, s, f2, "L245-L290", [], "Empty ranges give empty flattened text."⟩,
    ⟨``flat_text_past_end, .impl, s, f2, "L245-L290", [], "Ranges past the end give empty flattened text."⟩,
    ⟨``measure_all_length, .impl, s, f2, "L292-L320", [], "One natural advance per flattened code point."⟩,
    ⟨``measure_range_length, .impl, s, f2, "L322-L355", [], "Range measurement fills every code point."⟩,
    ⟨``descendant_root_skipped, .impl, s, f2, "L391-L428", tl, "The root's own textLength is not applied as a descendant."⟩,
    ⟨``glyph_scale_hits_target, .impl, s, f2, "L430-L537", tl ++ ["attribute.lengthAdjust"], "Glyph scaling makes the range reach textLength."⟩,
    ⟨``needs_adjust_equal, .impl, s, f2, "L430-L537", tl, "Matching lengths are not adjusted."⟩,
    ⟨``chunk_extra_total, .impl, s, f2, "L587-L668", tl, "Nested chunks share the missing length."⟩,
    ⟨``chunk_single_ineligible, .impl, s, f2, "L587-L668", tl, "Single code point chunks are not stretched."⟩,
    ⟨``wrapper_rotations_ok, .impl, s, f3, "L113-L141", ["attribute.rotate"], "Collected rotated text succeeds when non-empty."⟩,
    ⟨``wrapper_empty, .impl, s, f3, "L143-L168", [], "Flattening needs a code point."⟩,
    ⟨``collect_rejects_text_path, .impl, s, f3, "L170-L308", ["element.textPath"], "Text paths are not flattened."⟩,
    ⟨``after_space_no_leading, .impl, s, f3, "L170-L308", ["text.WhiteSpace"], "Collapsed text does not start with a space after a space."⟩,
    ⟨``inject_length, .impl, s, f3, "L310-L364", ["text.WhiteSpace"], "Each injected sibling space adds one code point."⟩,
    ⟨``apply_positions_length, .impl, s, f3, "L372-L416", ["attribute.x"], "Explicit positions keep the code point count."⟩,
    ⟨``apply_positions_prefix, .impl, s, f3, "L372-L416", ["attribute.x"], "Code points before the range are untouched."⟩,
    ⟨``apply_positions_zero, .impl, s, f3, "L372-L416", ["attribute.x"], "Empty ranges get no positions."⟩,
    ⟨``count_rendered_le, .impl, s, f3, "L426-L523", ["text.WhiteSpace"], "Rendered code points never exceed the raw characters."⟩,
    ⟨``ends_space_last, .impl, s, f3, "L525-L564", ["text.WhiteSpace"], "The last non-empty text decides the trailing space."⟩,
    ⟨``ends_space_not_text, .impl, s, f3, "L525-L564", [], "Non-text elements never end with a collapsed space."⟩,
    ⟨``ends_space_trailing_empty, .impl, s, f3, "L525-L564", [], "Empty trailing text is skipped."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFlattenedCollection
