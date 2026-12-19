import SvgSkiaLean.Spec.Animate.ClockValues

/-!
  # SVG 1.1 §19.2.8 / SMIL clock values — general theorems

  `ClockValues.lean` gives the grammar (`parseClock`) with worked examples. These theorems hold
  for every input:

  * every value that parses has a positive denominator, so it denotes a well-defined number of
    seconds;
  * for every digit string `n`, the timecount forms `n`, `ns`, `nms`, `nmin` and `nh` denote
    `n`, `n`, `n/1000`, `60n` and `3600n` seconds;
  * for every hour digit string and two-digit minutes/seconds below 60, the full and partial clock
    forms denote exactly `3600h + 60m + s` and `60m + s` seconds.
-/

namespace SvgSkiaLean.Spec.Animate.ClockValuesGeneral

open SvgSkiaLean.Spec.Types.Numbers
open SvgSkiaLean.Spec.Animate.ClockValues

/-! ### `splitAt` -/

theorem split_at_ne_nil (sep : Char) (l : List Char) : splitAt sep l ≠ [] := by
  cases l with
  | nil => simp [splitAt]
  | cons c cs =>
    unfold splitAt
    split
    · simp
    · split <;> simp

theorem split_at_no_sep (sep : Char) (l : List Char) (h : ∀ c ∈ l, c ≠ sep) : splitAt sep l = [l] := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    have hc : c ≠ sep := h c (by simp)
    rw [splitAt, ih (fun d hd => h d (by simp [hd]))]
    simp [hc]

theorem split_at_sep (sep : Char) (a b : List Char) (h : ∀ c ∈ a, c ≠ sep) :
    splitAt sep (a ++ sep :: b) = a :: splitAt sep b := by
  induction a with
  | nil =>
    simp only [List.nil_append]
    rw [splitAt]
    cases hs : splitAt sep b with
    | nil => exact absurd hs (split_at_ne_nil sep b)
    | cons f r => simp
  | cons c cs ih =>
    have hc : c ≠ sep := h c (by simp)
    rw [List.cons_append, splitAt, ih (fun d hd => h d (by simp [hd]))]
    simp [hc]

/-! ### Digit strings -/

theorem digit_ne (c : Char) (h : isDigit c = true) (x : Char) (hx : isDigit x = false) : c ≠ x := by
  intro e; subst e; simp_all

theorem all_digits_mem (w : List Char) (hw : allDigits w = true) (c : Char) (hc : c ∈ w) :
    isDigit c = true := by
  unfold allDigits at hw
  simp only [Bool.and_eq_true, Bool.not_eq_true', List.all_eq_true] at hw
  exact hw.2 c hc

theorem all_digits_ne_nil (w : List Char) (hw : allDigits w = true) : w ≠ [] := by
  intro e; subst e; simp [allDigits] at hw

theorem decimal_digits (w : List Char) (hw : allDigits w = true) : decimal w = some (digitsVal w, 1) := by
  unfold decimal
  rw [split_at_no_sep '.' w (fun c hc => digit_ne c (all_digits_mem w hw c hc) '.' (by decide))]
  simp [hw]

theorem no_colon (w : List Char) (hw : allDigits w = true) (suffix : List Char)
    (hs : ∀ c ∈ suffix, c ≠ ':') : ∀ c ∈ w ++ suffix, c ≠ ':' := by
  intro c hc
  rcases List.mem_append.mp hc with h | h
  · exact digit_ne c (all_digits_mem w hw c h) ':' (by decide)
  · exact hs c h

/-- A bare digit string denotes that many seconds. -/
theorem plain_seconds (w : List Char) (hw : allDigits w = true) : parseClock w = some (digitsVal w, 1) := by
  unfold parseClock
  rw [split_at_no_sep ':' w (by simpa using no_colon w hw [] (by simp))]
  simp only
  unfold timecount
  cases hr : w.reverse with
  | nil => exact absurd (List.reverse_eq_nil_iff.mp hr) (all_digits_ne_nil w hw)
  | cons d rest =>
    have hd : isDigit d = true := all_digits_mem w hw d (by rw [← List.mem_reverse, hr]; simp)
    have h1 : d ≠ 's' := digit_ne d hd 's' (by decide)
    have h2 : d ≠ 'n' := digit_ne d hd 'n' (by decide)
    have h3 : d ≠ 'h' := digit_ne d hd 'h' (by decide)
    dsimp only
    split <;> simp_all [decimal_digits]

theorem parse_timecount (w suffix : List Char) (hw : allDigits w = true) (hs : ∀ c ∈ suffix, c ≠ ':') :
    parseClock (w ++ suffix) = timecount (w ++ suffix) := by
  unfold parseClock
  rw [split_at_no_sep ':' _ (no_colon w hw suffix hs)]

/-- `ns` denotes `n` seconds. -/
theorem metric_s (w : List Char) (hw : allDigits w = true) :
    parseClock (w ++ ['s']) = some (digitsVal w, 1) := by
  rw [parse_timecount w _ hw (by decide)]
  unfold timecount
  rw [List.reverse_append]
  cases hr : w.reverse with
  | nil => exact absurd (List.reverse_eq_nil_iff.mp hr) (all_digits_ne_nil w hw)
  | cons d rest =>
    have hd : isDigit d = true := all_digits_mem w hw d (by rw [← List.mem_reverse, hr]; simp)
    have hm : d ≠ 'm' := digit_ne d hd 'm' (by decide)
    have hw' : (d :: rest).reverse = w := by rw [← hr, List.reverse_reverse]
    dsimp only
    split
    all_goals first
      | (simp_all; done)
      | (rename_i body _ heq
         have hb : body = d :: rest := by simp at heq; exact heq.symm
         rw [hb, hw', decimal_digits w hw])

/-- `nms` denotes `n/1000` seconds. -/
theorem metric_ms (w : List Char) (hw : allDigits w = true) :
    parseClock (w ++ ['m', 's']) = some (digitsVal w, 1000) := by
  rw [parse_timecount w _ hw (by decide)]
  unfold timecount
  simp [List.reverse_append, decimal_digits w hw]

/-- `nmin` denotes `60n` seconds. -/
theorem metric_min (w : List Char) (hw : allDigits w = true) :
    parseClock (w ++ ['m', 'i', 'n']) = some (digitsVal w * 60, 1) := by
  rw [parse_timecount w _ hw (by decide)]
  unfold timecount
  simp [List.reverse_append, decimal_digits w hw]

/-- `nh` denotes `3600n` seconds. -/
theorem metric_h (w : List Char) (hw : allDigits w = true) :
    parseClock (w ++ ['h']) = some (digitsVal w * 3600, 1) := by
  rw [parse_timecount w _ hw (by decide)]
  unfold timecount
  simp [List.reverse_append, decimal_digits w hw]

/-! ### Full and partial clock values -/

theorem two_digit_all_digits (m : List Char) (v : Nat) (h : twoDigit m = some v) : allDigits m = true := by
  unfold twoDigit at h
  split at h
  · rename_i hc
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
    exact hc.1.2
  · simp at h

theorem seconds_field_digits (sec : List Char) (v : Nat) (h : twoDigit sec = some v) :
    secondsField sec = some (v, 1) := by
  have hd := two_digit_all_digits sec v h
  unfold secondsField
  rw [split_at_no_sep '.' sec (fun c hc => digit_ne c (all_digits_mem sec hd c hc) '.' (by decide))]
  simp [h]

theorem no_colon_digits (m : List Char) (hm : allDigits m = true) : ∀ c ∈ m, c ≠ ':' :=
  fun c hc => digit_ne c (all_digits_mem m hm c hc) ':' (by decide)

/-- `hh:mm:ss` denotes `3600h + 60m + s` seconds, for every hour digit string and minutes and
  seconds in `00..59`. -/
theorem full_clock (h m sec : List Char) (hh : allDigits h = true) (mv sv : Nat)
    (hm : twoDigit m = some mv) (hs : twoDigit sec = some sv) :
    parseClock (h ++ ':' :: (m ++ ':' :: sec)) = some (digitsVal h * 3600 + mv * 60 + sv, 1) := by
  unfold parseClock
  rw [split_at_sep ':' h _ (no_colon_digits h hh),
      split_at_sep ':' m _ (no_colon_digits m (two_digit_all_digits m mv hm)),
      split_at_no_sep ':' sec (no_colon_digits sec (two_digit_all_digits sec sv hs))]
  simp [hh, hm, seconds_field_digits sec sv hs]

/-- `mm:ss` denotes `60m + s` seconds, for minutes and seconds in `00..59`. -/
theorem partial_clock (m sec : List Char) (mv sv : Nat)
    (hm : twoDigit m = some mv) (hs : twoDigit sec = some sv) :
    parseClock (m ++ ':' :: sec) = some (mv * 60 + sv, 1) := by
  unfold parseClock
  rw [split_at_sep ':' m _ (no_colon_digits m (two_digit_all_digits m mv hm)),
      split_at_no_sep ':' sec (no_colon_digits sec (two_digit_all_digits sec sv hs))]
  simp [hm, seconds_field_digits sec sv hs]

/-! ### Every parsed value has a positive denominator -/

theorem pow10_pos (k : Nat) : 0 < 10 ^ k := by
  induction k with
  | zero => decide
  | succ n ih => rw [Nat.pow_succ]; exact Nat.mul_pos ih (by decide)

theorem decimal_pos (cs : List Char) (p : Nat × Nat) (h : decimal cs = some p) : 0 < p.2 := by
  unfold decimal at h
  split at h
  · split at h
    · simp at h; rw [← h]; simp
    · simp at h
  · split at h
    · simp at h; rw [← h]; exact pow10_pos _
    · simp at h
  · simp at h

theorem seconds_field_pos (cs : List Char) (p : Nat × Nat) (h : secondsField cs = some p) : 0 < p.2 := by
  unfold secondsField at h
  split at h
  · simp only [Option.map_eq_some_iff] at h
    obtain ⟨_, _, rfl⟩ := h
    simp
  · split at h
    · simp at h; rw [← h]; exact decimal_pos cs _ (by assumption)
    · simp at h
  · simp at h

theorem timecount_pos (cs : List Char) (p : Nat × Nat) (h : timecount cs = some p) : 0 < p.2 := by
  unfold timecount at h
  dsimp only at h
  split at h
  all_goals first
    | (simp only [Option.map_eq_some_iff] at h
       obtain ⟨q, hq, rfl⟩ := h
       have := decimal_pos _ q hq
       first | exact Nat.mul_pos this (by decide) | exact this)
    | exact decimal_pos _ p h

/-- Every clock value that parses denotes a well-defined number of seconds. -/
theorem parse_den_pos (cs : List Char) (p : Nat × Nat) (h : parseClock cs = some p) : 0 < p.2 := by
  unfold parseClock at h
  split at h
  · split at h
    · simp at h; rw [← h]; rename_i hs; simpa using seconds_field_pos _ _ hs
    · simp at h
  · split at h
    · simp at h; rw [← h]; rename_i hs; simpa using seconds_field_pos _ _ hs
    · simp at h
  · exact timecount_pos _ p h
  · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#TimingAttributes"
  let r := ["animate.TimingAttributes", "attribute.dur", "attribute.begin", "attribute.end"]
  [ ⟨``parse_den_pos, .spec, s, a, "-", r,
      "Every clock value that parses has a positive denominator (a well-defined number of seconds)."⟩,
    ⟨``plain_seconds, .spec, s, a, "-", r, "For every digit string n, the timecount n denotes n seconds."⟩,
    ⟨``metric_s, .spec, s, a, "-", r, "For every digit string n, ns denotes n seconds."⟩,
    ⟨``metric_ms, .spec, s, a, "-", r, "For every digit string n, nms denotes n/1000 seconds."⟩,
    ⟨``metric_min, .spec, s, a, "-", r, "For every digit string n, nmin denotes 60n seconds."⟩,
    ⟨``metric_h, .spec, s, a, "-", r, "For every digit string n, nh denotes 3600n seconds."⟩,
    ⟨``full_clock, .spec, s, a, "-", r,
      "hh:mm:ss denotes 3600h + 60m + s seconds for every hour string and minutes/seconds in 00..59."⟩,
    ⟨``partial_clock, .spec, s, a, "-", r,
      "mm:ss denotes 60m + s seconds for minutes and seconds in 00..59."⟩ ]

end SvgSkiaLean.Spec.Animate.ClockValuesGeneral
