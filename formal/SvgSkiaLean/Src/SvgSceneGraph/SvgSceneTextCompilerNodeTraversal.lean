import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part07.cs / Part08.cs / Part09.cs / Part12.cs — text node traversal

  The per-node state machine shared by `AppendTextClipPathNodes` (clip path),
  `DrawTextNodes` (drawing) and `MeasureTextNodes` (bounds): a character-data node is prepared,
  a leading space is dropped after a run that ended with a space (`CollapsesTextWhitespace`), a
  collapsed whitespace-only node between renderable content becomes one space, the first run
  takes the first `x`/`dx`, every rendered run advances the cursor and clears
  `useInitialPosition`/`trimLeadingWhitespace`. `AppendTextClipPathBase` shifts by the baseline
  shift locally and removes it again. The neighbour scans (`HasRenderableTextContentBefore/After`,
  `HasRenderableTextBaseSibling`, `ShouldSuppressInlineTextReferenceContent`,
  `HasInlineTextReferenceFallbackContent`) run over an abstract node list. Text advances
  (`MeasureTextStringBounds`) are an opaque function.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerNodeTraversal

/-- A content node: character data (`blank` = `IsNullOrWhiteSpace(Content)`), a text element
    (`renderable` = `CanRenderTextSubtree`, `count` = `CountRenderedTextCodepoints`), or another
    element. -/
inductive Node
  | chars (blank : Bool)
  | textBase (renderable : Bool) (count : Nat)
  | element (blank : Bool)
  deriving DecidableEq, Repr

/-- The per-node test of `HasRenderableTextContentBefore/After`. -/
def renders : Node → Bool
  | .textBase r c => r && decide (c > 0)
  | .chars b | .element b => !b

/-- `HasRenderableTextContentBefore` (scan `index-1 … 0`). -/
def renderableBefore (ns : List Node) (i : Nat) : Bool := (ns.take i).any renders
/-- `HasRenderableTextContentAfter` (scan `index+1 …`). -/
def renderableAfter (ns : List Node) (i : Nat) : Bool := (ns.drop (i + 1)).any renders

theorem renderable_before_iff (ns : List Node) (i : Nat) :
    renderableBefore ns i = true ↔ ∃ j, ∃ h : j < ns.length, j < i ∧ renders ns[j] = true := by
  simp only [renderableBefore, List.any_eq_true, List.mem_iff_getElem, List.getElem_take, List.length_take]
  constructor
  · rintro ⟨n, ⟨j, hj, rfl⟩, hr⟩; exact ⟨j, by omega, by omega, hr⟩
  · rintro ⟨j, hj, hji, hr⟩; exact ⟨_, ⟨j, by omega, rfl⟩, hr⟩

theorem renderable_after_iff (ns : List Node) (i : Nat) :
    renderableAfter ns i = true ↔ ∃ j, ∃ h : j < ns.length, i < j ∧ renders ns[j] = true := by
  simp only [renderableAfter, List.any_eq_true, List.mem_iff_getElem, List.getElem_drop, List.length_drop]
  constructor
  · rintro ⟨n, ⟨j, hj, rfl⟩, hr⟩; exact ⟨i + 1 + j, by omega, by omega, hr⟩
  · rintro ⟨j, hj, hij, hr⟩; exact ⟨_, ⟨j - (i + 1), by omega, rfl⟩, by grind⟩

/-- `HasRenderableTextBaseSibling`: the first non-blank neighbour decides; blank character data
    is skipped. -/
def firstSibling : List Node → Bool
  | [] => false
  | .textBase r _ :: _ => r
  | .chars b :: rest | .element b :: rest => if b then firstSibling rest else false

def siblingAfter (ns : List Node) (i : Nat) : Bool := firstSibling (ns.drop (i + 1))
def siblingBefore (ns : List Node) (i : Nat) : Bool := firstSibling (ns.take i).reverse

/-- A sibling only counts if it is a text element and every node in between is blank. -/
theorem first_sibling_true : ∀ (ns : List Node), firstSibling ns = true →
    ∃ pre r c rest, ns = pre ++ .textBase r c :: rest ∧ r = true ∧
      ∀ n ∈ pre, n = .chars true ∨ n = .element true
  | [], h => by simp [firstSibling] at h
  | .textBase r c :: rest, h => ⟨[], r, c, rest, rfl, h, by simp⟩
  | .chars b :: rest, h => by
    cases b <;> simp only [firstSibling, ite_true, ite_false, Bool.false_eq_true] at h
    obtain ⟨pre, r, c, rs, he, hr, hp⟩ := first_sibling_true rest h
    refine ⟨.chars true :: pre, r, c, rs, by simp [he], hr, ?_⟩
    simp only [List.mem_cons, forall_eq_or_imp]; exact ⟨by simp, hp⟩
  | .element b :: rest, h => by
    cases b <;> simp only [firstSibling, ite_true, ite_false, Bool.false_eq_true] at h
    obtain ⟨pre, r, c, rs, he, hr, hp⟩ := first_sibling_true rest h
    refine ⟨.element true :: pre, r, c, rs, by simp [he], hr, ?_⟩
    simp only [List.mem_cons, forall_eq_or_imp]; exact ⟨by simp, hp⟩

/-- `HasInlineTextReferenceFallbackContent`: an element child or non-blank character data. -/
def refFallback (children : List Node) : Bool :=
  children.any fun | .element _ => true | .chars b => !b | .textBase _ _ => true

/-- `ShouldSuppressInlineTextReferenceContent`: a `tref` with its own fallback content between
    renderable content is suppressed. -/
def suppressRef (isRef : Bool) (children : List Node) (ns : List Node) (i : Nat) : Bool :=
  isRef && refFallback children && renderableBefore ns i && renderableAfter ns i

/-- The first node is never suppressed (nothing renders before it), nor is the last. -/
theorem suppress_ref_needs_neighbours (b : Bool) (cs ns : List Node) :
    suppressRef b cs ns 0 = false ∧ suppressRef b cs ns (ns.length - 1) = false := by
  constructor
  · simp [suppressRef, renderableBefore]
  · have : ns.drop (ns.length - 1 + 1) = [] := by simp; omega
    simp [suppressRef, renderableAfter, this]

theorem ref_fallback_blank_text (n : Nat) :
    refFallback (List.replicate n (.chars true)) = false ∧ refFallback [.chars true, .element true] = true := by
  constructor
  · induction n with
    | zero => rfl
    | succ n ih => simp_all [refFallback, List.replicate_succ]
  · rfl

/-- The leading-space collapse after a run that ended with a space. -/
def collapseLead (prevSpace collapses : Bool) (t : List Char) : List Char :=
  if prevSpace && collapses && t.head? == some ' ' then t.dropWhile (· == ' ') else t

/-- A whitespace-only node between renderable content collapses to one space. -/
def bridge (t : List Char) (rawBlank collapses prevSpace before after : Bool) : List Char :=
  if t.isEmpty && !rawBlank && collapses && !prevSpace && before && after then [' '] else t

theorem drop_spaces_head : ∀ (t : List Char), (t.dropWhile (· == ' ')).head? ≠ some ' '
  | [] => by simp
  | c :: cs => by
    by_cases h : c = ' '
    · subst h; simpa using drop_spaces_head cs
    · simp [h]

/-- No double space across node boundaries: after a trailing space, the next run never starts
    with a space when white space collapses. -/
theorem collapse_no_double_space (t : List Char) :
    (collapseLead true true t).head? ≠ some ' ' := by
  unfold collapseLead
  split
  · exact drop_spaces_head t
  · rename_i h; intro e; simp [e] at h

theorem bridge_inserts_one_space (t : List Char) (rb c p b a : Bool) (h : bridge t rb c p b a ≠ t) :
    t = [] ∧ bridge t rb c p b a = [' '] ∧ b = true ∧ a = true ∧ p = false := by
  unfold bridge at h ⊢
  split at h
  · rename_i hc; simp_all
  · exact absurd rfl h

/-- The traversal cursor state. -/
structure St where
  x : Rat
  useInitial : Bool
  trim : Bool
  prevSpace : Bool
  deriving DecidableEq, Repr

/-- The first rendered run starts at the first `x` (if any) plus the first `dx`; later runs
    continue from the cursor. -/
def startX (useInitial : Bool) (xs dxs : List Rat) (cur : Rat) : Rat :=
  (match useInitial, xs with | true, x :: _ => x | _, _ => cur) +
  (match useInitial, dxs with | true, d :: _ => d | _, _ => 0)

/-- One character-data node (non-positioned path); `visible` is the `DrawTextNodes`-only
    `IsValidFill || IsValidStroke` test (always true when measuring or clipping). -/
def textStep (adv : List Char → Rat) (xs dxs : List Rat) (visible : Bool) (t : List Char) (s : St) : St :=
  if !visible || t.isEmpty then s
  else { x := startX s.useInitial xs dxs s.x + adv t, useInitial := false, trim := false,
         prevSpace := t.getLast? == some ' ' }

/-- After a rendered run, positioning attributes no longer apply and leading white space is
    kept; a later run continues exactly from the cursor (only the first run takes `x`/`dx`). -/
theorem text_step_continues (adv : List Char → Rat) (xs dxs : List Rat) (t u : List Char) (s : St)
    (ht : t ≠ []) (hu : u ≠ []) :
    let s1 := textStep adv xs dxs true t s
    s1.useInitial = false ∧ s1.trim = false ∧ (textStep adv xs dxs true u s1).x = s1.x + adv u := by
  have h1 : t.isEmpty = false := by cases t <;> simp_all
  have h2 : u.isEmpty = false := by cases u <;> simp_all
  simp only [textStep, Bool.not_true, Bool.false_or, h1, h2, Bool.false_eq_true, ite_false, startX, true_and]
  grind

/-- DEFECT: `DrawTextNodes` skips a character-data node without a valid fill and stroke without
    advancing the cursor, while `MeasureTextNodes` and `AppendTextClipPathNodes` advance it. In
    `<text fill="none">ab<tspan fill="black">cd</tspan></text>` the visible `cd` is drawn where the
    invisible `ab` starts, not after it (SVG 1.1 §10: painting does not affect layout). -/
theorem defect_invisible_text_not_advanced (adv : List Char → Rat) (t : List Char) (s : St)
    (ht : t ≠ []) (hadv : adv t ≠ 0) (hs : s.useInitial = false) :
    (textStep adv [] [] false t s).x ≠ (textStep adv [] [] true t s).x := by
  have h1 : t.isEmpty = false := by cases t <;> simp_all
  simp only [textStep, Bool.not_false, Bool.true_or, ite_true, Bool.not_true, Bool.false_or, h1,
    startX, hs]
  intro e; apply hadv; grind

/-- `AppendTextClipPathBase`: the baseline shift moves the subtree but not the outer cursor. -/
def clipBase (shift : Rat) (body : Rat → Rat) (cur : Rat) : Rat := body (cur + shift) - shift

theorem clip_base_shift_cancels (shift d cur : Rat) :
    clipBase shift (fun x => x + d) cur = cur + d := by
  simp only [clipBase]; grind

/-- The `tspan` case: a child trims leading white space when the parent still trims, the
    previous run ended with a space, or the child starts a new positioned chunk. -/
def childTrim (trim prevSpace startsChunk : Bool) : Bool := trim || prevSpace || startsChunk

theorem child_trim_after_space (t c : Bool) : childTrim t true c = true := by
  cases t <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``collapse_no_double_space, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part07.cs", "L21-L290",
      ["text.WhiteSpace", "attribute.xml:space"],
      "AppendTextClipPathNodes never emits a leading space after a run that ended with a space."⟩,
    ⟨``clip_base_shift_cancels, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part07.cs", "L292-L338",
      ["property.baseline-shift"], "AppendTextClipPathBase removes its baseline shift from the outer cursor."⟩,
    ⟨``defect_invisible_text_not_advanced, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part08.cs", "L21-L402",
      ["text.TextLayoutIntroduction"],
      "DEFECT: DrawTextNodes does not advance past text without valid fill/stroke, unlike measuring."⟩,
    ⟨``renderable_before_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part08.cs", "L575-L596", [],
      "HasRenderableTextContentBefore finds a renderable node strictly before the index."⟩,
    ⟨``renderable_after_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L21-L42", [],
      "HasRenderableTextContentAfter finds a renderable node strictly after the index."⟩,
    ⟨``suppress_ref_needs_neighbours, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L44-L50",
      ["element.tref"], "A tref is only suppressed between renderable content."⟩,
    ⟨``ref_fallback_blank_text, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L52-L68",
      ["element.tref"], "Blank character data is not tref fallback content; elements are."⟩,
    ⟨``first_sibling_true, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs", "L75-L91", [],
      "HasRenderableTextBaseSibling only skips blank nodes before a renderable text element."⟩,
    ⟨``text_step_continues, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part12.cs", "L340-L567",
      ["text.TextLayoutIntroduction", "attribute.x", "attribute.dx"],
      "MeasureTextNodes: only the first run takes x/dx; later runs continue from the cursor."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerNodeTraversal
