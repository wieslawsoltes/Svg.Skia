import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs — scalar classes, code point caches, cluster advances

  `IsCursiveTrackingScalar` (Arabic, Syriac, NKo, Mandaic, Mongolian, Phags-pa blocks),
  `IsEmojiPresentationScalar`, `TryReadNextScalar` (UTF-16 surrogate pair decoding),
  `IsRightToLeftWritingModeValue`, `IsValidPositiveAdvance`, `IsWhitespaceOnlyText`, the
  split-code-point caches (`SplitCodepointsReadOnly`, `SplitCodepoints`,
  `TrimSplitCodepointCacheIfNeeded` with limit 4096, `CacheSplitCodepointText`,
  `GetSplitCodepointTextOrConcat`), `MayNeedClusteredNaturalCodepointAdvances`,
  `TryGetCachedNaturalCodepointAdvances` and the cluster advances of
  `TryExtractSimpleShapedRunClusterAdvances` (distance to the next cluster's pen position).
  Unicode categories and shaping are opaque inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCodepointScalars

/-- `IsCursiveTrackingScalar`. -/
def cursive (s : Nat) : Bool :=
  (0x0600 ≤ s && s ≤ 0x06FF) || (0x0750 ≤ s && s ≤ 0x077F) || (0x0870 ≤ s && s ≤ 0x089F) ||
  (0x08A0 ≤ s && s ≤ 0x08FF) || (0x0700 ≤ s && s ≤ 0x074F) || (0x07C0 ≤ s && s ≤ 0x07FF) ||
  (0x0840 ≤ s && s ≤ 0x085F) || (0x1800 ≤ s && s ≤ 0x18AF) || (0xA840 ≤ s && s ≤ 0xA87F)

/-- Latin text is never treated as cursive (letter-spacing stays enabled). -/
theorem cursive_not_latin (s : Nat) (h : s < 0x0600) : cursive s = false := by simp [cursive]; omega

theorem cursive_vectors : cursive 0x0628 = true ∧ cursive 0x1820 = true ∧ cursive 0x05D0 = false := by decide

/-- `IsCursiveTrackingCodepoint`: empty code points are not cursive. -/
def cursiveCodepoint (scalar : Option Nat) : Bool := match scalar with | some s => cursive s | none => false

theorem cursive_codepoint_empty : cursiveCodepoint none = false := rfl

/-- `IsEmojiPresentationScalar`. -/
def emoji (s : Nat) : Bool := (0x1F000 ≤ s && s ≤ 0x1FAFF) || (0x2600 ≤ s && s ≤ 0x27BF)

theorem emoji_cursive_disjoint (s : Nat) : ¬ (emoji s = true ∧ cursive s = true) := by
  simp [emoji, cursive]; omega

/-- `IsEmojiPresentationCodepoint`. -/
def emojiCodepoint (scalar : Option Nat) : Bool := match scalar with | some s => emoji s | none => false

theorem emoji_codepoint_vectors : emojiCodepoint (some 0x1F600) = true ∧ emojiCodepoint none = false := by decide

/-- `TryReadNextScalar`: a high surrogate followed by a low surrogate decodes as one scalar. -/
def isHigh (u : Nat) : Bool := 0xD800 ≤ u && u ≤ 0xDBFF
def isLow (u : Nat) : Bool := 0xDC00 ≤ u && u ≤ 0xDFFF

def readScalar : List Nat → Option (Nat × List Nat)
  | [] => none
  | h :: l :: rest => if isHigh h && isLow l then some (0x10000 + (h - 0xD800) * 0x400 + (l - 0xDC00), rest)
      else some (h, l :: rest)
  | [u] => some (u, [])

/-- A decoded surrogate pair is a supplementary-plane scalar (U+10000 … U+10FFFF). -/
theorem read_scalar_pair_range (h l : Nat) (rest : List Nat) (hh : isHigh h = true) (hl : isLow l = true) :
    ∃ s, readScalar (h :: l :: rest) = some (s, rest) ∧ 0x10000 ≤ s ∧ s ≤ 0x10FFFF := by
  simp only [isHigh, isLow, Bool.and_eq_true, decide_eq_true_eq] at hh hl
  refine ⟨0x10000 + (h - 0xD800) * 0x400 + (l - 0xDC00), by simp [readScalar, isHigh, isLow, hh, hl], by omega, ?_⟩
  have : (h - 0xD800) * 0x400 ≤ 0x3FF * 0x400 := Nat.mul_le_mul_right _ (by omega)
  omega

/-- Every read consumes at least one code unit. -/
theorem read_scalar_progress (us : List Nat) (s : Nat) (rest : List Nat) (h : readScalar us = some (s, rest)) :
    rest.length < us.length := by
  match us, h with
  | [_], h => simp only [readScalar, Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨-, rfl⟩ := h; simp
  | a :: b :: r, h =>
    simp only [readScalar] at h
    split at h <;> (simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨-, rfl⟩ := h; simp only [List.length_cons]; omega)

/-- `IsRightToLeftWritingModeValue` (trimmed, lower-cased). -/
def rtlWritingMode (v : Option String) : Bool := v == some "rl" || v == some "rl-tb"

theorem rtl_writing_mode_vectors : rtlWritingMode (some "rl-tb") = true ∧ rtlWritingMode (some "tb-rl") = false ∧
    rtlWritingMode none = false := by decide

/-- `IsValidPositiveAdvance` (`none` = NaN/∞). -/
def validPositive (a : Option Rat) : Bool := match a with | some v => decide (0 < v) | none => false

theorem valid_positive_iff (a : Option Rat) : validPositive a = true ↔ ∃ v, a = some v ∧ 0 < v := by
  cases a <;> simp [validPositive]

/-- `IsWhitespaceOnlyText`: non-empty and all white space. -/
def whitespaceOnly (t : List Char) : Bool := t.all Char.isWhitespace && !t.isEmpty

theorem whitespace_only_vectors : whitespaceOnly [] = false ∧ whitespaceOnly " \t".toList = true ∧
    whitespaceOnly " a".toList = false := by decide

/-- The split caches: a lookup returns the cached split or computes it. A cache is consistent when
    every entry is the split of its key. -/
def cachedSplit {K V : Type} (cache : K → Option V) (split : K → V) (k : K) : V :=
  match cache k with | some v => v | none => split k

theorem cached_split_transparent {K V : Type} (cache : K → Option V) (split : K → V) (k : K)
    (hc : ∀ k v, cache k = some v → v = split k) : cachedSplit cache split k = split k := by
  unfold cachedSplit
  split
  · rename_i v hv; exact hc k v hv
  · rfl

/-- `SplitCodepoints` copies the read-only split. -/
theorem split_copy_same {V : Type} (l : List V) : l.map id = l := List.map_id l

/-- `TrimSplitCodepointCacheIfNeeded`: the cache never exceeds its limit after a trim. -/
def trimCache {E : Type} (cache : List E) (limit : Nat) : List E := if cache.length > limit then [] else cache

theorem trim_cache_bound {E : Type} (c : List E) (n : Nat) : (trimCache c n).length ≤ n := by
  unfold trimCache; split
  · simp
  · omega

/-- `CacheSplitCodepointText`: only non-empty splits are added, once. -/
def cacheText {K : Type} [DecidableEq K] (cache : List (K × String)) (k : K) (empty : Bool) (text : String) :
    List (K × String) :=
  if empty || (cache.lookup k).isSome then cache else (k, text) :: cache

theorem cache_text_no_overwrite {K : Type} [DecidableEq K] (c : List (K × String)) (k : K) (e : Bool) (t u : String)
    (h : c.lookup k = some u) : (cacheText c k e t).lookup k = some u := by
  simp [cacheText, h]

/-- `GetSplitCodepointTextOrConcat`: the cached source text or the concatenation. -/
def textOrConcat (cached : Option String) (cps : List String) : String := cached.getD (String.join cps)

theorem text_or_concat_consistent (cps : List String) (t : String) (h : String.join cps = t) (c : Option String)
    (hc : c = none ∨ c = some t) : textOrConcat c cps = t := by
  rcases hc with rfl | rfl <;> simp [textOrConcat, h]

/-- `MayNeedClusteredNaturalCodepointAdvances` per code point: (UTF-16 length, scalar,
    is a mark/format/surrogate category). -/
def mayNeedClustered (cps : List (Nat × Nat × Bool)) : Bool :=
  cps.any fun (len, s, mark) => len != 0 && (len != 1 || s > 0x024F || mark)

theorem may_need_clustered_latin (cps : List (Nat × Nat × Bool)) (h : ∀ c ∈ cps, c.1 = 1 ∧ c.2.1 ≤ 0x024F ∧ c.2.2 = false) :
    mayNeedClustered cps = false := by
  simp only [mayNeedClustered, List.any_eq_false]
  intro c hc; have := h c hc; obtain ⟨a, b, m⟩ := c; simp_all

/-- `TryGetCachedNaturalCodepointAdvances`: a miss yields no advances. -/
def cachedAdvances (hit : Option (List Rat)) : Bool × List Rat := match hit with | some a => (true, a) | none => (false, [])

theorem cached_advances_miss : cachedAdvances none = (false, []) := rfl

/-- `TryExtractSimpleShapedRunClusterAdvances`: each cluster's advance is the distance to the
    next cluster's pen x (the run advance after the last), clamped at 0. -/
def clusterAdvances : List Rat → Rat → List Rat
  | [], _ => []
  | [x], A => [max 0 (A - x)]
  | x :: y :: r, A => max 0 (y - x) :: clusterAdvances (y :: r) A

theorem cluster_advances_nonneg : ∀ (xs : List Rat) (A : Rat), ∀ a ∈ clusterAdvances xs A, 0 ≤ a
  | [], _, a, h => by simp [clusterAdvances] at h
  | [x], A, a, h => by simp [clusterAdvances] at h; subst h; grind
  | x :: y :: r, A, a, h => by
    simp only [clusterAdvances, List.mem_cons] at h
    rcases h with rfl | h
    · grind
    · exact cluster_advances_nonneg (y :: r) A a (by simpa using h)

/-- With monotone pen positions ending before the run advance, the cluster advances telescope to
    the run advance: the per-code-point advances add up to the shaped run. -/
theorem cluster_advances_sum : ∀ (x : Rat) (r : List Rat) (A : Rat),
    List.Pairwise (· ≤ ·) (x :: r) → (∀ y ∈ x :: r, y ≤ A) → (clusterAdvances (x :: r) A).sum = A - x
  | x, [], A, _, hA => by
    have := hA x (by simp); simp [clusterAdvances]; grind
  | x, y :: r, A, hp, hA => by
    have hxy : x ≤ y := List.rel_of_pairwise_cons hp (by simp)
    have ih := cluster_advances_sum y r A (List.Pairwise.of_cons hp) (fun z hz => hA z (by simp_all))
    simp only [clusterAdvances, List.sum_cons, ih]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs"
  [ ⟨``cursive_codepoint_empty, .impl, s, f, "L21-L30", ["property.letter-spacing"], "Empty code points are not cursive."⟩,
    ⟨``cursive_not_latin, .impl, s, f, "L32-L47", ["property.letter-spacing"], "Cursive tracking scripts start at U+0600."⟩,
    ⟨``emoji_codepoint_vectors, .impl, s, f, "L49-L58", [], "IsEmojiPresentationCodepoint classifies emoji."⟩,
    ⟨``emoji_cursive_disjoint, .impl, s, f, "L60-L68", [], "Emoji and cursive scalar ranges are disjoint."⟩,
    ⟨``read_scalar_pair_range, .impl, s, f, "L70-L88", ["text.CharactersAndGlyphs"], "TryReadNextScalar decodes surrogate pairs to supplementary scalars."⟩,
    ⟨``rtl_writing_mode_vectors, .impl, s, f, "L90-L100", ["property.writing-mode"], "Only rl and rl-tb are right-to-left writing modes."⟩,
    ⟨``valid_positive_iff, .impl, s, f, "L102-L105", [], "IsValidPositiveAdvance: a finite positive advance."⟩,
    ⟨``whitespace_only_vectors, .impl, s, f, "L107-L118", ["text.WhiteSpace"], "Empty text is not white-space-only."⟩,
    ⟨``cached_split_transparent, .impl, s, f, "L120-L138", ["text.CharactersAndGlyphs"], "The split-code-point cache is transparent."⟩,
    ⟨``split_copy_same, .impl, s, f, "L140-L150", [], "SplitCodepoints copies the cached split."⟩,
    ⟨``read_scalar_progress, .impl, s, f, "L152-L162", [], "SplitCodepointsUncached always consumes input."⟩,
    ⟨``trim_cache_bound, .perf, s, f, "L164-L170", [], "The split-code-point cache is cleared past its limit."⟩,
    ⟨``cache_text_no_overwrite, .impl, s, f, "L172-L187", [], "CacheSplitCodepointText never overwrites an entry."⟩,
    ⟨``text_or_concat_consistent, .impl, s, f, "L189-L194", [], "GetSplitCodepointTextOrConcat returns the source text."⟩,
    ⟨``may_need_clustered_latin, .impl, s, f, "L301-L334", [], "Plain Latin text needs no clustered advances."⟩,
    ⟨``cached_advances_miss, .impl, s, f, "L336-L348", [], "A natural-advance cache miss yields no advances."⟩,
    ⟨``cluster_advances_nonneg, .impl, s, f, "L459-L520", [], "Cluster advances are non-negative."⟩,
    ⟨``cluster_advances_sum, .impl, s, f, "L459-L520", [], "Cluster advances add up to the shaped run advance."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCodepointScalars
