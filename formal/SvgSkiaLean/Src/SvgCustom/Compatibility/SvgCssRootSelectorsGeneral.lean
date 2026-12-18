import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRootSelectors
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationScanning

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs — general laws of root selectors and rules

  Quantified companions of `SvgCssRootSelectors` and `SvgCssDeclarationScanning`:
  * a root selector's suffix is exactly the text after the root keyword, and a suffix of plain
    selector characters is always simple;
  * identifiers, attribute names, rule selectors and declaration names are never empty, and
    identifier reading splits its input without loss;
  * the top-level block scan returns the scanned prefix extended, never shortened;
  * unquoting never lengthens a value;
  * custom and raw static property collections keep only the requested names, and the raw static
    names are exactly the sixteen geometry and transform properties.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRootSelectorsGeneral

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning (isIdentChar trim trySkipComment skipQuotedTail)
open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRootSelectors
open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationScanning (readDecl rawNames isRawName collect isCustom)

/-! ## Selectors -/

theorem root_suffix_sound (root sel s : List Char) (h : rootSuffix root sel = some s) : s = sel.drop root.length := by
  unfold rootSuffix at h
  split at h
  · simp at h
  · dsimp only at h
    split at h <;> (try split at h) <;> simp_all

/-- A character that never affects the simple-suffix scan. -/
def plain (c : Char) : Prop :=
  c ≠ '\'' ∧ c ≠ '"' ∧ c ≠ '[' ∧ c ≠ ']' ∧ c ≠ '(' ∧ c ≠ ')' ∧ c ≠ '>' ∧ c ≠ '+' ∧ c ≠ '~' ∧ c ≠ ',' ∧
    c.isWhitespace = false

/-- A suffix of plain selector characters (`.class#id`) is always simple. -/
theorem simple_suffix_plain (l : List Char) (n : Nat) (hn : l.length < n) (h : ∀ c ∈ l, plain c) :
    simpleSuffix n 0 0 l = true := by
  induction l generalizing n with
  | nil => cases n with | zero => simp at hn | succ k => rfl
  | cons c cs ih =>
    cases n with
    | zero => simp at hn
    | succ k =>
      obtain ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11⟩ := h c List.mem_cons_self
      simp only [simpleSuffix]
      simp only [h1, h2, h3, h5, h7, h8, h9, h10, h11, or_self, ite_false, Bool.false_eq_true, false_and]
      simp only [gt_iff_lt, Nat.lt_irrefl, and_false, ite_false]
      exact ih k (by simp at hn; omega) (fun x hx => h x (List.mem_cons_of_mem _ hx))

theorem read_ident_sound (l idt rest : List Char) (h : readIdent l = some (idt, rest)) :
    idt ++ rest = l ∧ idt ≠ [] ∧ ∀ c ∈ idt, isIdentChar c = true := by
  unfold readIdent at h
  dsimp only at h
  split at h
  · simp at h
  · rename_i hne
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    obtain ⟨t, ht⟩ := List.takeWhile_prefix (l := l) isIdentChar
    refine ⟨?_, by simpa using hne, fun c hc => ?_⟩
    · have hd : l.drop (l.takeWhile isIdentChar).length = t := by
        have := congrArg (List.drop (l.takeWhile isIdentChar).length) ht
        rw [List.drop_left] at this
        exact this.symm
      rw [hd]; exact ht
    · have := List.all_takeWhile (l := l) (p := isIdentChar)
      exact List.all_eq_true.mp this c hc

theorem attr_content_name_nonempty (c n : List Char) (v : Option (List Char)) (h : attrContent c = some (n, v)) :
    n ≠ [] := by
  unfold attrContent at h
  repeat' split at h
  all_goals first
    | (simp at h; done)
    | (obtain ⟨hne, rfl, _⟩ := h; exact hne)
    | (simp at h; obtain ⟨hne, rfl, _⟩ := h; exact hne)
    | simp_all

theorem read_attr_name_nonempty (k : Nat) (q : Option Char) (acc l n : List Char) (v : Option (List Char)) (r : List Char)
    (h : readAttr k q acc l = some (n, v, r)) : n ≠ [] := by
  induction k generalizing q acc l with
  | zero => simp [readAttr] at h
  | succ k ih =>
    cases l with
    | nil => simp [readAttr] at h
    | cons c cs =>
      cases q with
      | some q => exact ih _ _ _ (by simpa [readAttr] using h)
      | none =>
        simp only [readAttr] at h
        repeat' split at h
        all_goals first
          | exact ih _ _ _ h
          | (obtain ⟨⟨n', v'⟩, hp, he⟩ := Option.map_eq_some_iff.mp h
             simp only [Prod.mk.injEq] at he
             obtain ⟨rfl, _⟩ := he
             exact attr_content_name_nonempty _ _ _ hp)

theorem unquote_length_le (v : List Char) : (unquote v).length ≤ v.length := by
  unfold unquote
  split
  · split <;> simp <;> omega
  · simp

/-! ## Rules -/

/-- The top-level block scan only ever extends the scanned prefix. -/
theorem block_open_prefix (k p : Nat) (acc l sel rest : List Char) (h : blockOpen k p acc l = some (sel, rest)) :
    List.IsPrefix acc sel := by
  induction k generalizing p acc l with
  | zero => simp [blockOpen] at h
  | succ k ih =>
    cases l with
    | nil => simp [blockOpen] at h
    | cons c cs =>
      simp only [blockOpen] at h
      repeat' split at h
      all_goals first
        | exact ih _ _ _ h
        | exact (List.prefix_append _ _).trans (ih _ _ _ h)
        | (simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨rfl, _⟩ := h; exact List.prefix_refl _)

theorem style_rule_selector_nonempty (stmt sel body : List Char) (h : styleRuleParts stmt = some (sel, body)) :
    sel ≠ [] := by
  unfold styleRuleParts at h
  repeat' split at h
  all_goals first
    | (simp at h; done)
    | (simp at h; obtain ⟨hne, rfl, _⟩ := h; exact hne)

/-- A media rule is a scanned block whose body ends with `}`. -/
theorem media_rule_block (x c b : List Char) (h : mediaRuleParts x = some (c, b)) :
    ∃ sel body, blockOpen (x.length + 1) 0 [] x = some (sel, body) ∧ body.getLast? = some '}' ∧ c = trim sel ∧
      b = body.dropLast := by
  unfold mediaRuleParts at h
  split at h
  · simp at h
  · rename_i sel body hb
    split at h
    · simp at h
    · rename_i hl
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      exact ⟨sel, body, hb, by simpa using hl, h.1.symm, h.2.symm⟩

/-! ## Declarations -/

theorem raw_name_iff (n : String) : isRawName n = true ↔ n ∈ rawNames := by
  simp [isRawName]

/-- Collected declarations are exactly the present declarations with a kept name. -/
theorem collect_mem (keep : List Char → Bool) (ds : List (Option (List Char × List Char))) (p : List Char × List Char) :
    p ∈ collect keep ds ↔ some p ∈ ds ∧ keep p.1 = true := by
  simp only [collect, List.mem_filterMap]
  constructor
  · rintro ⟨d, hd, hb⟩
    cases d with
    | none => simp at hb
    | some x =>
      simp only [Option.bind_some] at hb
      split at hb
      · rename_i hk; simp at hb; subst hb; exact ⟨hd, hk⟩
      · simp at hb
  · rintro ⟨hd, hk⟩
    exact ⟨some p, hd, by simp [hk]⟩

/-- Raw static property declarations are collected the same way. -/
theorem raw_collect_mem (ds : List (Option (List Char × List Char))) (p : List Char × List Char) (keep : List Char → Bool) :
    p ∈ collect keep ds ↔ some p ∈ ds ∧ keep p.1 = true :=
  collect_mem keep ds p

theorem custom_collect_names (ds : List (Option (List Char × List Char))) (p : List Char × List Char)
    (h : p ∈ collect isCustom ds) : p.1.take 2 = ['-', '-'] := by
  have := ((collect_mem isCustom ds p).mp h).2
  simpa [isCustom] using this

theorem read_decl_name_nonempty (l n v : List Char) (h : (readDecl l).1 = some (n, v)) : n ≠ [] := by
  unfold readDecl at h
  repeat' split at h
  all_goals first
    | (simp at h; done)
    | (simp at h; obtain ⟨hne, rfl, _⟩ := h; exact hne)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs"
  let r := ["styling.StylingWithCSS"]
  [ ⟨``root_suffix_sound, .impl, s, f, "L16-L35", r, "A root selector's suffix is the text after the root keyword."⟩,
    ⟨``simple_suffix_plain, .impl, s, f, "L37-L87", r, "Suffixes of plain selector characters are simple."⟩,
    ⟨``read_ident_sound, .impl, s, f, "L158-L174", r, "Identifier reading splits its input without loss."⟩,
    ⟨``read_attr_name_nonempty, .impl, s, f, "L182-L230", r, "Attribute selectors have a non-empty name."⟩,
    ⟨``attr_content_name_nonempty, .impl, s, f, "L232-L252", r, "Attribute selector content has a non-empty name."⟩,
    ⟨``unquote_length_le, .impl, s, f, "L254-L264", r, "Unquoting never lengthens a value."⟩,
    ⟨``style_rule_selector_nonempty, .impl, s, f, "L351-L374", r, "Style rules have a non-empty selector."⟩,
    ⟨``media_rule_block, .impl, s, f, "L376-L400", r, "Media rules are blocks closed by a brace."⟩,
    ⟨``block_open_prefix, .impl, s, f, "L402-L445", r, "The block scan only extends the scanned prefix."⟩,
    ⟨``collect_mem, .impl, s, f, "L447-L480", r, "Collected declarations are the present ones with kept names."⟩,
    ⟨``custom_collect_names, .impl, s, f, "L447-L480", r, "Custom property collections keep only -- names."⟩,
    ⟨``raw_collect_mem, .impl, s, f, "L482-L515", r, "Raw static declarations are the present ones with kept names."⟩,
    ⟨``raw_name_iff, .impl, s, f, "L517-L535", r, "Raw static names are exactly the sixteen listed properties."⟩,
    ⟨``read_decl_name_nonempty, .impl, s, f, "L537-L557", r, "Read declarations have a non-empty name."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRootSelectorsGeneral
