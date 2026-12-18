import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part19.cs — inline-size runs, bidi chunks and text-path fragments

  `TryGetSingleInlineSizeTextPathChild` (both overloads: exactly one renderable `textPath`,
  through `a` and unpositioned `tspan`, only blank character data besides),
  `TryCreateInlineSizeTextPathFragment` guards, `HasNestedTextPathContent` (text-base overload),
  `TryCreateInlineSizeTextOverflowLayout` (wrapping or single line), `TryPrepareInlineSizeSequentialTextRuns`,
  `GetInlineSizeBlockProgression`, `SumInlineSizeTextRunAdvances`, `CreateVisualInlineSizeTextRuns`
  (bidi runs cut at logical run boundaries), `ShouldPlacePlainTextInlineSizeLineRightToLeft`
  (`unicode-bidi: plaintext` follows the first strong character), `NeedsInlineSizeBidiOrdering`
  and `TryCreateSingleLineInlineSizeTextLayout`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineSizeRuns

/-- Content nodes for the single-`textPath` search. -/
inductive N | textPath (renderable : Bool) | container (renderable positioned : Bool) (children : List N)
  | chars (blank : Bool) | otherText

/-- `TryGetSingleInlineSizeTextPathChild` (list overload): count of text paths found, or none. -/
def single : List N → Nat → Option Nat
  | [], found => some found
  | .textPath r :: rest, found => if !r || found ≠ 0 then none else single rest 1
  | .container r p cs :: rest, found =>
    if !r || p then none else match single cs found with
      | some f => single rest f
      | none => none
  | .chars b :: rest, found => if b then single rest found else none
  | .otherText :: _, _ => none

theorem single_rejects_two : single [.textPath true, .textPath true] 0 = none := by simp [single]

theorem single_through_container : single [.chars true, .container true false [.textPath true]] 0 = some 1 := by
  simp [single]

/-- The element overload requires the search to succeed with a text path found. -/
def singleChild (cs : List N) : Bool := single cs 0 == some 1

theorem single_child_text : singleChild [.chars false, .textPath true] = false := by simp [singleChild, single]

/-- `TryCreateInlineSizeTextPathFragment` guards. -/
def fragmentOk (single vertical rtl ownLength stretch marker shape subtract : Bool) : Bool :=
  single && !vertical && !rtl && !ownLength && !stretch && !marker && !shape && !subtract

theorem fragment_rejects_stretch (a b c d f g h : Bool) : fragmentOk a b c d true f g h = false := by simp [fragmentOk]

/-- `HasNestedTextPathContent` (text-base overload): a `textPath` child or a nested one. -/
def nested (cs : List (Bool × Bool)) : Bool := cs.any fun (isPath, nestedBelow) => isPath || nestedBelow

theorem nested_none : nested [(false, false)] = false ∧ nested [(false, true)] = true := ⟨rfl, rfl⟩

/-- `TryCreateInlineSizeTextOverflowLayout`: wrapped when wrapping is allowed. -/
def overflowLayout (usable prepared area wraps : Bool) : Option Bool := if usable && prepared && area then some wraps else none

theorem overflow_layout_unusable (p a w : Bool) : overflowLayout false p a w = none := rfl

/-- `TryPrepareInlineSizeSequentialTextRuns`: every run preparable, one prepared run per run. -/
def prepareRuns (each : List Bool) (preparedCount : Option Nat) : Bool :=
  each.all id && !each.isEmpty && preparedCount == some each.length

theorem prepare_runs_counts (e : List Bool) (n : Nat) (h : prepareRuns e (some n) = true) : n = e.length := by
  simp [prepareRuns] at h; omega

/-- `GetInlineSizeBlockProgression`. -/
def progression (verticalRl : Bool) : Int := if verticalRl then -1 else 1

theorem progression_unit (v : Bool) : progression v = 1 ∨ progression v = -1 := by cases v <;> simp [progression]

/-- `SumInlineSizeTextRunAdvances`. -/
def sumAdvances (as : List Rat) : Rat := as.foldl (· + ·) 0

theorem sum_advances_single (a : Rat) : sumAdvances [a] = a := by simp [sumAdvances]; grind

/-- `CreateVisualInlineSizeTextRuns`: a bidi range is cut at the logical run ends. -/
def cut (ends : List Nat) (s e : Nat) : List (Nat × Nat) :=
  let inner := ends.filter fun x => s < x && x < e
  ((s :: inner).zip (inner ++ [e])).filter fun p => p.1 < p.2

theorem cut_vector : cut [3, 7, 10] 2 9 = [(2, 3), (3, 7), (7, 9)] ∧ cut [3, 7, 10] 4 6 = [(4, 6)] := by decide

theorem cut_chunks_ordered (ends : List Nat) (s e : Nat) : ∀ p ∈ cut ends s e, p.1 < p.2 := by
  intro p hp; simp [cut] at hp; exact hp.2

/-- `ShouldPlacePlainTextInlineSizeLineRightToLeft`: plaintext follows the first strong code point. -/
def plainRtl (vertical plaintext : Bool) (strong : List Int) : Bool :=
  if vertical || !plaintext then false else match strong.find? (· ≠ 0) with | some d => decide (d < 0) | none => false

theorem plain_rtl_first_strong : plainRtl false true [0, -1, 1] = true ∧ plainRtl false true [1, -1] = false ∧
    plainRtl false false [-1] = false := by decide

/-- `NeedsInlineSizeBidiOrdering`. -/
def needsOrdering (empty visual : Bool) (runs : List (Bool × Bool)) : Bool :=
  !empty && (visual || runs.any fun (nonNormal, differs) => nonNormal && differs)

theorem needs_ordering_empty (v : Bool) (rs : List (Bool × Bool)) : needsOrdering true v rs = false := rfl

/-- `TryCreateSingleLineInlineSizeTextLayout`: the single line starts at the anchored start. -/
def singleLineStart (anchor total : Rat) (align : Nat) : Rat :=
  if align = 1 then anchor - total / 2 else if align = 2 then anchor - total else anchor

theorem single_line_end (a t : Rat) : singleLineStart a t 2 + t = a := by simp [singleLineStart]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part19.cs"
  let bidi := ["property.direction", "property.unicode-bidi"]
  [ ⟨``fragment_rejects_stretch, .impl, s, f, "L21-L101", ["attribute.method"], "inline-size text-path fragments do not support method=stretch."⟩,
    ⟨``single_child_text, .impl, s, f, "L103-L107", ["element.textPath"], "Non-blank text beside the textPath prevents the fragment path."⟩,
    ⟨``single_rejects_two, .impl, s, f, "L109-L159", ["element.textPath"], "Two textPath children are rejected."⟩,
    ⟨``nested_none, .impl, s, f, "L177-L191", ["element.textPath"], "Nested textPath content is detected through children."⟩,
    ⟨``overflow_layout_unusable, .impl, s, f, "L203-L262", [], "Unusable overflow layouts are not created."⟩,
    ⟨``prepare_runs_counts, .impl, s, f, "L264-L296", [], "Prepared inline-size runs match the source runs."⟩,
    ⟨``progression_unit, .impl, s, f, "L327-L330", ["property.writing-mode"], "Block progression is ±1."⟩,
    ⟨``sum_advances_single, .impl, s, f, "L338-L347", [], "SumInlineSizeTextRunAdvances adds the run advances."⟩,
    ⟨``cut_vector, .impl, s, f, "L349-L409", bidi, "Visual runs are cut at logical run boundaries."⟩,
    ⟨``plain_rtl_first_strong, .impl, s, f, "L411-L442", bidi, "unicode-bidi: plaintext follows the first strong character."⟩,
    ⟨``needs_ordering_empty, .impl, s, f, "L464-L495", bidi, "Empty lines need no bidi ordering."⟩,
    ⟨``single_line_end, .impl, s, f, "L497-L564", ["property.text-anchor"], "End-anchored single lines end at the anchor."⟩,
    ⟨``single_through_container, .impl, s, f, "L109-L159", ["element.textPath"], "The textPath may sit inside a tspan or a."⟩,
    ⟨``cut_chunks_ordered, .impl, s, f, "L349-L409", bidi, "Visual run chunks are non-empty."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineSizeRuns
