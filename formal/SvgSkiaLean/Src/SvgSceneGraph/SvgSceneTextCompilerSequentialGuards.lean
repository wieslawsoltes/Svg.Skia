import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part03.cs — sequential compile fast-path guards

  `HasInlineSizeLayout`, `HasExplicitInlineSizeLayout`, `CanUseSequentialCompileFastPath`,
  `MayUseSvgFontSequentialTextRuns`, `HasGenericSequentialCompileFontFamily`,
  `TrimFontFamilyToken`, `IsGenericSequentialCompileFontFamily` and
  `IsSimpleAsciiSequentialCompileText`. Strings are `List Char`; `Trim` strips
  `Char.isWhitespace`, `OrdinalIgnoreCase` compares `Char.toLower` images. The per-run
  predicates (`HasPerGlyphLayoutAdjustments`, `SvgFontTextRenderer.HasFontEntries`) are opaque
  parameters.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialGuards

def isWs (c : Char) : Bool := c.isWhitespace
def trim (s : List Char) : List Char := ((s.dropWhile isWs).reverse.dropWhile isWs).reverse
def lower (s : List Char) : List Char := s.map Char.toLower

/-- `HasExplicitInlineSizeLayout`: `inline-size` is set, not blank and not `auto`. -/
def hasExplicitInlineSize : Option (List Char) → Bool
  | none => false
  | some s => !(s.all isWs) && lower (trim s) != "auto".toList

/-- `HasInlineSizeLayout`: explicit `inline-size` or a non-`none` `shape-inside`. -/
def hasInlineSizeLayout (inlineSize : Option (List Char)) (shapeInsideNonNone : Bool) : Bool :=
  hasExplicitInlineSize inlineSize || shapeInsideNonNone

/-- An explicit inline size is a non-blank value whose trimmed form is not `auto` in any case. -/
theorem explicit_inline_size_iff (s : List Char) :
    hasExplicitInlineSize (some s) = true ↔ (∃ c ∈ s, isWs c = false) ∧ lower (trim s) ≠ "auto".toList := by
  simp [hasExplicitInlineSize]

theorem inline_size_layout_vectors :
    hasExplicitInlineSize (some " AUTO ".toList) = false ∧ hasExplicitInlineSize (some "120".toList) = true ∧
    hasExplicitInlineSize (some "  ".toList) = false ∧ hasInlineSizeLayout none true = true := by decide

/-- Without `inline-size` the layout is inline-size driven exactly when `shape-inside` is set. -/
theorem inline_size_layout_without_inline_size (shape : Bool) : hasInlineSizeLayout none shape = shape := by
  simp [hasInlineSizeLayout, hasExplicitInlineSize]

/-- `IsSimpleAsciiSequentialCompileText`: non-empty, every char `≤ 0x7F` and not a control char. -/
def isControl (c : Char) : Bool := c.toNat < 0x20 || (0x7F ≤ c.toNat && c.toNat ≤ 0x9F)

def isSimpleAscii (s : List Char) : Bool :=
  !s.isEmpty && s.all (fun c => !(decide (c.toNat > 0x7F) || isControl c))

/-- Simple ASCII text is exactly non-empty printable ASCII (`0x20 … 0x7E`). -/
theorem simple_ascii_iff (s : List Char) :
    isSimpleAscii s = true ↔ s ≠ [] ∧ ∀ c ∈ s, 0x20 ≤ c.toNat ∧ c.toNat ≤ 0x7E := by
  simp only [isSimpleAscii, isControl, Bool.and_eq_true, Bool.not_eq_true', List.isEmpty_eq_false_iff,
    List.all_eq_true, Bool.not_eq_true', Bool.or_eq_false_iff, decide_eq_false_iff_not]
  constructor
  · rintro ⟨hne, h⟩; refine ⟨hne, fun c hc => ?_⟩
    have := h c hc; simp at this; omega
  · rintro ⟨hne, h⟩; refine ⟨hne, fun c hc => ?_⟩
    have := h c hc; simp; omega

/-- `CanUseSequentialCompileFastPath` as the early-exit loop of the C# code. -/
def canFastPath {R : Type} (perGlyph : R → Bool) (ascii : R → Bool) : List R → Bool
  | [] => true
  | r :: rs => if perGlyph r || !ascii r then false else canFastPath perGlyph ascii rs

/-- The fast path is taken iff no run has per-glyph adjustments and every run is simple ASCII. -/
theorem fast_path_iff {R : Type} (pg as : R → Bool) (rs : List R) :
    canFastPath pg as rs = true ↔ ∀ r ∈ rs, pg r = false ∧ as r = true := by
  induction rs with
  | nil => simp [canFastPath]
  | cons r rs ih =>
    simp only [canFastPath, List.mem_cons, forall_eq_or_imp]
    cases hp : pg r <;> cases ha : as r <;> simp [ih]

/-- `MayUseSvgFontSequentialTextRuns`: the early-return search for a run with SVG font entries. -/
def mayUseSvgFont {R : Type} (hasFont : R → Bool) : List R → Bool
  | [] => false
  | r :: rs => if hasFont r then true else mayUseSvgFont hasFont rs

theorem may_use_svg_font_iff {R : Type} (hf : R → Bool) (rs : List R) :
    mayUseSvgFont hf rs = true ↔ ∃ r ∈ rs, hf r = true := by
  induction rs with
  | nil => simp [mayUseSvgFont]
  | cons r rs ih => cases h : hf r <;> simp [mayUseSvgFont, h, ih]

def isQuote (c : Char) : Bool := c == '\'' || c == '"'

/-- `TrimFontFamilyToken`: trim, strip leading then trailing quotes, trim again. -/
def trimToken (s : List Char) : List Char :=
  trim ((((trim s).dropWhile isQuote).reverse.dropWhile isQuote).reverse)

theorem drop_while_self {p : Char → Bool} : ∀ (s : List Char), (∀ c ∈ s, p c = false) → s.dropWhile p = s
  | [], _ => rfl
  | a :: _, h => by simp [h a (by simp)]

theorem strip_self (p : Char → Bool) (s : List Char) (h : ∀ c ∈ s, p c = false) :
    ((s.dropWhile p).reverse.dropWhile p).reverse = s := by
  rw [drop_while_self s h, drop_while_self s.reverse (by simpa using h), List.reverse_reverse]

/-- A bare family name (no surrounding blanks or quotes) is left unchanged by the trimming. -/
theorem trim_token_bare (s : List Char) (h : ∀ c ∈ s, isWs c = false ∧ isQuote c = false) :
    trimToken s = s := by
  have hw : trim s = s := strip_self isWs s (fun c hc => (h c hc).1)
  simp only [trimToken, hw]
  rw [strip_self isQuote s (fun c hc => (h c hc).2)]
  exact hw

/-- Trimming happens before quote stripping: blanks inside the quotes survive the first pass,
    so `' "x` keeps its inner double quote. -/
theorem trim_token_vectors :
    trimToken " 'Arial' ".toList = "Arial".toList ∧ trimToken "\"serif\"".toList = "serif".toList ∧
    trimToken "' \"x".toList = "\"x".toList := by decide

def generics : List (List Char) :=
  ["sans-serif".toList, "serif".toList, "monospace".toList, "cursive".toList, "fantasy".toList]

/-- `IsGenericSequentialCompileFontFamily` (case-insensitive). -/
def isGeneric (t : List Char) : Bool := generics.contains (lower t)

/-- Generic family names are 5 to 10 characters long; anything else is never generic. -/
theorem generic_length (t : List Char) (h : isGeneric t = true) : 5 ≤ t.length ∧ t.length ≤ 10 := by
  have hl : (lower t).length = t.length := by simp [lower]
  simp only [isGeneric, generics, List.contains_eq_mem, decide_eq_true_eq, List.mem_cons,
    List.not_mem_nil, or_false] at h
  rcases h with h | h | h | h | h <;> rw [← hl, h] <;> decide

/-- `HasGenericSequentialCompileFontFamily`: a missing/blank list counts as generic; otherwise
    every non-empty comma-separated token must be generic. -/
def hasGenericFamily : Option (List Char) → Bool
  | none => true
  | some s => s.all isWs || ((s.splitOn ',').map trimToken).all (fun t => t.isEmpty || isGeneric t)

theorem generic_family_rejects_named (s : List Char) (t : List Char) (hs : s.any (fun c => !isWs c) = true)
    (ht : t ∈ s.splitOn ',') (hne : trimToken t ≠ []) (hg : isGeneric (trimToken t) = false) :
    hasGenericFamily (some s) = false := by
  have hall : s.all isWs = false := by
    simp only [List.any_eq_true, Bool.not_eq_true'] at hs
    obtain ⟨c, hc, hw⟩ := hs
    simp only [List.all_eq_false]; exact ⟨c, hc, by simp [hw]⟩
  simp only [hasGenericFamily, hall, Bool.false_or, List.all_eq_false, List.mem_map]
  exact ⟨_, ⟨t, ht, rfl⟩, by cases h : trimToken t <;> simp_all⟩

theorem generic_family_vectors :
    hasGenericFamily (some "'Sans-Serif', monospace,".toList) = true ∧
    hasGenericFamily (some "Arial, sans-serif".toList) = false ∧ hasGenericFamily none = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part03.cs"
  [ ⟨``inline_size_layout_without_inline_size, .impl, s, f, "L472-L476", [],
      "HasInlineSizeLayout: without inline-size the layout follows shape-inside."⟩,
    ⟨``explicit_inline_size_iff, .impl, s, f, "L478-L482", [],
      "HasExplicitInlineSizeLayout: a non-blank inline-size other than auto (any case)."⟩,
    ⟨``fast_path_iff, .impl, s, f, "L484-L496", [],
      "CanUseSequentialCompileFastPath holds iff every run is simple ASCII without per-glyph adjustments."⟩,
    ⟨``may_use_svg_font_iff, .impl, s, f, "L498-L511", [],
      "MayUseSvgFontSequentialTextRuns holds iff some run has SVG font entries."⟩,
    ⟨``generic_family_rejects_named, .impl, s, f, "L513-L544", ["property.font-family"],
      "HasGenericSequentialCompileFontFamily rejects a list containing a named non-generic family."⟩,
    ⟨``trim_token_bare, .impl, s, f, "L546-L560", ["property.font-family"],
      "TrimFontFamilyToken leaves bare family names unchanged."⟩,
    ⟨``generic_length, .impl, s, f, "L562-L569", ["property.font-family"],
      "IsGenericSequentialCompileFontFamily only accepts the five generic family keywords."⟩,
    ⟨``simple_ascii_iff, .impl, s, f, "L571-L589", [],
      "IsSimpleAsciiSequentialCompileText is non-empty printable ASCII."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialGuards
