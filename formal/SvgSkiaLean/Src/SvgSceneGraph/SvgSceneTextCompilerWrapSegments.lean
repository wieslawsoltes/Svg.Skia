import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part21.cs — inline-size wrap segments

  The two `CreateInlineSizeWrapSegments` builders (over prepared runs and over flattened code
  points) with their local `FlushSegment`, `AppendPiece` and `AppendCodepoint`, and
  `CreateWrappedInlineSizeLogicalLines` with its fragment converters `ToSharedFragments` /
  `ToInlineFragments`. The builder is modelled as a fold over code point events: segments are
  flushed when the whitespace kind changes, at break opportunities and at forced line breaks;
  no advance is lost and every newline produces one forced-break segment.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrapSegments

/-- A segment: advance, whitespace, forced line break. -/
abbrev Seg := Rat × Bool × Bool

/-- Code point events seen by the builder. -/
inductive Ev where
  | newline
  | invisible
  | cp (advance : Rat) (whitespace breakAfter : Bool)

def total (segs : List Seg) : Rat := (segs.map (·.1)).sum

def forced (segs : List Seg) : Nat := (segs.filter (·.2.2)).length

def curAdv : Option (Rat × Bool) → Rat
  | some (a, _) => a
  | none => 0

/-- `FlushSegment`: emit the pending segment, if any. -/
def flush (segs : List Seg) : Option (Rat × Bool) → List Seg
  | some (a, w) => segs ++ [(a, w, false)]
  | none => segs

/-- `AppendCodepoint` / `AppendPiece`: a change of whitespace kind flushes first. -/
def merge (segs : List Seg) (cur : Option (Rat × Bool)) (a : Rat) (w : Bool) : List Seg × (Rat × Bool) :=
  match cur with
  | some (c, cw) => if cw == w then (segs, (c + a, w)) else (flush segs cur, (a, w))
  | none => (segs, (a, w))

def build : List Ev → List Seg → Option (Rat × Bool) → List Seg
  | [], segs, cur => flush segs cur
  | .newline :: es, segs, cur => build es (flush segs cur ++ [(0, true, true)]) none
  | .invisible :: es, segs, cur => build es (flush segs cur) none
  | .cp a w brk :: es, segs, cur =>
    let m := merge segs cur a w
    if brk then build es (flush m.1 (some m.2)) none else build es m.1 (some m.2)

def evSum : List Ev → Rat
  | [] => 0
  | .cp a _ _ :: es => a + evSum es
  | _ :: es => evSum es

def newlines : List Ev → Nat
  | [] => 0
  | .newline :: es => 1 + newlines es
  | _ :: es => newlines es

theorem flush_total (segs : List Seg) (cur : Option (Rat × Bool)) : total (flush segs cur) = total segs + curAdv cur := by
  cases cur with
  | none => simp [flush, curAdv]; grind
  | some p => simp [flush, curAdv, total]; grind

theorem flush_forced (segs : List Seg) (cur : Option (Rat × Bool)) : forced (flush segs cur) = forced segs := by
  cases cur with
  | none => rfl
  | some p => simp [flush, forced]

theorem cur_adv_none : curAdv none = 0 := rfl

theorem total_break (segs : List Seg) : total (segs ++ [(0, true, true)]) = total segs := by simp [total]; grind

theorem flush_empty (segs : List Seg) : flush segs none = segs := rfl

theorem merge_total (segs : List Seg) (cur : Option (Rat × Bool)) (a : Rat) (w : Bool) :
    total (merge segs cur a w).1 + (merge segs cur a w).2.1 = total segs + curAdv cur + a := by
  unfold merge
  cases cur with
  | none => simp [curAdv]; grind
  | some p =>
    obtain ⟨c, cw⟩ := p
    simp only
    split
    · simp [curAdv]; grind
    · simp only [flush_total, curAdv]

theorem merge_forced (segs : List Seg) (cur : Option (Rat × Bool)) (a : Rat) (w : Bool) :
    forced (merge segs cur a w).1 = forced segs := by
  unfold merge
  cases cur with
  | none => rfl
  | some p =>
    obtain ⟨c, cw⟩ := p
    simp only
    split
    · rfl
    · simp only [flush_forced]

/-- No advance is lost by the code point builder. -/
theorem build_total (es : List Ev) : ∀ (segs : List Seg) (cur : Option (Rat × Bool)),
    total (build es segs cur) = total segs + curAdv cur + evSum es := by
  induction es with
  | nil => intro segs cur; simp [build, flush_total, evSum]; grind
  | cons e es ih =>
    intro segs cur
    cases e with
    | newline =>
      simp only [build, ih, evSum, cur_adv_none, total_break, flush_total]; grind
    | invisible => simp only [build, ih, flush_total, evSum, cur_adv_none]; grind
    | cp a w brk =>
      have hm := merge_total segs cur a w
      cases brk with
      | true => simp only [build, ite_true, ih, flush_total, cur_adv_none, evSum]; simp only [curAdv] at hm ⊢; grind
      | false => simp only [build, Bool.false_eq_true, ite_false, ih, evSum]; simp only [curAdv] at hm ⊢; grind

/-- Every newline produces exactly one forced-break segment. -/
theorem build_forced (es : List Ev) : ∀ (segs : List Seg) (cur : Option (Rat × Bool)),
    forced (build es segs cur) = forced segs + newlines es := by
  induction es with
  | nil => intro segs cur; simp [build, flush_forced, newlines]
  | cons e es ih =>
    intro segs cur
    cases e with
    | newline =>
      simp only [build, ih, newlines]
      have := flush_forced segs cur
      simp [forced] at this ⊢
      omega
    | invisible => simp only [build, ih, flush_forced, newlines]
    | cp a w brk =>
      have hm := merge_forced segs cur a w
      cases brk with
      | true => simp only [build, ite_true, ih, flush_forced, newlines]; omega
      | false => simp only [build, Bool.false_eq_true, ite_false, ih, newlines]; omega

/-- `AppendPiece`: empty pieces are ignored. -/
def appendPiece (segs : List Seg) (cur : Option (Rat × Bool)) (text : String) (a : Rat) (w : Bool) :
    List Seg × Option (Rat × Bool) :=
  if text.isEmpty then (segs, cur) else let m := merge segs cur a w; (m.1, some m.2)

theorem append_piece_empty (segs : List Seg) (cur : Option (Rat × Bool)) (a : Rat) (w : Bool) :
    appendPiece segs cur "" a w = (segs, cur) := rfl

/-- Runs and fragments crossing into and back from the shared engine. -/
abbrev Run := Nat × String × Rat × Nat

def toShared (r : Run) : Run := (r.1, r.2.1, r.2.2.1, r.2.2.2)

def toInline (r : Run) : Run := (r.1, r.2.1, r.2.2.1, r.2.2.2)

theorem run_round_trip (rs : List Run) : (rs.map toShared).map toInline = rs := by
  induction rs with
  | nil => rfl
  | cons r rs ih => simp only [List.map_cons, ih]; rfl

/-- `ToSharedFragments` / `ToInlineFragments`: missing or empty fragment arrays become empty. -/
def convertFragments (fs : Option (List (Rat × Rat))) : List (Rat × Rat) :=
  match fs with
  | some l => l.map fun (a, b) => (a, b)
  | none => []

theorem shared_fragments_none : convertFragments none = [] := rfl

theorem inline_fragments_length (l : List (Rat × Rat)) : (convertFragments (some l)).length = l.length := by
  simp [convertFragments]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part21.cs"
  let ws := ["text.WhiteSpace"]
  [ ⟨``build_total, .impl, s, f, "L397-L494", [], "Wrap segments keep every code point advance."⟩,
    ⟨``build_forced, .impl, s, f, "L240-L395", ws, "Each newline gives one forced line break segment."⟩,
    ⟨``flush_total, .impl, s, f, "L250-L261", [], "Flushing keeps the pending advance."⟩,
    ⟨``flush_empty, .impl, s, f, "L405-L416", [], "Flushing without a pending segment adds nothing."⟩,
    ⟨``flush_forced, .impl, s, f, "L405-L416", [], "Flushed segments are not forced breaks."⟩,
    ⟨``append_piece_empty, .impl, s, f, "L269-L285", [], "Empty pieces are not appended."⟩,
    ⟨``merge_total, .impl, s, f, "L424-L436", ws, "Appending a code point adds its advance."⟩,
    ⟨``merge_forced, .impl, s, f, "L424-L436", ws, "Appending a code point adds no forced break."⟩,
    ⟨``run_round_trip, .impl, s, f, "L496-L589", [], "Runs round-trip through the shared layout engine."⟩,
    ⟨``shared_fragments_none, .impl, s, f, "L558-L572", [], "Missing fragments convert to none."⟩,
    ⟨``inline_fragments_length, .impl, s, f, "L574-L588", [], "Fragment conversion keeps every fragment."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerWrapSegments
