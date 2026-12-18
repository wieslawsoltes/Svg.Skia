import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationParser.cs — event, accessKey and wallclock timing

  Models of `TryMapEventName`, `TryParseRepeatEventName`, `TryReadFunctionArgument`,
  `FindEventTimingSignIndex`, `TryParseEventTimingSpec`, `TryParseAccessKeyTimingSpec` and
  `TryParseWallclockTimingSpec` (SMIL begin/end values `id.event[±offset]`, `repeat(n)`,
  `accessKey(c)`, `wallclock(...)`). Names are compared after ASCII lower-casing.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserEvents

inductive EventType | click | press | release | move | enter | leave | wheel | began | ended | repeat
  deriving DecidableEq, Repr

/-- `TryMapEventName` on the lower-cased name (`repeat(n)` handled by `repeatIteration`). -/
def mapEvent : String → Option EventType
  | "click" => some .click | "mousedown" => some .press | "mouseup" => some .release
  | "mousemove" => some .move | "mouseover" => some .enter | "mouseout" => some .leave
  | "mousescroll" => some .wheel | "begin" => some .began | "end" => some .ended
  | "repeat" => some .repeat | _ => none

def known : List String :=
  ["click", "mousedown", "mouseup", "mousemove", "mouseover", "mouseout", "mousescroll", "begin", "end", "repeat"]

/-- The mapping is injective on the recognised DOM/SMIL event names. -/
theorem map_event_injective : ∀ a ∈ known, ∀ b ∈ known, mapEvent a = mapEvent b → a = b := by decide

/-- Every recognised name maps to an event type; others are rejected. -/
theorem map_event_total_on_known : ∀ a ∈ known, (mapEvent a).isSome = true := by decide

theorem unknown_event_rejected : mapEvent "focusin" = none ∧ mapEvent "keydown" = none := by decide

/-- `TryParseRepeatEventName` on a parsed ordinal: `repeat(n)` needs `n > 0`. -/
def repeatIteration (ordinal : Option Int) : Option Nat :=
  match ordinal with | some n => if 0 < n then some n.toNat else none | none => none

theorem repeat_iteration_positive (o : Option Int) (k : Nat) (h : repeatIteration o = some k) : 0 < k := by
  cases o with
  | none => simp [repeatIteration] at h
  | some n => by_cases hn : 0 < n <;> simp [repeatIteration, hn] at h; omega

/-- `TryReadFunctionArgument`: `name(arg)` (name compared case-insensitively by the caller). -/
def readArgument (name text : List Char) : Option (List Char) :=
  if text.length ≤ name.length + 1 then none
  else if text.take name.length = name ∧ text[name.length]? = some '(' ∧ text.getLast? = some ')'
    then some ((text.drop (name.length + 1)).dropLast) else none

/-- Every `name(arg)` text is accepted with exactly `arg` (callers then reject an empty one). -/
theorem read_argument_complete (name arg : List Char) :
    readArgument name (name ++ '(' :: arg ++ [')']) = some arg := by
  unfold readArgument
  have h1 : ¬ (name ++ '(' :: arg ++ [')']).length ≤ name.length + 1 := by simp
  simp only [h1, ite_false]
  have h2 : (name ++ '(' :: arg ++ [')']).take name.length = name := by simp
  have h3 : (name ++ '(' :: arg ++ [')'])[name.length]? = some '(' := by simp
  have h4 : (name ++ '(' :: arg ++ [')']).getLast? = some ')' := by
    rw [show name ++ '(' :: arg ++ [')'] = (name ++ '(' :: arg) ++ [')'] by simp, List.getLast?_append]
    simp
  simp only [h2, h3, h4, and_self, ite_true]
  have h5 : (name ++ '(' :: arg ++ [')']).drop (name.length + 1) = arg ++ [')'] := by simp
  rw [h5]; simp

theorem read_argument_vectors :
    readArgument "accessKey".toList "accessKey(a)".toList = some ['a'] ∧
    readArgument "wallclock".toList "wallclock()".toList = some [] ∧
    readArgument "accessKey".toList "accessKey(a".toList = none := by decide

/-- `FindEventTimingSignIndex`: the last index `i > 0` holding `+`/`-` whose suffix is a clock value
    (`isClock` abstracts `TryParseClockValue` on the trimmed suffix). -/
def findSign (isClock : List Char → Bool) (l : List Char) : Option Nat :=
  ((List.range l.length).reverse.filter (fun i =>
    decide (0 < i) && (l[i]? == some '+' || l[i]? == some '-') && isClock (l.drop (i + 1)))).head?

theorem find_sign_spec (isClock : List Char → Bool) (l : List Char) (i : Nat) (h : findSign isClock l = some i) :
    0 < i ∧ (l[i]? = some '+' ∨ l[i]? = some '-') ∧ isClock (l.drop (i + 1)) = true := by
  unfold findSign at h
  have hm := List.mem_of_mem_head? h
  simp only [List.mem_filter, Bool.and_eq_true, decide_eq_true_eq, Bool.or_eq_true, beq_iff_eq] at hm
  exact ⟨hm.2.1.1, hm.2.1.2, hm.2.2⟩

/-- A signed offset: `id.event-<t>` denotes `-<t>`. -/
def applySign (minus : Bool) (t : Rat) : Rat := if minus then -t else t

theorem offset_sign (t : Rat) : applySign true t = -applySign false t := by simp [applySign]

/-- `TryParseAccessKeyTimingSpec` quote stripping: `'k'` and `"k"` denote `k`. -/
def stripQuotes (a : List Char) : List Char :=
  if 2 ≤ a.length ∧ ((a.head? = some '\'' ∧ a.getLast? = some '\'') ∨ (a.head? = some '"' ∧ a.getLast? = some '"'))
    then (a.drop 1).dropLast else a

theorem strip_quotes_vectors :
    stripQuotes "'a'".toList = ['a'] ∧ stripQuotes "\"a\"".toList = ['a'] ∧ stripQuotes ['a'] = ['a'] := by decide

theorem strip_quotes_unquoted (a : List Char) (h : ∀ x, a.head? = some x → x ≠ '\'' ∧ x ≠ '"') : stripQuotes a = a := by
  unfold stripQuotes
  split
  · rename_i hc
    obtain ⟨_, hq⟩ := hc
    rcases hq with ⟨hh, _⟩ | ⟨hh, _⟩
    · exact absurd rfl (h _ hh).1
    · exact absurd rfl (h _ hh).2
  · rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationParser"
  let f := "src/Svg.Animation/Animation/SvgAnimationParser.cs"
  [ ⟨``map_event_injective, .impl, s, f, "L607-L673", ["animate.TimingAttributes", "interact.SVGEvents"],
      "TryMapEventName maps the recognised event names injectively."⟩,
    ⟨``map_event_total_on_known, .impl, s, f, "L607-L673", ["animate.TimingAttributes"],
      "Every recognised event name maps to an event type."⟩,
    ⟨``repeat_iteration_positive, .impl, s, f, "L675-L701", ["animate.TimingAttributes"],
      "repeat(n) is accepted only for positive n."⟩,
    ⟨``read_argument_complete, .impl, s, f, "L703-L717", [],
      "TryReadFunctionArgument accepts every name(argument) text with exactly that argument."⟩,
    ⟨``find_sign_spec, .impl, s, f, "L755-L774", ["animate.TimingAttributes"],
      "FindEventTimingSignIndex returns a sign at index > 0 followed by a clock value."⟩,
    ⟨``offset_sign, .impl, s, f, "L179-L247", ["animate.TimingAttributes"],
      "Event timing offsets: a minus sign negates the clock value."⟩,
    ⟨``strip_quotes_unquoted, .impl, s, f, "L249-L300", ["animate.TimingAttributes"],
      "accessKey arguments are unquoted when quoted, kept otherwise."⟩,
    ⟨``read_argument_vectors, .impl, s, f, "L302-L318", ["animate.TimingAttributes"],
      "wallclock()/accessKey() function syntax vectors."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserEvents
