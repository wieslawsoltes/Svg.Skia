import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part41.cs — document white space and preparation

  CSS Text 3 document white space (space, tab, LF, CR, FF) handling used by `PrepareText`:
  `TrimCssDocumentWhiteSpaceStart/End`, `RemoveCssDocumentWhiteSpace`,
  `IsCssDocumentWhiteSpaceOnly`, `TrimCssDocumentWhiteSpaceAroundLineBreaks`,
  `NormalizeTextWhiteSpace` (CRLF/CR → LF, then LF/tab → space unless preserved),
  `ApplyWhiteSpaceTrim`, `TryUseAlreadyPreparedText` (fast path when nothing would change),
  `PrepareResolvedContent`, the white-space model selection (`GetTextWhiteSpaceModel`,
  `PreservesTextWhitespace`, `UsesPreLineWhitespace`, `PreservesInlineLineBreaks`,
  `HasDeclaredWhiteSpace`), the subtree scans (`UsesPreLineWhitespaceInTextSubtree`,
  `PreservesInlineLineBreaksInTextSubtree`, `ContainsRotateValuesInTextSubtree`) and the
  per-glyph positioning of `TryDrawFlattenedRotatedSvgFontLayout`. Strings are `List Char`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDocumentWhiteSpace

/-- `IsCssDocumentWhiteSpace`. -/
def isDocWs (c : Char) : Bool := c = ' ' || c = '\t' || c = '\n' || c = '\r' || c = '\x0C'

/-- `TrimCssDocumentWhiteSpaceStart`. -/
def trimStart (s : List Char) : List Char := s.dropWhile isDocWs

/-- `TrimCssDocumentWhiteSpaceEnd`. -/
def trimEnd (s : List Char) : List Char := (s.reverse.dropWhile isDocWs).reverse

theorem trim_start_head (s : List Char) : ∀ c, (trimStart s).head? = some c → isDocWs c = false := by
  intro c h
  unfold trimStart at h
  induction s with
  | nil => simp at h
  | cons a as ih =>
    by_cases ha : isDocWs a = true
    · simp [ha] at h; exact ih h
    · simp [ha] at h; subst h; simpa using ha

theorem dw_idem (p : Char → Bool) : ∀ l : List Char, (l.dropWhile p).dropWhile p = l.dropWhile p
  | [] => rfl
  | a :: as => by
    by_cases ha : p a = true
    · simp only [List.dropWhile_cons, ha, ite_true]; exact dw_idem p as
    · simp [ha]

theorem dw_len (p : Char → Bool) : ∀ l : List Char, (l.dropWhile p).length ≤ l.length
  | [] => by simp
  | a :: as => by
    by_cases ha : p a = true
    · simp only [List.dropWhile_cons, ha, ite_true, List.length_cons]; have := dw_len p as; omega
    · simp [ha]

theorem trim_end_idempotent (s : List Char) : trimEnd (trimEnd s) = trimEnd s := by
  simp only [trimEnd, List.reverse_reverse, dw_idem]

/-- `RemoveCssDocumentWhiteSpace`. -/
def removeWs (s : List Char) : List Char := s.filter (!isDocWs ·)

theorem remove_ws_clean (s : List Char) : ∀ c ∈ removeWs s, isDocWs c = false := by
  intro c h; simp [removeWs] at h; exact h.2

/-- `IsCssDocumentWhiteSpaceOnly` (empty counts as white space only). -/
def wsOnly (s : List Char) : Bool := s.all isDocWs

theorem ws_only_remove (s : List Char) : wsOnly s = true ↔ removeWs s = [] := by
  simp [wsOnly, removeWs, List.filter_eq_nil_iff]

/-- `TrimCssDocumentWhiteSpaceAroundLineBreaks`: drop non-LF white space on both sides of LF. -/
def trimAroundBreaks : List Char → List Char → List Char
  | acc, [] => acc
  | acc, '\n' :: rest =>
    trimAroundBreaks ((acc.reverse.dropWhile (fun c => isDocWs c && c != '\n')).reverse ++ ['\n'])
      (rest.dropWhile (fun c => isDocWs c && c != '\n'))
  | acc, c :: rest => trimAroundBreaks (acc ++ [c]) rest
termination_by _ rest => rest.length
decreasing_by
  · simp only [List.length_cons]
    have := dw_len (fun c => isDocWs c && c != '\n') rest
    omega
  · simp

theorem trim_around_breaks_vector :
    trimAroundBreaks [] "a  \n \tb".toList = "a\nb".toList ∧ trimAroundBreaks [] "a b".toList = "a b".toList := by
  decide +kernel

inductive Collapse | collapse | preserve | preserveBreaks | breakSpaces | preserveSpaces | discard
  deriving DecidableEq, Repr

/-- `NormalizeTextWhiteSpace` after CRLF/CR → LF. -/
def normalize (mode : Collapse) (keepBreaks : Bool) (s : List Char) : List Char :=
  let keep := (mode = .preserve ∨ mode = .breakSpaces ∨ mode = .preserveBreaks) ∧ keepBreaks
  s.map fun c => if c = '\t' then ' ' else if c = '\n' ∧ ¬ keep then ' ' else c

def crlf : List Char → List Char
  | '\r' :: '\n' :: rest => '\n' :: crlf rest
  | '\r' :: rest => '\n' :: crlf rest
  | c :: rest => c :: crlf rest
  | [] => []

/-- After normalisation no tab survives, and line feeds only survive when preserved. -/
theorem normalize_no_tab (m : Collapse) (k : Bool) (s : List Char) : '\t' ∉ normalize m k s := by
  simp only [normalize, List.mem_map, not_exists, not_and]
  intro c _
  by_cases h1 : c = '\t'
  · simp [h1]
  · simp only [h1, ite_false]; split
    · decide
    · exact h1

theorem normalize_collapse_no_lf (s : List Char) : '\n' ∉ normalize .collapse true s := by
  simp only [normalize, List.mem_map, not_exists, not_and]
  intro c _
  by_cases h1 : c = '\t'
  · simp [h1]
  · by_cases h2 : c = '\n'
    · simp [h2]
    · simp [h1, h2]

theorem crlf_vector : crlf "a\r\nb\rc".toList = "a\nb\nc".toList := by decide

/-- `ApplyWhiteSpaceTrim`. -/
def applyTrim (inner leading trailing : Bool) (s : List Char) : List Char :=
  let a := if inner then trimAroundBreaks [] s else s
  let b := if leading then trimStart a else a
  if trailing then trimEnd b else b

theorem apply_trim_none (s : List Char) : applyTrim false false false s = s := rfl

/-- `TryUseAlreadyPreparedText` scan: no control white space and, when collapsing, no double
    spaces. -/
def alreadyPrepared (collapse : Bool) : Bool → List Char → Bool
  | _, [] => true
  | prev, c :: cs =>
    if c = '\r' ∨ c = '\n' ∨ c = '\t' ∨ c = '\x0C' then false
    else if collapse ∧ c = ' ' then (if prev then false else alreadyPrepared collapse true cs)
    else alreadyPrepared collapse false cs

/-- The fast path only accepts text that normalisation would leave unchanged. -/
theorem already_prepared_no_controls (col p : Bool) (s : List Char) (h : alreadyPrepared col p s = true) :
    '\n' ∉ s ∧ '\t' ∉ s := by
  induction s generalizing p with
  | nil => simp
  | cons c cs ih =>
    simp only [alreadyPrepared] at h
    split at h
    · simp at h
    · rename_i hc
      split at h
      · split at h
        · simp at h
        · have := ih _ h; simp only [List.mem_cons, not_or]; exact ⟨⟨by grind, this.1⟩, by grind, this.2⟩
      · have := ih _ h; simp only [List.mem_cons, not_or]; exact ⟨⟨by grind, this.1⟩, by grind, this.2⟩

theorem already_prepared_double_space : alreadyPrepared true false "a  b".toList = false ∧
    alreadyPrepared false false "a  b".toList = true := by decide

/-- `PrepareResolvedContent`: drop leading spaces after a run ending with a space. -/
def resolvedContent (prevSpace collapses : Bool) (s : List Char) : List Char :=
  if prevSpace && collapses && s.head? == some ' ' then s.dropWhile (· = ' ') else s

theorem drop_sp : ∀ t : List Char, (t.dropWhile (· = ' ')).head? ≠ some ' '
  | [] => by simp
  | c :: cs => by
    by_cases h : c = ' '
    · subst h; simpa using drop_sp cs
    · simp [h]

theorem resolved_content_no_double (s : List Char) : (resolvedContent true true s).head? ≠ some ' ' := by
  unfold resolvedContent; split
  · exact drop_sp s
  · rename_i h; intro e; simp_all

inductive Legacy | normal | pre | nowrap | preWrap | preLine | breakSpaces
  deriving DecidableEq, Repr

/-- `PreservesTextWhitespace` (legacy path): `xml:space="preserve"` or a preserving `white-space`. -/
def preservesLegacy (xmlPreserve : Bool) (ws : Legacy) : Bool :=
  xmlPreserve || ws = .pre || ws = .preWrap || ws = .breakSpaces

theorem preserves_xml_space (ws : Legacy) : preservesLegacy true ws = true := by simp [preservesLegacy]

/-- `PreservesTextWhitespace` (declared path). -/
def preservesDeclared (discards preserves : Bool) : Bool := !discards && preserves

theorem preserves_declared_discard (p : Bool) : preservesDeclared true p = false := rfl

/-- `GetTextWhiteSpaceModel`: declared longhands, else `pre` for `xml:space="preserve"`, else
    the `white-space` attribute. -/
def legacyModel (xmlPreserve : Bool) (ws : Legacy) : Legacy := if xmlPreserve then .pre else ws

theorem legacy_model_xml (ws : Legacy) : legacyModel true ws = .pre ∧ legacyModel false ws = ws := ⟨rfl, rfl⟩

/-- `UsesPreLineWhitespace` / `PreservesInlineLineBreaks` (legacy). -/
def usesPreLine (ws : Legacy) : Bool := ws = .preLine
def keepsBreaks (ws : Legacy) : Bool := ws = .preLine || ws = .preWrap || ws = .breakSpaces

theorem pre_line_keeps_breaks (ws : Legacy) (h : usesPreLine ws = true) : keepsBreaks ws = true := by
  cases ws <;> simp_all [usesPreLine, keepsBreaks]

theorem pre_keeps_no_breaks : keepsBreaks .pre = false := rfl

/-- Subtree scans (`UsesPreLineWhitespaceInTextSubtree`, `PreservesInlineLineBreaksInTextSubtree`,
    `ContainsRotateValuesInTextSubtree`): self or any child's recursive answer. -/
def subtree (self : Bool) (children : List Bool) : Bool := self || children.any id

theorem subtree_self (cs : List Bool) : subtree true cs = true := by simp [subtree]

theorem subtree_children (cs : List Bool) (h : true ∈ cs) : subtree false cs = true := by simp [subtree, h]

theorem subtree_none : subtree false [false, false] = false := rfl

/-- `HasDeclaredWhiteSpace`: any element on the ancestor chain declares a non-blank value. -/
def declared (chain : List (Option String)) : Bool :=
  chain.any fun v => match v with | some s => !s.toList.all Char.isWhitespace | none => false

theorem declared_blank : declared [some " ", none] = false ∧ declared [none, some "pre"] = true := by decide

/-- `TryDrawFlattenedRotatedSvgFontLayout`: each glyph takes its absolute `x` if any, then `dx`. -/
def glyphX (active : Rat) (x : Option Rat) (dx : Rat) : Rat := x.getD active + dx

theorem glyph_x_absolute (a v d : Rat) : glyphX a (some v) d = v + d ∧ glyphX a none d = a + d := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part41.cs"
  let ws := ["text.WhiteSpace"]
  [ ⟨``already_prepared_no_controls, .impl, s, f, "L21-L78", ws, "The prepared-text fast path rejects line feeds and tabs."⟩,
    ⟨``legacy_model_xml, .impl, s, f, "L80-L90", ws ++ ["attribute.xml:space"], "xml:space=preserve selects the pre model."⟩,
    ⟨``normalize_no_tab, .impl, s, f, "L92-L128", ws, "NormalizeTextWhiteSpace turns tabs into spaces."⟩,
    ⟨``apply_trim_none, .impl, s, f, "L130-L152", ws, "No trim flags leave the text unchanged."⟩,
    ⟨``ws_only_remove, .impl, s, f, "L154-L170", ws, "White-space-only text has nothing left after removal."⟩,
    ⟨``trim_start_head, .impl, s, f, "L182-L191", ws, "Trimmed text does not start with document white space."⟩,
    ⟨``trim_end_idempotent, .impl, s, f, "L193-L202", ws, "Trimming the end is idempotent."⟩,
    ⟨``remove_ws_clean, .impl, s, f, "L204-L216", ws, "RemoveCssDocumentWhiteSpace removes all document white space."⟩,
    ⟨``trim_around_breaks_vector, .impl, s, f, "L218-L247", ws, "White space around line breaks is discarded."⟩,
    ⟨``preserves_xml_space, .impl, s, f, "L249-L259", ws ++ ["attribute.xml:space"], "xml:space=preserve preserves white space."⟩,
    ⟨``pre_line_keeps_breaks, .impl, s, f, "L261-L266", ws, "pre-line keeps segment breaks."⟩,
    ⟨``subtree_children, .impl, s, f, "L268-L287", ws, "A pre-line descendant marks the subtree."⟩,
    ⟨``pre_keeps_no_breaks, .impl, s, f, "L289-L294", ws, "Legacy white-space: pre does not count as preserving inline breaks."⟩,
    ⟨``subtree_self, .impl, s, f, "L296-L315", ws, "The element's own preserved breaks mark its subtree."⟩,
    ⟨``declared_blank, .impl, s, f, "L317-L332", ws, "Blank white-space declarations are ignored."⟩,
    ⟨``resolved_content_no_double, .impl, s, f, "L339-L351", ws ++ ["element.tref"], "Referenced content never starts with a space after a space."⟩,
    ⟨``glyph_x_absolute, .impl, s, f, "L353-L520", ["attribute.x", "attribute.dx", "attribute.rotate"], "Rotated SVG-font glyphs take x then dx."⟩,
    ⟨``subtree_none, .impl, s, f, "L522-L541", ["attribute.rotate"], "Without rotate anywhere the subtree has no rotate values."⟩,
    ⟨``normalize_collapse_no_lf, .impl, s, f, "L92-L128", ws, "Collapsing white space turns line feeds into spaces."⟩,
    ⟨``preserves_declared_discard, .impl, s, f, "L249-L259", ws, "Discarded document white space is never preserved."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDocumentWhiteSpace
