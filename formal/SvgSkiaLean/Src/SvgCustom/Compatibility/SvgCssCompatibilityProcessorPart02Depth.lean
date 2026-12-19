import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart02Depth

/-- Top-level search for `target` outside quotes and parentheses (escapes honoured in quotes);
    shared by `TryFindDeclarationEnd` (`;`) and `TryFindDeclarationSeparator` (`:`). -/
def scanTop (target : Char) : List Char → Option Char → Bool → Nat → Nat → Option Nat
  | [], _, _, _, _ => none
  | c :: r, some q, esc, p, i =>
    if esc then scanTop target r (some q) false p (i + 1)
    else if c = '\\' then scanTop target r (some q) true p (i + 1)
    else if c = q then scanTop target r none false p (i + 1)
    else scanTop target r (some q) false p (i + 1)
  | c :: r, none, _, p, i =>
    if c = '"' ∨ c = '\'' then scanTop target r (some c) false p (i + 1)
    else if c = '(' then scanTop target r none false (p + 1) (i + 1)
    else if c = ')' then scanTop target r none false (p - 1) (i + 1)
    else if c = target ∧ p = 0 then some i
    else scanTop target r none false p (i + 1)

def plain (target : Char) (c : Char) : Prop := c ≠ '"' ∧ c ≠ '\'' ∧ c ≠ '(' ∧ c ≠ ')' ∧ c ≠ target

theorem scan_top_plain (target : Char) (m r : List Char) (i : Nat) (h : ∀ c ∈ m, plain target c)
    (hq : target ≠ '"' ∧ target ≠ '\'' ∧ target ≠ '(' ∧ target ≠ ')') :
    scanTop target (m ++ target :: r) none false 0 i = some (i + m.length) := by
  induction m generalizing i with
  | nil => simp [scanTop, hq.1, hq.2.1, hq.2.2.1, hq.2.2.2]
  | cons c t ih =>
    obtain ⟨h1, h2, h3, h4, h5⟩ := h c List.mem_cons_self
    simp only [List.cons_append, scanTop, h1, h2, or_self, ↓reduceIte, h3, h4, h5, false_and]
    rw [ih (i + 1) (fun x hx => h x (List.mem_cons_of_mem _ hx))]
    simp; omega

/-- `TryFindDeclarationEnd`: a `;` inside a quoted string never ends the declaration. -/
theorem decl_end_skips_quoted (rest : List Char) (p i : Nat) :
    scanTop ';' ('"' :: ';' :: '"' :: rest) none false p i = scanTop ';' rest none false p (i + 3) := by
  simp [scanTop]

/-- `TryFindDeclarationSeparator`: a `:` inside parentheses (e.g. `url(a:b)`) is not the separator. -/
theorem separator_skips_parenthesized (rest : List Char) (i : Nat) :
    scanTop ':' ('(' :: ':' :: ')' :: rest) none false 0 i = scanTop ':' rest none false 0 (i + 3) := by
  simp [scanTop]

/-- `SkipIgnorableDeclarationContent` over lexemes. -/
inductive Lex | ws | semi | comment (closed : Bool) | other (c : Char)

def skipIgnorable : List Lex → Option (List Lex)
  | [] => some []
  | .ws :: r => skipIgnorable r
  | .semi :: r => skipIgnorable r
  | .comment true :: r => skipIgnorable r
  | .comment false :: _ => none
  | l => some l

theorem skip_ignorable_stops_at_content (l : List Lex) (r : List Lex) (h : skipIgnorable l = some r) :
    r = [] ∨ ∃ c t, r = .other c :: t := by
  induction l with
  | nil => simp [skipIgnorable] at h; exact Or.inl h
  | cons x t ih =>
    cases x with
    | ws => exact ih h
    | semi => exact ih h
    | comment b => cases b
                   · simp [skipIgnorable] at h
                   · exact ih h
    | other c => simp [skipIgnorable] at h; exact Or.inr ⟨c, t, h.symm⟩

/-- `TrySkipDeclarationComment`: position just after the closing `*/`. -/
def skipComment : List Char → Nat → Option Nat
  | [], _ => none
  | c :: r, i => if c = '*' ∧ r.head? = some '/' then some (i + 2) else skipComment r (i + 1)

theorem skip_comment_plain (m r : List Char) (i : Nat) (h : '*' ∉ m) :
    skipComment (m ++ '*' :: '/' :: r) i = some (i + m.length + 2) := by
  induction m generalizing i with
  | nil => simp [skipComment]
  | cons c t ih =>
    have hc : c ≠ '*' := fun e => h (e ▸ List.mem_cons_self)
    rw [List.cons_append]
    simp only [skipComment, hc, false_and, ↓reduceIte]
    rw [ih (i + 1) (fun e => h (List.mem_cons_of_mem _ e))]
    simp; omega

theorem skip_comment_unterminated (l : List Char) (i : Nat) (h : '*' ∉ l) : skipComment l i = none := by
  induction l generalizing i with
  | nil => rfl
  | cons c t ih =>
    have hc : c ≠ '*' := fun e => h (e ▸ List.mem_cons_self)
    simp only [skipComment, hc, false_and, ↓reduceIte]
    exact ih _ (fun e => h (List.mem_cons_of_mem _ e))

/-- `NormalizeDeclarationSegment` over lexemes: comments outside strings are dropped. -/
inductive Seg | ch (c : Char) | comment

def normalize (l : List Seg) : List Char := l.filterMap fun | .ch c => some c | .comment => none

theorem normalize_comment_free (cs : List Char) : normalize (cs.map Seg.ch) = cs := by
  induction cs with
  | nil => rfl
  | cons c t ih => simp [normalize] at ih ⊢; exact ih

theorem normalize_drops_comments (a b : List Seg) : normalize (a ++ .comment :: b) = normalize a ++ normalize b := by
  simp [normalize]

/-- `TryTrimDeclarationSegment`. -/
def trimCore (isWs : Char → Bool) (l : List Char) : List Char := ((l.dropWhile isWs).reverse.dropWhile isWs).reverse

def trimSeg (isWs : Char → Bool) (l : List Char) : Option (List Char) :=
  if trimCore isWs l = [] then none else some (trimCore isWs l)

theorem trim_seg_head (isWs : Char → Bool) (l t : List Char) (h : trimSeg isWs l = some t) : t ≠ [] := by
  unfold trimSeg at h
  split at h
  · simp at h
  · rename_i hne; simp only [Option.some.injEq] at h; subst h; exact hne

theorem trim_seg_all_ws (isWs : Char → Bool) (l : List Char) (h : ∀ c ∈ l, isWs c = true) : trimSeg isWs l = none := by
  have : l.dropWhile isWs = [] := by
    induction l with
    | nil => rfl
    | cons c t ih =>
      simp only [List.dropWhile, h c List.mem_cons_self]
      exact ih (fun x hx => h x (List.mem_cons_of_mem _ hx))
  simp [trimSeg, trimCore, this]

/-- `ContainsLinkPseudoClass` over the selector tree. -/
inductive Sel | pseudo (isLink : Bool) | node (parts : List Sel) | other

def containsLink : List Sel → Bool
  | [] => false
  | .pseudo b :: r => b || containsLink r
  | .node ps :: r => containsLink ps || containsLink r
  | .other :: r => containsLink r

theorem contains_link_nested (pre post inner : List Sel) (h : containsLink inner = true) :
    containsLink (pre ++ .node inner :: post) = true := by
  induction pre with
  | nil => simp [containsLink, h]
  | cons x t ih => cases x <;> simp [containsLink, ih]

/-- `ExpandImportedStyles` capacity estimate saturates. -/
def satAdd (cap a b : Nat) : Nat := min (a + b) cap

theorem sat_add_bounded (cap a b : Nat) : satAdd cap a b ≤ cap ∧ (a + b ≤ cap → satAdd cap a b = a + b) := by
  unfold satAdd
  constructor
  · exact Nat.min_le_right _ _
  · intro h; exact Nat.min_eq_left h

/-- `EnumerateExpandedStyleSource`: `@import` is honoured only in the leading section
    (`@charset` keeps it open; any other statement closes it). -/
inductive Stmt | imp (n : Nat) | charset | media | other

def honoredImports : Bool → List Stmt → List Nat
  | _, [] => []
  | l, .imp n :: r => (if l then [n] else []) ++ honoredImports l r
  | l, .charset :: r => honoredImports l r
  | _, .media :: r => honoredImports false r
  | _, .other :: r => honoredImports false r

theorem honored_imports_closed (l : List Stmt) : honoredImports false l = [] := by
  induction l with
  | nil => rfl
  | cons x t ih => cases x <;> simp [honoredImports, ih]

theorem late_imports_ignored (l : List Stmt) (lead : Bool) :
    honoredImports lead (.other :: l) = [] ∧ honoredImports lead (.media :: l) = [] := by
  simp [honoredImports, honored_imports_closed]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor.Part02"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs"
  [ ⟨``scan_top_plain, .impl, s, f, "L16-L86", [], "A declaration ends at the first top-level ';'."⟩,
    ⟨``decl_end_skips_quoted, .impl, s, f, "L16-L86", [], "Quoted ';' never ends a declaration."⟩,
    ⟨``separator_skips_parenthesized, .impl, s, f, "L88-L152", [], "A ':' inside parentheses is not the property separator."⟩,
    ⟨``skip_ignorable_stops_at_content, .impl, s, f, "L154-L180", [], "Skipping stops exactly at declaration content or the end."⟩,
    ⟨``skip_comment_plain, .impl, s, f, "L187-L201", [], "A comment ends just after the first '*/'."⟩,
    ⟨``skip_comment_unterminated, .impl, s, f, "L187-L201", [], "Unterminated comments are reported."⟩,
    ⟨``normalize_comment_free, .impl, s, f, "L203-L266", [], "Comment-free declarations are returned verbatim."⟩,
    ⟨``normalize_drops_comments, .impl, s, f, "L203-L266", [], "Comments outside strings are removed."⟩,
    ⟨``trim_seg_head, .impl, s, f, "L268-L303", [], "Trimmed declaration segments are non-empty."⟩,
    ⟨``trim_seg_all_ws, .impl, s, f, "L268-L303", [], "All-whitespace segments trim to nothing."⟩,
    ⟨``contains_link_nested, .impl, s, f, "L366-L409", [], ":link anywhere inside a selector is detected."⟩,
    ⟨``sat_add_bounded, .impl, s, f, "L411-L434", [], "The stylesheet capacity estimate saturates instead of overflowing."⟩,
    ⟨``honored_imports_closed, .impl, s, f, "L463-L551", [], "Once the leading section closes no @import is honoured."⟩,
    ⟨``late_imports_ignored, .impl, s, f, "L463-L551", [], "Rules and @media close the @import section."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart02Depth
