import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — inline `style` scanning

  `TryFindInlineStyleDeclarationEnd` / `TryFindInlineStyleDeclarationSeparator` share one scanner:
  a `;` (resp. `:`) only terminates at parenthesis depth 0, outside quotes and not escaped.
  `TryGetInlineStyleDeclarationValue` keeps the *last* matching declaration (CSS: later
  declarations win) and gives up on a malformed declaration (unbalanced quote/parenthesis).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInlineStyle

structure St where
  quote : Option Char
  esc : Bool
  depth : Nat
  deriving DecidableEq, Repr

def St.init : St := ⟨none, false, 0⟩

/-- The shared loop: `.inl i` = target found at index `i`, `.inr st` = end of text reached. -/
def findTop (target : Char) : St → Nat → List Char → Nat ⊕ St
  | st, _, [] => .inr st
  | st, i, c :: cs =>
    if st.esc then findTop target { st with esc := false } (i + 1) cs
    else if c = '\\' then findTop target { st with esc := true } (i + 1) cs
    else match st.quote with
      | some q => findTop target { st with quote := if c = q then none else some q } (i + 1) cs
      | none =>
        if c = '"' ∨ c = '\'' then findTop target { st with quote := some c } (i + 1) cs
        else if c = '(' then findTop target { st with depth := st.depth + 1 } (i + 1) cs
        else if c = ')' ∧ 0 < st.depth then findTop target { st with depth := st.depth - 1 } (i + 1) cs
        else if c = target ∧ st.depth = 0 then .inl i
        else findTop target st (i + 1) cs

/-- `TryFindInlineStyleDeclarationEnd`: `(end, ok)`. -/
def declarationEnd (s : List Char) : Nat × Bool :=
  match findTop ';' St.init 0 s with
  | .inl i => (i, true)
  | .inr st => (s.length, st.quote.isNone && st.depth == 0)

/-- `TryFindInlineStyleDeclarationSeparator`. -/
def separator (s : List Char) : Option Nat :=
  match findTop ':' St.init 0 s with
  | .inl i => some i
  | .inr _ => none

/-- A reported terminator really is the target character, at or after the start index. -/
theorem find_top_hits_target (t : Char) : ∀ (l : List Char) (st : St) (i j : Nat),
    findTop t st i l = .inl j → i ≤ j ∧ l[j - i]? = some t := by
  intro l
  induction l with
  | nil => intro st i j h; simp [findTop] at h
  | cons c cs ih =>
    intro st i j h
    have step : ∀ st', findTop t st' (i + 1) cs = .inl j → i ≤ j ∧ (c :: cs)[j - i]? = some t := by
      intro st' h'
      obtain ⟨h1, h2⟩ := ih st' (i + 1) j h'
      refine ⟨by omega, ?_⟩
      have : j - i = (j - (i + 1)) + 1 := by omega
      rw [this]; simpa using h2
    simp only [findTop] at h
    split at h
    · exact step _ h
    · split at h
      · exact step _ h
      · split at h
        · exact step _ h
        · split at h
          · exact step _ h
          · split at h
            · exact step _ h
            · split at h
              · exact step _ h
              · split at h
                · rename_i hc
                  simp only [Sum.inl.injEq] at h
                  subst h
                  simp [hc.1]
                · exact step _ h

theorem separator_is_colon (s : List Char) (i : Nat) (h : separator s = some i) : s[i]? = some ':' := by
  unfold separator at h
  split at h
  · rename_i j hj
    simp only [Option.some.injEq] at h
    subst h
    simpa using (find_top_hits_target ':' s St.init 0 j hj).2
  · simp at h

theorem declaration_end_is_semicolon (s : List Char) (i : Nat) (h : declarationEnd s = (i, true))
    (hlt : i < s.length) : s[i]? = some ';' := by
  unfold declarationEnd at h
  split at h
  · rename_i j hj
    simp only [Prod.mk.injEq] at h
    obtain ⟨rfl, -⟩ := h
    simpa using (find_top_hits_target ';' s St.init 0 j hj).2
  · simp only [Prod.mk.injEq] at h; omega

/-- Quoted, parenthesised and escaped `;`/`:` do not split declarations; unbalanced text fails. -/
theorem scanner_vectors :
    declarationEnd "filter:url(a;b);x".toList = (15, true) ∧
    declarationEnd "a:'x;y';b".toList = (7, true) ∧
    declarationEnd "a:\\;b".toList = (5, true) ∧
    declarationEnd "a:'open".toList = (7, false) ∧
    separator "url(a:b)".toList = none ∧ separator "filter : x".toList = some 7 := by
  decide

/-! ## `TryGetInlineStyleDeclarationValue` -/

/-- A scanned declaration: name/value split at the separator, no separator, or a malformed tail. -/
inductive Decl
  | ok (name value : String)
  | noColon
  | bad

def lower (s : String) : String := s.map Char.toLower

def inlineValue (prop : String) : Option String → List Decl → Option String
  | acc, [] => acc
  | _, .bad :: _ => none
  | acc, .noColon :: rest => inlineValue prop acc rest
  | acc, .ok n v :: rest => inlineValue prop (if lower n = lower prop then some v else acc) rest

/-- The last matching declaration wins (names compared case-insensitively). -/
theorem last_declaration_wins (p n v : String) (h : lower n = lower p) :
    ∀ (ds : List Decl) (acc : Option String), (∀ d ∈ ds, d ≠ .bad) →
      inlineValue p acc (ds ++ [.ok n v]) = some v := by
  intro ds
  induction ds with
  | nil => intro acc _; simp [inlineValue, h]
  | cons d rest ih =>
    intro acc hd
    have hr : ∀ d ∈ rest, d ≠ .bad := fun x hx => hd x (List.mem_cons_of_mem _ hx)
    cases d with
    | ok n' v' => exact ih _ hr
    | noColon => exact ih _ hr
    | bad => exact absurd rfl (hd .bad List.mem_cons_self)

/-- A malformed declaration aborts the lookup, whatever was found before it. -/
theorem malformed_aborts (p : String) (acc : Option String) (pre post : List Decl) (hpre : ∀ d ∈ pre, d ≠ .bad) :
    inlineValue p acc (pre ++ .bad :: post) = none := by
  induction pre generalizing acc with
  | nil => rfl
  | cons d rest ih =>
    have hr : ∀ d ∈ rest, d ≠ .bad := fun x hx => hpre x (List.mem_cons_of_mem _ hx)
    cases d with
    | ok n v => exact ih _ hr
    | noColon => exact ih _ hr
    | bad => exact absurd rfl (hpre .bad List.mem_cons_self)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``declaration_end_is_semicolon, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L245-L302", ["attribute.style"],
      "A declaration ends only at a semicolon character."⟩,
    ⟨``scanner_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L245-L302", ["attribute.style"],
      "Quoted, parenthesised and escaped semicolons do not end a declaration; unbalanced quotes fail."⟩,
    ⟨``separator_is_colon, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L304-L361", ["attribute.style"],
      "The name/value separator found is always a colon at top level."⟩,
    ⟨``find_top_hits_target, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L304-L361", [],
      "The shared top-level scanner reports the index of a target character at or after the start."⟩,
    ⟨``last_declaration_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L210-L243", ["attribute.style"],
      "The last inline declaration of the property wins (case-insensitive names)."⟩,
    ⟨``malformed_aborts, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L210-L243", ["attribute.style"],
      "A malformed inline declaration aborts the lookup."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInlineStyle
