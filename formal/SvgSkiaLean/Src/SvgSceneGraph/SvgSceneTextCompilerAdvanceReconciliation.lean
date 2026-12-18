import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.Part01.cs — advance reconciliation and language

  `PreserveMeasuredTotalAdvance` puts the difference between the whole-run measurement and the
  sum of per-code-point advances (beyond 0.01) on one target code point, chosen by
  `FindAdvanceReconciliationTargetIndex` (last white space, else last positive advance, else the
  last index), so per-glyph layout keeps the shaped run's total width. Also
  `MeasureTextAdvanceCore` (source priority), `MeasureNaturalTextAdvanceCore` (vertical: sum of
  per-code-point advances), `GetNaturalTextAdvanceLanguage` / `TryGetNaturalTextLanguage`
  (`xml:lang`, `lang`, namespaced `lang`, any `*:lang`) and the cache trims. Measurements are
  inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAdvanceReconciliation

def addAt : List Rat → Nat → Rat → List Rat
  | [], _, _ => []
  | x :: xs, 0, r => (x + r) :: xs
  | x :: xs, n + 1, r => x :: addAt xs n r

theorem add_at_sum : ∀ (l : List Rat) (i : Nat) (r : Rat), i < l.length → (addAt l i r).sum = l.sum + r
  | [], _, _, h => by simp at h
  | x :: xs, 0, r, _ => by simp [addAt]; grind
  | x :: xs, n + 1, r, h => by
    simp only [addAt, List.sum_cons]
    rw [add_at_sum xs n r (by simp at h; omega)]; grind

/-- `FindAdvanceReconciliationTargetIndex` over (is white space, advance is valid positive). -/
def lastIdx (p : Nat → Bool) (n : Nat) : Option Nat := ((List.range n).reverse.find? p)

def targetIndex (ws valid : List Bool) (count : Nat) : Int :=
  match lastIdx (fun i => ws.getD i false) ws.length with
  | some i => i
  | none => match lastIdx (fun i => valid.getD i false) valid.length with
    | some i => i
    | none => if count > 0 then (count : Int) - 1 else -1

theorem last_idx_lt (p : Nat → Bool) (n i : Nat) (h : lastIdx p n = some i) : i < n := by
  have := List.mem_of_find?_eq_some h; simp at this; exact this

/-- With one flag per advance, the target is a valid index exactly when there are advances. -/
theorem target_index_range (ws valid : List Bool) (n : Nat) (hw : ws.length = n) (hv : valid.length = n) :
    (0 < n → 0 ≤ targetIndex ws valid n ∧ targetIndex ws valid n < n) ∧ (n = 0 → targetIndex ws valid n = -1) := by
  constructor
  · intro hn
    unfold targetIndex; split
    · rename_i i h; have := last_idx_lt _ _ _ h; omega
    · split
      · rename_i i h; have := last_idx_lt _ _ _ h; omega
      · simp [hn]; omega
  · intro h0; subst h0
    have h1 : ws = [] := List.eq_nil_of_length_eq_zero hw
    have h2 : valid = [] := List.eq_nil_of_length_eq_zero hv
    subst h1; subst h2; rfl

theorem target_index_prefers_space : targetIndex [false, true, false] [true, true, true] 3 = 1 ∧
    targetIndex [false, false] [true, false] 2 = 0 ∧ targetIndex [false] [false] 1 = 0 := by decide

def absR (r : Rat) : Rat := if r < 0 then -r else r

/-- `PreserveMeasuredTotalAdvance`. -/
def preserve (advances : List Rat) (target : Nat) (measured : Rat) : List Rat :=
  let delta := measured - advances.sum
  if absR delta ≤ 1/100 then advances
  else if 0 ≤ advances.getD target 0 + delta then addAt advances target delta else advances

/-- When the correction applies, the per-code-point advances add up to the measured run width. -/
theorem preserve_total (as : List Rat) (t : Nat) (m : Rat) (ht : t < as.length)
    (hd : 1/100 < absR (m - as.sum)) (hn : 0 ≤ as.getD t 0 + (m - as.sum)) : (preserve as t m).sum = m := by
  have h1 : ¬ absR (m - as.sum) ≤ 1/100 := by grind
  simp only [preserve, h1, ite_false, hn, ite_true]
  rw [add_at_sum _ _ _ ht]; grind

/-- Small differences (≤ 0.01) are left alone. -/
theorem preserve_small (as : List Rat) (t : Nat) (h : absR (as.sum + 1/200 - as.sum) ≤ 1/100) :
    preserve as t (as.sum + 1/200) = as := by
  simp [preserve, h]

/-- `MeasureTextAdvanceCore`: vertical placements, mixed-script layout, aligned placements, then
    the natural advance. -/
def advanceCore (vertical mixed aligned : Option Rat) (natural : Rat) : Rat :=
  (vertical.or (mixed.or aligned)).getD natural

theorem advance_core_natural (n : Rat) : advanceCore none none none n = n ∧
    ∀ v m a, advanceCore (some v) m a n = v := by simp [advanceCore]

/-- `MeasureNaturalTextAdvanceCore`: vertical text sums per-code-point advances. -/
def naturalCore (vertical : Bool) (perCodepoint : List Rat) (whole : Rat) : Rat :=
  if vertical then perCodepoint.foldl (· + ·) 0 else whole

theorem natural_core_horizontal (p : List Rat) (w : Rat) : naturalCore false p w = w := rfl

theorem natural_core_vertical (a b : Rat) (w : Rat) : naturalCore true [a, b] w = a + b := by
  simp [naturalCore]; grind

/-- `TryGetNaturalTextLanguage`: first non-blank of `xml:lang`, `lang`, the namespaced key, then
    any `*:lang` custom attribute. -/
def nonBlank (v : Option String) : Option String := v.filter (fun s => !s.toList.all Char.isWhitespace)

def elementLanguage (xmlLang lang ns : Option String) (custom : List (String × String)) : Option String :=
  (nonBlank xmlLang).or ((nonBlank lang).or ((nonBlank ns).or
    ((custom.find? (fun kv => kv.1.endsWith ":lang" && !kv.2.toList.all Char.isWhitespace)).map Prod.snd)))

theorem element_language_xml_first (a b : String) (c : Option String) (cs : List (String × String))
    (h : nonBlank (some a) = some a) : elementLanguage (some a) (some b) c cs = some a := by
  simp [elementLanguage, h]

/-- `GetNaturalTextAdvanceLanguage`: the nearest element (self first) with a language. -/
def nearestLanguage (chain : List (Option String)) : Option String := (chain.find? Option.isSome).bind id

theorem nearest_language_self (l : String) (rest : List (Option String)) :
    nearestLanguage (some l :: rest) = some l := by simp [nearestLanguage]

/-- `TrimLineStatsCacheIfNeeded` / `TrimNaturalTextAdvanceCacheIfNeeded`. -/
def trim {E : Type} (c : List E) (limit : Nat) : List E := if c.length > limit then [] else c

theorem trim_line_stats_bound {E : Type} (c : List E) (n : Nat) : (trim c n).length ≤ n := by
  unfold trim; split
  · simp
  · omega

theorem trim_natural_advance_keeps {E : Type} (c : List E) (n : Nat) (h : c.length ≤ n) : trim c n = c := by
  simp [trim]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.Part01.cs"
  [ ⟨``preserve_total, .impl, s, f, "L165-L198", [], "PreserveMeasuredTotalAdvance restores the measured run width."⟩,
    ⟨``preserve_small, .impl, s, f, "L165-L198", [], "Differences within 0.01 are not reconciled."⟩,
    ⟨``target_index_range, .impl, s, f, "L200-L219", [], "The reconciliation target is a valid index iff there are advances."⟩,
    ⟨``target_index_prefers_space, .impl, s, f, "L200-L219", ["text.WhiteSpace"], "The reconciliation target prefers the last white space."⟩,
    ⟨``advance_core_natural, .impl, s, f, "L221-L251", [], "MeasureTextAdvanceCore falls back to the natural advance."⟩,
    ⟨``natural_core_vertical, .impl, s, f, "L253-L272", ["property.writing-mode"], "Vertical natural advances add per code point."⟩,
    ⟨``nearest_language_self, .impl, s, f, "L328-L339", ["attribute.xml:lang"], "The element's own language wins over ancestors."⟩,
    ⟨``element_language_xml_first, .impl, s, f, "L341-L370", ["attribute.xml:lang"], "xml:lang wins over lang."⟩,
    ⟨``trim_line_stats_bound, .perf, s, f, "L440-L446", [], "The line-stats cache is cleared past its limit."⟩,
    ⟨``trim_natural_advance_keeps, .perf, s, f, "L448-L454", [], "The natural-advance cache is kept below its limit."⟩,
    ⟨``natural_core_horizontal, .impl, s, f, "L253-L272", [], "Horizontal natural advances measure the whole text."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAdvanceReconciliation
