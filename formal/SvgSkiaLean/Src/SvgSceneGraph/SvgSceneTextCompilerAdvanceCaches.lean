import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part38.cs — advance caches, prefix sampling, decoration advance

  `FindPrefixValidationWhitespaceIndices`, `ShouldValidatePrefixAtIndex` (all indices up to 8
  code points, else seven sample positions), `CreateSimpleCodepointAdvanceCacheKey`, the cache
  trims (`TrimSimpleCodepointAdvanceCacheIfNeeded`, `TrimNaturalCodepointAdvanceCacheIfNeeded`),
  `IsSimpleCodepointAdvanceShapingText` / `IsSimpleCodepointAdvanceShapingCodepoint`,
  `GetPositionedDecorationsAdvance` and `EnsureWhitespaceAdvance` (never shrinks the measured
  advance). Measurement results and Unicode categories are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAdvanceCaches

/-- `FindPrefixValidationWhitespaceIndices` over the white-space flags. -/
def firstWs (ws : List Bool) : Int := match ws.findIdx? id with | some i => i | none => -1
def lastWs (ws : List Bool) : Int := match ws.reverse.findIdx? id with | some i => (ws.length - 1 - i : Nat) | none => -1

theorem ws_indices_none (ws : List Bool) (h : ∀ b ∈ ws, b = false) : firstWs ws = -1 ∧ lastWs ws = -1 := by
  have h1 : ws.findIdx? id = none := by simp [List.findIdx?_eq_none_iff]; intro hb; exact absurd (h true hb) (by decide)
  have h2 : ws.reverse.findIdx? id = none := by simp [List.findIdx?_eq_none_iff]; intro hb; exact absurd (h true hb) (by decide)
  simp [firstWs, lastWs, h1, h2]

theorem ws_indices_vector : firstWs [false, true, false, true] = 1 ∧ lastWs [false, true, false, true] = 3 := by decide

/-- `ShouldValidatePrefixAtIndex`. -/
def shouldValidate (i count : Nat) (first last : Int) : Bool :=
  count ≤ 8 || i = 0 || i = 1 || i = count / 2 || i = count - 2 || i = count - 1 || (i : Int) = first || (i : Int) = last

/-- Beyond eight code points only seven sample indices are validated. -/
theorem should_validate_samples (i count : Nat) (f l : Int) (hc : 8 < count) (h : shouldValidate i count f l = true) :
    i ∈ [0, 1, count / 2, count - 2, count - 1] ∨ (i : Int) = f ∨ (i : Int) = l := by
  simp only [shouldValidate, Bool.or_eq_true, decide_eq_true_eq] at h
  simp only [List.mem_cons, List.not_mem_nil, or_false]
  omega

/-- `CreateSimpleCodepointAdvanceCacheKey`: `(loader, code point, size, typeface family, weight)`
    (the remaining paint fields are carried the same way). -/
structure Key where
  loader : Nat
  codepoint : String
  size : Rat
  family : Option String
  weight : Nat
  deriving DecidableEq, Repr

def key (loader : Nat) (cp : String) (size : Rat) (family : Option String) (weight : Option Nat) : Key :=
  ⟨loader, cp, size, family, weight.getD 400⟩

/-- Different code points or sizes never share a cache entry; a missing typeface keys as weight
    400 (`Normal`). -/
theorem key_distinguishes (l : Nat) (a b : String) (s t : Rat) (f : Option String) (w : Option Nat)
    (h : key l a s f w = key l b t f w) : a = b ∧ s = t := by
  simp [key] at h; exact ⟨h.1, h.2⟩

theorem key_default_weight (l : Nat) (cp : String) (s : Rat) : (key l cp s none none).weight = 400 := rfl

/-- The cache trims. -/
def trim {E : Type} (c : List E) (limit : Nat) : List E := if c.length > limit then [] else c

theorem trim_simple_bound {E : Type} (c : List E) (n : Nat) : (trim c n).length ≤ n := by
  unfold trim; split
  · simp
  · omega

theorem trim_natural_keeps {E : Type} (c : List E) (n : Nat) (h : c.length ≤ n) : trim c n = c := by
  simp [trim]; omega

/-- `IsSimpleCodepointAdvanceShapingCodepoint`: (empty, white space, scalar, control, mark/format). -/
def simpleCodepoint (empty ws : Bool) (scalar : Nat) (control markLike : Bool) : Bool :=
  if empty then false else if ws then true else if scalar > 0x024F then false else if control then false else !markLike

theorem simple_codepoint_rules (sc : Nat) (c m : Bool) :
    simpleCodepoint false true sc c m = true ∧ simpleCodepoint true true sc c m = false ∧
    (0x024F < sc → simpleCodepoint false false sc c m = false) := by
  refine ⟨rfl, rfl, fun h => ?_⟩; simp [simpleCodepoint, h]

/-- `IsSimpleCodepointAdvanceShapingText`. -/
def simpleText (cps : List Bool) : Bool := cps.all id

theorem simple_text_append (a b : List Bool) : simpleText (a ++ b) = (simpleText a && simpleText b) := by
  simp [simpleText]

/-- `GetPositionedDecorationsAdvance`: unrotated → distance from the first glyph's origin to the
    last glyph's end; rotated → sum of forward steps plus the last scaled advance. -/
def decorationsAdvance (xs : List Rat) (lastAdvance lastScale : Rat) (rotated : Bool) (countsMatch : Bool) : Rat :=
  match xs, countsMatch with
  | [], _ => 0
  | _, false => 0
  | x0 :: rest, true =>
    if !rotated then max 0 ((x0 :: rest).getLast!.add lastAdvance - x0)
    else ((List.zip (x0 :: rest) rest).map fun p => max 0 (p.2 - p.1)).sum + max 0 (lastAdvance * lastScale)

theorem sum_nonneg (l : List Rat) (h : ∀ a ∈ l, 0 ≤ a) : 0 ≤ l.sum := by
  induction l with
  | nil => exact Rat.le_refl
  | cons a as ih => simp only [List.sum_cons]; have := h a (by simp); have := ih (fun x hx => h x (by simp [hx])); grind

theorem decorations_advance_nonneg (xs : List Rat) (a k : Rat) (r c : Bool) : 0 ≤ decorationsAdvance xs a k r c := by
  unfold decorationsAdvance
  split
  · exact Rat.le_refl
  · exact Rat.le_refl
  · split
    · grind
    · rename_i x0 rest _
      have := sum_nonneg ((List.zip (x0 :: rest) rest).map fun p => max 0 (p.2 - p.1)) (by
        intro v hv; simp only [List.mem_map] at hv; obtain ⟨p, _, rfl⟩ := hv; grind)
      grind

/-- `EnsureWhitespaceAdvance`. -/
def ensureWs (wsOnly : Bool) (size candidate sentinel baseline : Rat) : Rat :=
  if !wsOnly then candidate
  else if max 1 (size * (1/5)) ≤ candidate then candidate
  else max candidate (sentinel - baseline)

/-- The white-space correction never shrinks the measured advance and leaves other text alone. -/
theorem ensure_ws_monotone (w : Bool) (s c x y : Rat) : c ≤ ensureWs w s c x y ∧ ensureWs false s c x y = c := by
  refine ⟨?_, rfl⟩
  unfold ensureWs; split
  · exact Rat.le_refl
  · split
    · exact Rat.le_refl
    · grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part38.cs"
  [ ⟨``ws_indices_none, .impl, s, f, "L158-L183", ["text.WhiteSpace"], "Without white space both validation indices are −1."⟩,
    ⟨``should_validate_samples, .perf, s, f, "L185-L203", [], "Long texts validate only seven sampled prefixes."⟩,
    ⟨``key_distinguishes, .impl, s, f, "L390-L409", [], "Simple advance cache keys distinguish code points and sizes."⟩,
    ⟨``trim_simple_bound, .perf, s, f, "L411-L417", [], "The simple advance cache is cleared past its limit."⟩,
    ⟨``trim_natural_keeps, .perf, s, f, "L419-L425", [], "The natural advance cache is kept below its limit."⟩,
    ⟨``simple_text_append, .impl, s, f, "L427-L438", [], "Simple shaping text requires every code point to be simple."⟩,
    ⟨``simple_codepoint_rules, .impl, s, f, "L440-L469", [], "White space is simple; scalars past U+024F are not."⟩,
    ⟨``decorations_advance_nonneg, .impl, s, f, "L486-L520", ["property.text-decoration"], "Positioned decoration advances are non-negative."⟩,
    ⟨``ensure_ws_monotone, .impl, s, f, "L522-L540", ["text.WhiteSpace"], "EnsureWhitespaceAdvance never shrinks the advance."⟩,
    ⟨``ws_indices_vector, .impl, s, f, "L158-L183", ["text.WhiteSpace"], "First/last white-space index vectors."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAdvanceCaches
