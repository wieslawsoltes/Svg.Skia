import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.9 Attributes that define animation values over time: validity rules

  * `keyTimes` (when specified, and `calcMode` is not `paced`) must have exactly as many entries
    as `values` (two for from/to/by animation), be non-decreasing, lie in `[0, 1]`, start at 0,
    and for `linear`/`spline` end at 1; otherwise the document fragment is in error.
  * `keySplines` must have one fewer control-point set than `keyTimes`, each coordinate in
    `[0, 1]`; otherwise the document fragment is in error.
  * Every animation value must be a legal value of the target attribute, as defined by the
    grammar of the attribute's (namespace, local name); otherwise the fragment is in error.
-/

namespace SvgSkiaLean.Spec.Animate.ValueAttributes

inductive CalcMode | discrete | linear | paced | spline
  deriving DecidableEq, Repr

/-- How the animation values were supplied. -/
inductive ValueSource
  /-- a `values` list with `n` entries -/
  | values (n : Nat)
  /-- from/to, from/by, by or to animation -/
  | fromTo
  deriving DecidableEq, Repr

def ValueSource.count : ValueSource → Nat
  | .values n => n
  | .fromTo => 2

/-- Document fragment status after validating an animation element. -/
inductive Outcome | ok | inError
  deriving DecidableEq, Repr

def nondecreasing : List Rat → Bool
  | a :: b :: rest => decide (a ≤ b) && nondecreasing (b :: rest)
  | _ => true

def inUnit (x : Rat) : Bool := decide (0 ≤ x ∧ x ≤ 1)

/-- Constraints shared by every non-paced `calcMode`. -/
def baseValid (src : ValueSource) (kt : List Rat) : Bool :=
  kt.length == src.count && nondecreasing kt && kt.all inUnit && kt.head? == some 0

def keyTimesValid (mode : CalcMode) (src : ValueSource) (kt : List Rat) : Bool :=
  match mode with
  | .paced => true
  | .discrete => baseValid src kt
  | .linear | .spline => baseValid src kt && kt.getLast? == some 1

/-- Error processing for a specified `keyTimes`. -/
def checkKeyTimes (mode : CalcMode) (src : ValueSource) (kt : List Rat) : Outcome :=
  if keyTimesValid mode src kt then .ok else .inError

theorem base_of_valid (mode : CalcMode) (src : ValueSource) (kt : List Rat) (hm : mode ≠ .paced)
    (h : keyTimesValid mode src kt = true) : baseValid src kt = true := by
  cases mode <;> simp_all [keyTimesValid]

theorem key_times_count (mode : CalcMode) (src : ValueSource) (kt : List Rat) (hm : mode ≠ .paced)
    (h : keyTimesValid mode src kt = true) :
    (∀ n, src = .values n → kt.length = n) ∧ (src = .fromTo → kt.length = 2) := by
  have hb := base_of_valid mode src kt hm h
  simp only [baseValid, Bool.and_eq_true, beq_iff_eq] at hb
  refine ⟨fun n hn => ?_, fun hn => ?_⟩ <;> subst hn <;> simpa [ValueSource.count] using hb.1.1.1

theorem nondecreasing_spec : ∀ (l : List Rat), nondecreasing l = true →
    ∀ i (h : i + 1 < l.length), l[i] ≤ l[i + 1]
  | [], _, _, h => by simp at h
  | [_], _, _, h => by simp at h
  | a :: b :: rest, hl, i, h => by
    simp only [nondecreasing, Bool.and_eq_true, decide_eq_true_eq] at hl
    cases i with
    | zero => simpa using hl.1
    | succ j =>
      have := nondecreasing_spec (b :: rest) hl.2 j (by simp at h ⊢; omega)
      simpa using this

theorem key_times_ordered (mode : CalcMode) (src : ValueSource) (kt : List Rat)
    (hm : mode ≠ .paced) (h : keyTimesValid mode src kt = true) :
    (∀ i (hi : i + 1 < kt.length), kt[i] ≤ kt[i + 1]) ∧ ∀ x ∈ kt, 0 ≤ x ∧ x ≤ 1 := by
  have hb := base_of_valid mode src kt hm h
  simp only [baseValid, Bool.and_eq_true, List.all_eq_true, inUnit, decide_eq_true_eq] at hb
  exact ⟨nondecreasing_spec kt hb.1.1.2, hb.1.2⟩

theorem key_times_endpoints (src : ValueSource) (kt : List Rat) :
    (keyTimesValid .linear src kt = true → kt.head? = some 0 ∧ kt.getLast? = some 1) ∧
    (keyTimesValid .spline src kt = true → kt.head? = some 0 ∧ kt.getLast? = some 1) ∧
    (keyTimesValid .discrete src kt = true → kt.head? = some 0) := by
  simp only [keyTimesValid, baseValid, Bool.and_eq_true, beq_iff_eq]
  exact ⟨fun h => ⟨h.1.2, h.2⟩, fun h => ⟨h.1.2, h.2⟩, fun h => h.2⟩

theorem key_times_error (mode : CalcMode) (src : ValueSource) (kt : List Rat) :
    (checkKeyTimes mode src kt = .inError ↔ keyTimesValid mode src kt = false) ∧
    checkKeyTimes .linear (.values 3) [0, 1] = .inError ∧
    checkKeyTimes .linear (.values 2) [0, 3 / 2] = .inError ∧
    checkKeyTimes .discrete (.values 3) [0, 1 / 2, 1 / 4] = .inError ∧
    checkKeyTimes .linear (.values 3) [0, 1 / 2, 1] = .ok := by
  refine ⟨?_, by decide +kernel⟩
  unfold checkKeyTimes
  cases keyTimesValid mode src kt <;> simp

/-- One `keySplines` control-point set `x1 y1 x2 y2`. -/
abbrev Spline := Rat × Rat × Rat × Rat

def splineValid (s : Spline) : Bool := inUnit s.1 && inUnit s.2.1 && inUnit s.2.2.1 && inUnit s.2.2.2

def keySplinesValid (kt : List Rat) (ks : List Spline) : Bool :=
  ks.length + 1 == kt.length && ks.all splineValid

def checkKeySplines (kt : List Rat) (ks : List Spline) : Outcome :=
  if keySplinesValid kt ks then .ok else .inError

theorem key_splines_rules (kt : List Rat) (ks : List Spline) (h : keySplinesValid kt ks = true) :
    ks.length = kt.length - 1 ∧ 0 < kt.length ∧
    ∀ s ∈ ks, (0 ≤ s.1 ∧ s.1 ≤ 1) ∧ (0 ≤ s.2.1 ∧ s.2.1 ≤ 1) ∧
      (0 ≤ s.2.2.1 ∧ s.2.2.1 ≤ 1) ∧ (0 ≤ s.2.2.2 ∧ s.2.2.2 ≤ 1) := by
  simp only [keySplinesValid, Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at h
  refine ⟨by omega, by omega, fun s hs => ?_⟩
  have := h.2 s hs
  simp only [splineValid, inUnit, Bool.and_eq_true, decide_eq_true_eq] at this
  exact ⟨this.1.1.1, this.1.1.2, this.1.2, this.2⟩

theorem key_splines_error (kt : List Rat) (ks : List Spline) :
    (checkKeySplines kt ks = .inError ↔ keySplinesValid kt ks = false) ∧
    checkKeySplines [0, 1] [(0, 0, 1, 1), (0, 0, 1, 1)] = .inError ∧
    checkKeySplines [0, 1] [(0, 0, 2, 1)] = .inError ∧
    checkKeySplines [0, 1] [(1 / 2, 0, 1 / 2, 1)] = .ok := by
  refine ⟨?_, by decide +kernel⟩
  unfold checkKeySplines
  cases keySplinesValid kt ks <;> simp

/-- Expanded attribute name: (namespace IRI, local name). -/
abbrev AttrKey := String × String

/-- Attribute grammars: which strings are legal values of each expanded attribute name. -/
abbrev Grammar := AttrKey → String → Bool

def checkValues (g : Grammar) (attr : AttrKey) (vs : List String) : Outcome :=
  if vs.all (g attr) then .ok else .inError

theorem values_must_be_legal (g : Grammar) (attr : AttrKey) (vs : List String) :
    (checkValues g attr vs = .ok → ∀ v ∈ vs, g attr v = true) ∧
    ((∃ v ∈ vs, g attr v = false) → checkValues g attr vs = .inError) := by
  unfold checkValues
  constructor
  · intro h
    by_cases hv : vs.all (g attr) = true
    · simpa using hv
    · simp [hv] at h
  · rintro ⟨v, hv, hf⟩
    have : vs.all (g attr) = false := by
      rw [Bool.eq_false_iff]; intro ha; simp at ha; simp [ha v hv] at hf
    simp [this]

/-- The grammar is chosen by namespace: the same local name may be legal in one namespace only. -/
def demoGrammar : Grammar := fun k v =>
  if k = ("", "visibility") then v = "visible" || v = "hidden" else
  if k = ("urn:x", "visibility") then v = "on" else false

theorem values_namespace_grammar :
    checkValues demoGrammar ("", "visibility") ["visible", "hidden"] = .ok ∧
    checkValues demoGrammar ("urn:x", "visibility") ["visible"] = .inError ∧
    checkValues demoGrammar ("", "visibility") ["visible", "on"] = .inError := by decide

/-- Legality is judged only by the grammar of the expanded (namespace, local) name: two grammar
  sets that agree on that name give the same outcome, whatever they say about other names. -/
theorem values_judged_by_expanded_name (g g' : Grammar) (attr : AttrKey) (vs : List String)
    (h : ∀ v, g attr v = g' attr v) : checkValues g attr vs = checkValues g' attr vs := by
  have : g attr = g' attr := funext h
  simp only [checkValues, this]

theorem values_legal_iff (g : Grammar) (attr : AttrKey) (vs : List String) :
    checkValues g attr vs = .ok ↔ ∀ v ∈ vs, g attr v = true := by
  unfold checkValues
  by_cases hv : vs.all (g attr) = true
  · simp only [hv, ite_true, true_iff]; simpa using hv
  · simp only [hv, Bool.false_eq_true, ite_false, reduceCtorEq, false_iff]
    intro ha; exact hv (by simpa using ha)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#ValueAttributes"
  [ ⟨``key_times_count, .spec, s, a, "-",
      ["animate.ValueAttributes#1", "animate.ValueAttributes#2", "attribute.keyTimes"],
      "Valid keyTimes have as many entries as values (two for from/to/by)."⟩,
    ⟨``key_times_ordered, .spec, s, a, "-", ["animate.ValueAttributes#3", "attribute.keyTimes"],
      "Valid keyTimes are non-decreasing and within [0, 1]."⟩,
    ⟨``key_times_endpoints, .spec, s, a, "-",
      ["animate.ValueAttributes#4", "animate.ValueAttributes#5", "attribute.calcMode"],
      "linear/spline keyTimes start at 0 and end at 1; discrete keyTimes start at 0."⟩,
    ⟨``key_times_error, .spec, s, a, "-", ["animate.ValueAttributes#6"],
      "Any keyTimes error (bad value, wrong count) puts the document fragment in error."⟩,
    ⟨``key_splines_rules, .spec, s, a, "-",
      ["animate.ValueAttributes#7", "animate.ValueAttributes#8", "attribute.keySplines"],
      "Valid keySplines have one set fewer than keyTimes, each value in [0, 1]."⟩,
    ⟨``key_splines_error, .spec, s, a, "-", ["animate.ValueAttributes#9"],
      "Any keySplines error puts the document fragment in error."⟩,
    ⟨``values_must_be_legal, .spec, s, a, "-",
      ["animate.ValueAttributes#10", "animate.ValueAttributes#12", "attribute.values"],
      "Accepted animation values are all legal for the attribute; an illegal value is an error."⟩,
    ⟨``values_namespace_grammar, .spec, s, a, "-", ["animate.ValueAttributes#11"],
      "Legality is judged by the grammar of the attribute's namespace-qualified name."⟩,
    ⟨``values_judged_by_expanded_name, .spec, s, a, "-", ["animate.ValueAttributes#11"],
      "Value legality depends only on the grammar of the attribute's expanded (namespace) name."⟩,
    ⟨``values_legal_iff, .spec, s, a, "-", ["animate.ValueAttributes#11", "animate.ValueAttributes#10"],
      "Animation values are accepted iff every value is legal for the target attribute."⟩ ]

end SvgSkiaLean.Spec.Animate.ValueAttributes
