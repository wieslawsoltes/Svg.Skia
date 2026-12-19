import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — reading the CSS `filter` value

  `TryGetCssFilterSteps` picks the value source (cascaded CSS declaration, then inline `style`,
  then the presentation attribute / style value) and the parsing rules; `TryGetCssFilterStepsFromValue`
  handles CSS-wide keywords, `var()`, `none`, a single `url()` and full lists;
  `ContainsCssVarFunction`, `IsCssIdentifierCharacter`, `TryConsumeCssUrl`,
  `TryParseSingleCssUrlFilter`, `SkipCssWhitespace`, `IsOnlyCssWhitespace` are the lexing helpers.
  Text is `List Char`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssSteps

def ws (c : Char) : Bool := c.isWhitespace

def trim (l : List Char) : List Char := ((l.dropWhile ws).reverse.dropWhile ws).reverse

def lowerEq (a : List Char) (b : String) : Bool := a.map Char.toLower == b.toList

/-! ## Value-level rules -/

/-- `TryGetCssFilterStepsFromValue`: `(handled, steps)`. `resolveVar` = `SvgCssVariableResolver`,
    `single` = `TryParseSingleCssUrlFilter`, `list` = `TryParseCssFilterList`. -/
def fromValue {S : Type} (v : List Char) (invalidVarNone : Bool) (containsVar : List Char → Bool)
    (resolveVar : List Char → Option (List Char)) (single : List Char → Option S)
    (list : List Char → Option (List S)) : Bool × List S :=
  let t := trim v
  if t.isEmpty then (invalidVarNone, [])
  else if lowerEq t "initial" || lowerEq t "unset" || lowerEq t "revert" || lowerEq t "revert-layer" then (true, [])
  else if lowerEq t "inherit" then (false, [])
  else
    let r := resolveVar t
    if r.isNone && containsVar t && invalidVarNone then (true, [])
    else
      let t' := match r with | some x => trim x | none => t
      if lowerEq t' "none" then (true, [])
      else match single t' with
        | some u => (true, [u])
        | none => match list t' with
          | some (s :: ss) => (true, s :: ss)
          | _ => (invalidVarNone, [])

/-- `initial`, `unset`, `revert`, `revert-layer` all compute to the initial value `none`. -/
theorem css_wide_keywords_none {S : Type} (v : List Char) (b : Bool) (cv : List Char → Bool)
    (rv : List Char → Option (List Char)) (si : List Char → Option S) (li : List Char → Option (List S))
    (hne : (trim v).isEmpty = false)
    (h : lowerEq (trim v) "initial" ∨ lowerEq (trim v) "unset" ∨ lowerEq (trim v) "revert" ∨
      lowerEq (trim v) "revert-layer") : fromValue v b cv rv si li = (true, []) := by
  simp only [fromValue, hne]
  rcases h with h | h | h | h <;> simp [h]

/-- `inherit` is not handled here (the inherited legacy property is used instead). -/
theorem inherit_not_handled {S : Type} (v : List Char) (b : Bool) (cv : List Char → Bool)
    (rv : List Char → Option (List Char)) (si : List Char → Option S) (li : List Char → Option (List S))
    (hne : (trim v).isEmpty = false) (h : lowerEq (trim v) "inherit" = true) :
    fromValue v b cv rv si li = (false, []) := by
  have h1 : lowerEq (trim v) "initial" = false := by
    revert h; unfold lowerEq; generalize (trim v).map Char.toLower = m; intro h; simp_all
  have h2 : lowerEq (trim v) "unset" = false := by
    revert h; unfold lowerEq; generalize (trim v).map Char.toLower = m; intro h; simp_all
  have h3 : lowerEq (trim v) "revert" = false := by
    revert h; unfold lowerEq; generalize (trim v).map Char.toLower = m; intro h; simp_all
  have h4 : lowerEq (trim v) "revert-layer" = false := by
    revert h; unfold lowerEq; generalize (trim v).map Char.toLower = m; intro h; simp_all
  simp [fromValue, hne, h1, h2, h3, h4, h]

/-- An unparsable value: CSS declarations compute to `none` (handled, no steps); presentation
    attributes are left to the legacy path (not handled): the verdict is `invalidVarComputesToNone`. -/
theorem invalid_value_rules {S : Type} (v : List Char) (b : Bool) (cv : List Char → Bool)
    (rv : List Char → Option (List Char)) (si : List Char → Option S) (li : List Char → Option (List S))
    (hne : (trim v).isEmpty = false) (hk : ∀ k ∈ ["initial", "unset", "revert", "revert-layer", "inherit", "none"],
      lowerEq (trim v) k = false ∧ lowerEq (trim (trim v)) k = false)
    (hrv : rv (trim v) = some (trim v)) (hsi : si (trim (trim v)) = none) (hli : li (trim (trim v)) = none) :
    fromValue v b cv rv si li = (b, []) := by
  simp only [List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp, forall_eq] at hk
  simp [fromValue, hne, hk, hrv, hsi, hli]

/-- A single `url()` is one reference step. -/
theorem single_url_one_step {S : Type} (v : List Char) (b : Bool) (cv : List Char → Bool)
    (rv : List Char → Option (List Char)) (si : List Char → Option S) (li : List Char → Option (List S)) (u : S)
    (hne : (trim v).isEmpty = false) (hk : ∀ k ∈ ["initial", "unset", "revert", "revert-layer", "inherit", "none"],
      lowerEq (trim v) k = false ∧ lowerEq (trim (trim v)) k = false)
    (hrv : rv (trim v) = some (trim v)) (hsi : si (trim (trim v)) = some u) :
    fromValue v b cv rv si li = (true, [u]) := by
  simp only [List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp, forall_eq] at hk
  simp [fromValue, hne, hk, hrv, hsi]

/-! ## Source selection (`TryGetCssFilterSteps`) -/

structure Sources where
  cascaded : Option (List Char)
  inline : Option (List Char)
  styleValue : Option (List Char)
  /-- The style value is the element's own attribute / presentation value. -/
  isPresentation : Bool

/-- Returns the value and the `(invalidVarComputesToNone, allowUnitlessLengths)` flags used. -/
def selectSource (src : Sources) (containsVar : List Char → Bool) : Option (List Char × Bool × Bool) :=
  match src.cascaded with
  | some v => some (v, true, false)
  | none => match src.inline with
    | some v => some (v, true, false)
    | none => match src.styleValue with
      | none => none
      | some v => let useCss := containsVar v || !src.isPresentation; some (v, useCss, !useCss)

/-- A cascaded declaration wins over inline style and attributes; CSS rules apply to it. -/
theorem cascaded_wins (src : Sources) (cv : List Char → Bool) (v : List Char) (h : src.cascaded = some v) :
    selectSource src cv = some (v, true, false) := by
  simp [selectSource, h]

/-- A plain presentation attribute (no `var()`) uses attribute rules: unitless lengths allowed, and an
    invalid value is not turned into `none`. -/
theorem presentation_attribute_rules (src : Sources) (cv : List Char → Bool) (v : List Char)
    (h0 : src.cascaded = none) (h1 : src.inline = none) (h2 : src.styleValue = some v)
    (hp : src.isPresentation = true) (hv : cv v = false) : selectSource src cv = some (v, false, true) := by
  simp [selectSource, h0, h1, h2, hp, hv]

/-- The two flags are always complementary. -/
theorem flags_complementary (src : Sources) (cv : List Char → Bool) (v : List Char) (a b : Bool)
    (h : selectSource src cv = some (v, a, b)) : b = !a := by
  unfold selectSource at h
  split at h
  · simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨_, rfl, rfl⟩ := h; rfl
  · split at h
    · simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨_, rfl, rfl⟩ := h; rfl
    · split at h
      · simp at h
      · simp only [Option.some.injEq, Prod.mk.injEq] at h; obtain ⟨_, rfl, rfl⟩ := h; rfl

/-! ## Lexing helpers -/

/-- `IsCssIdentifierCharacter` (ASCII model of `char.IsLetterOrDigit`). -/
def identChar (c : Char) : Bool := c.isAlphanum || c == '-' || c == '_'

theorem ident_char_separators : ∀ c ∈ " \t\r\n(),;:'\"#".toList, identChar c = false := by decide

def isVarStart : List Char → Bool
  | a :: b :: c :: d :: _ => a.toLower == 'v' && b.toLower == 'a' && c.toLower == 'r' && d == '('
  | _ => false

/-- `ContainsCssVarFunction`: `var(` not preceded by an identifier character. -/
def containsVar : Option Char → List Char → Bool
  | _, [] => false
  | p, c :: rest => ((p.all fun x => !identChar x) && isVarStart (c :: rest)) || containsVar (some c) rest

theorem leading_var_detected (s : List Char) : containsVar none ("var(".toList ++ s) = true := by
  simp [containsVar, isVarStart]

theorem var_vectors :
    containsVar none "blur(var(--x))".toList = true ∧ containsVar none "VAR(--a)".toList = true ∧
    containsVar none "myvar(1)".toList = false ∧ containsVar none "url(#var)".toList = false := by
  decide

/-- `SkipCssWhitespace`. -/
def skipWs (l : List Char) : List Char := l.dropWhile ws

/-- `IsOnlyCssWhitespace`. -/
def onlyWs (l : List Char) : Bool := l.all ws

theorem skip_ws_suffix_and_head (l : List Char) :
    l = l.takeWhile ws ++ skipWs l ∧ onlyWs (l.takeWhile ws) = true ∧
    ∀ c, (skipWs l).head? = some c → ws c = false := by
  refine ⟨List.takeWhile_append_dropWhile.symm, ?_, ?_⟩
  · induction l with
    | nil => rfl
    | cons x xs ih => simp only [List.takeWhile_cons]; split <;> simp_all [onlyWs]
  · induction l with
    | nil => simp [skipWs]
    | cons x xs ih =>
      intro c h
      simp only [skipWs, List.dropWhile_cons] at h
      split at h
      · exact ih c h
      · rename_i hx
        simp only [List.head?_cons, Option.some.injEq] at h; subst h; simpa using hx

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``css_wide_keywords_none, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L363-L421", ["property.filter"],
      "initial, unset, revert and revert-layer compute to the initial value none."⟩,
    ⟨``inherit_not_handled, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L363-L421", ["property.filter"],
      "inherit is left to the inherited legacy filter property."⟩,
    ⟨``invalid_value_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L363-L421", ["property.filter"],
      "An unparsable filter value yields no steps; only CSS declarations treat it as none."⟩,
    ⟨``single_url_one_step, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L363-L421", ["property.filter"],
      "A single url() value is one reference step."⟩,
    ⟨``cascaded_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L176-L208", ["property.filter"],
      "A cascaded CSS filter declaration wins over inline style and attributes."⟩,
    ⟨``presentation_attribute_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L176-L208", ["property.filter"],
      "A presentation attribute without var() uses attribute parsing rules."⟩,
    ⟨``flags_complementary, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L176-L208", [],
      "Unitless lengths are allowed exactly when invalid values do not compute to none."⟩,
    ⟨``ident_char_separators, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L442-L445", [],
      "Whitespace and punctuation are not CSS identifier characters."⟩,
    ⟨``leading_var_detected, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L423-L440", [],
      "A value starting with var( contains a var() function."⟩,
    ⟨``var_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L423-L440", [],
      "var( is detected case-insensitively but not inside identifiers or url fragments."⟩,
    ⟨``skip_ws_suffix_and_head, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part04.cs", "L451-L457", [],
      "SkipCssWhitespace drops exactly a whitespace prefix."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextCssSteps
