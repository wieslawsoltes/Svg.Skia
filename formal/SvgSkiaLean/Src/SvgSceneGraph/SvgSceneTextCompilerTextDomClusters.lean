import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part05.cs — text DOM cluster sources

  The cluster sources behind `getSubStringLength`, `getStartPositionOfChar` and friends
  (SVG 1.1 §10.17 `SVGTextContentElement`): each source has an offset equal to the sum of the
  preceding advances (`AppendBidiClusterSource`, `CreateCodepointFallbackClusterSources`,
  `CreateFallbackClusterSources`, `TryCreateSvgFontClusterSources` with
  `GetNextSvgFontClusterRelativeOffset`), plus the index helpers `CreateCodepointCharOffsets`,
  `GetCodepointIndexFromCharOffset`, `GetCodepointBoundaryIndexFromCharOffset`,
  `TryGetCodepointRange`, `CopyTextDomClusterSources`, `ResolvePlainTextDirection` and
  `HasPlainTextParagraphSeparator`. Advances and strong directions are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomClusters

/-- `CreateCodepointFallbackClusterSources` / repeated `AppendBidiClusterSource`:
    `(offset, advance)` per code point, and the running total. -/
def sources : Rat → List Rat → List (Rat × Rat) × Rat
  | total, [] => ([], total)
  | total, a :: as => let r := sources (total + a) as; ((total, a) :: r.1, r.2)

/-- The total advance is the sum of all advances. -/
theorem sources_total (t : Rat) (as : List Rat) : (sources t as).2 = t + as.sum := by
  induction as generalizing t with
  | nil => simp [sources]; grind
  | cons a as ih => simp only [sources, ih, List.sum_cons]; grind

/-- Each source starts where the previous one ends: offsets are prefix sums. -/
theorem sources_contiguous (t : Rat) (as : List Rat) (i : Nat) (h : i < as.length) :
    ((sources t as).1[i]?) = some (t + (as.take i).sum, as[i]) := by
  induction as generalizing t i with
  | nil => simp at h
  | cons a as ih =>
    cases i with
    | zero => simp [sources]; grind
    | succ k =>
      simp only [sources, List.getElem?_cons_succ, List.take_succ_cons, List.sum_cons, List.getElem_cons_succ]
      rw [ih (t + a) k (by simp at h; omega)]; congr 2; grind

/-- `AppendBidiClusterSource`: the advance is clamped at 0 (missing index → 0). -/
def bidiAdvance (advances : List Rat) (i : Int) : Rat :=
  if 0 ≤ i ∧ i < advances.length then max 0 (advances.getD i.toNat 0) else 0

theorem bidi_advance_nonneg (as : List Rat) (i : Int) : 0 ≤ bidiAdvance as i := by
  unfold bidiAdvance; split <;> grind

/-- `GetNextSvgFontClusterRelativeOffset`: the next placement with text, else the layout advance. -/
def nextOffset (rest : List (Rat × Nat)) (fallback : Rat) : Rat :=
  ((rest.find? (·.2 > 0)).map Prod.fst).getD fallback

theorem next_offset_skips_empty (x : Rat) (rest : List (Rat × Nat)) (f : Rat) :
    nextOffset ((x, 0) :: rest) f = nextOffset rest f := by simp [nextOffset]

/-- `TryCreateSvgFontClusterSources` per glyph: advance to the next glyph with text, clamped. -/
def svgFontAdvance (x next : Rat) : Rat := max 0 (next - x)

theorem svg_font_advance_nonneg (x n : Rat) : 0 ≤ svgFontAdvance x n ∧ (x ≤ n → svgFontAdvance x n = n - x) := by
  unfold svgFontAdvance; constructor
  · grind
  · intro h; grind

/-- `CreateCodepointCharOffsets`: UTF-16 start of each code point plus the end. -/
def charOffsets : Nat → List Nat → List Nat
  | acc, [] => [acc]
  | acc, l :: ls => acc :: charOffsets (acc + l) ls

theorem char_offsets_length (acc : Nat) (ls : List Nat) : (charOffsets acc ls).length = ls.length + 1 := by
  induction ls generalizing acc with
  | nil => rfl
  | cons l ls ih => simp [charOffsets, ih]

theorem char_offsets_last (acc : Nat) (ls : List Nat) : (charOffsets acc ls).getLast? = some (acc + ls.sum) := by
  induction ls generalizing acc with
  | nil => simp [charOffsets]
  | cons l ls ih => simp only [charOffsets, List.getLast?_cons, ih, List.sum_cons]; simp; omega

/-- `GetCodepointIndexFromCharOffset`: a start offset (never the end entry). -/
def indexFromOffset (offs : List Nat) (c : Nat) : Int :=
  match (offs.dropLast).findIdx? (· = c) with | some i => i | none => -1

theorem index_from_offset_not_end : indexFromOffset [0, 1, 3] 3 = -1 ∧ indexFromOffset [0, 1, 3] 1 = 1 := by decide

/-- `GetCodepointBoundaryIndexFromCharOffset`: any boundary, including the end. -/
def boundaryFromOffset (offs : List Nat) (c : Nat) : Int :=
  match offs.findIdx? (· = c) with | some i => i | none => -1

theorem boundary_from_offset_sound (offs : List Nat) (c i : Nat) (h : boundaryFromOffset offs c = i) :
    ∃ hi : i < offs.length, offs[i] = c := by
  unfold boundaryFromOffset at h
  split at h
  · rename_i j hj
    have : j = i := by omega
    subst this
    obtain ⟨hlt, hp, -⟩ := List.findIdx?_eq_some_iff_getElem.mp hj
    exact ⟨hlt, by simpa using hp⟩
  · omega

/-- `TryGetCodepointRange`. -/
def codepointRange (offs : List Nat) (s e : Nat) : Option (Int × Int) :=
  let a := boundaryFromOffset offs s
  let b := boundaryFromOffset offs e
  if 0 ≤ a ∧ a ≤ b ∧ b < offs.length then some (a, b) else none

theorem codepoint_range_ordered (offs : List Nat) (s e : Nat) (a b : Int) (h : codepointRange offs s e = some (a, b)) :
    0 ≤ a ∧ a ≤ b ∧ b < offs.length := by
  unfold codepointRange at h; dsimp only at h; split at h
  · simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨rfl, rfl⟩ := h; assumption
  · simp at h

/-- `ResolvePlainTextDirection`: the first strong direction, else the fallback. -/
def plainDirection (strong : List Int) (fallback : Bool) : Bool :=
  match strong.find? (· ≠ 0) with | some d => decide (d < 0) | none => fallback

theorem plain_direction_first_strong (fb : Bool) :
    plainDirection [0, 1, -1] fb = false ∧ plainDirection [0, -1, 1] fb = true ∧ plainDirection [0, 0] fb = fb := by
  cases fb <;> decide

/-- `HasPlainTextParagraphSeparator`. -/
def hasSeparator (t : List Char) : Bool := t.contains '\n' || t.contains '\r'

theorem separator_vectors : hasSeparator "a\rb".toList = true ∧ hasSeparator "ab".toList = false := by decide

/-- `CreateFallbackClusterSources`: a grapheme cluster's advance is the sum of its code points. -/
def clusterAdvance (advances : List Rat) (first endIdx : Nat) : Rat := ((advances.drop first).take (endIdx - first)).sum

theorem cluster_advances_partition (as : List Rat) (m : Nat) :
    clusterAdvance as 0 m + clusterAdvance as m as.length = as.sum := by
  simp only [clusterAdvance, List.drop_zero, Nat.sub_zero]
  rw [← List.sum_append]
  congr 1
  have : as.length - m = (as.drop m).length := by simp
  rw [this, List.take_length, List.take_append_drop]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.Part05.cs"
  let dom := ["text.InterfaceSVGTextContentElement"]
  [ ⟨``bidi_advance_nonneg, .impl, s, f, "L91-L111", dom, "Bidi cluster sources have non-negative advances."⟩,
    ⟨``plain_direction_first_strong, .impl, s, f, "L113-L131", ["property.direction"], "Plain text direction is the first strong direction."⟩,
    ⟨``separator_vectors, .impl, s, f, "L133-L136", [], "Paragraph separators are LF or CR."⟩,
    ⟨``codepoint_range_ordered, .impl, s, f, "L138-L150", dom, "TryGetCodepointRange yields an ordered in-range pair."⟩,
    ⟨``boundary_from_offset_sound, .impl, s, f, "L152-L163", dom, "Boundary lookups return an index holding the offset."⟩,
    ⟨``svg_font_advance_nonneg, .impl, s, f, "L165-L209", ["element.glyph"], "SVG font cluster advances are distances to the next glyph."⟩,
    ⟨``next_offset_skips_empty, .impl, s, f, "L211-L226", ["element.glyph"], "Glyphs without text are skipped when finding the next offset."⟩,
    ⟨``cluster_advances_partition, .impl, s, f, "L385-L439", dom, "Grapheme cluster advances partition the code point advances."⟩,
    ⟨``sources_total, .impl, s, f, "L441-L455", dom, "Fallback cluster sources add up to the total advance."⟩,
    ⟨``sources_contiguous, .impl, s, f, "L441-L455", dom, "Fallback cluster offsets are prefix sums of the advances."⟩,
    ⟨``char_offsets_length, .impl, s, f, "L457-L469", dom, "There is one char offset per code point plus the end."⟩,
    ⟨``char_offsets_last, .impl, s, f, "L457-L469", dom, "The last char offset is the UTF-16 length."⟩,
    ⟨``index_from_offset_not_end, .impl, s, f, "L471-L482", dom, "The end offset is not a code point start."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDomClusters
