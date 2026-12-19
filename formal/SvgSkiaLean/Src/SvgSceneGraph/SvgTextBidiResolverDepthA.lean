import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.cs — quantified laws (modes and controls)

  `unicode-bidi` resolution and parsing, browser-compatible control wrapping, declared text
  properties and RTL writing modes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverDepthA

inductive Mode | normal | embed | isolate | bidiOverride | isolateOverride | plainText
  deriving DecidableEq

/-- `ParseUnicodeBidiMode` (`norm` is `Trim()` + case folding). -/
def parseMode (norm : String → String) (v : String) : Mode :=
  if norm v = "embed" then .embed
  else if norm v = "isolate" then .isolate
  else if norm v = "bidi-override" then .bidiOverride
  else if norm v = "isolate-override" then .isolateOverride
  else if norm v = "plaintext" then .plainText
  else .normal

theorem parse_mode_keywords (norm : String → String) (v : String) :
    (parseMode norm v = .plainText ↔ norm v = "plaintext") ∧
    (parseMode norm v = .embed ↔ norm v = "embed") ∧
    ((norm v ∉ ["embed", "isolate", "bidi-override", "isolate-override", "plaintext"]) →
      parseMode norm v = .normal) := by
  unfold parseMode
  refine ⟨?_, ?_, fun h => ?_⟩
  · repeat' split
    all_goals simp_all
  · repeat' split
    all_goals simp_all
  · simp only [List.mem_cons, List.not_mem_nil, or_false, not_or] at h
    simp [h]

/-- `ResolveUnicodeBidi`: only a declared `unicode-bidi` is parsed. -/
def resolveUnicodeBidi (norm : String → String) (declared : Bool) (computed : String) : Mode :=
  if !declared then .normal else parseMode norm computed

theorem resolve_unicode_bidi_declared (norm : String → String) (declared : Bool) (computed : String) :
    (declared = false → resolveUnicodeBidi norm declared computed = .normal) ∧
    (declared = true → resolveUnicodeBidi norm declared computed = parseMode norm computed) := by
  constructor <;> rintro rfl <;> rfl

inductive Dir | ltr | rtl
  deriving DecidableEq

def LRE : Char := '\u202A'
def RLE : Char := '\u202B'
def PDF : Char := '\u202C'
def LRO : Char := '\u202D'
def RLO : Char := '\u202E'
def LRI : Char := '\u2066'
def RLI : Char := '\u2067'
def PDI : Char := '\u2069'

/-- The control characters `ApplyBrowserCompatibleControls` puts around the text. -/
def controls : Mode → Dir → List Char × List Char
  | .bidiOverride, .rtl => ([RLO], [PDF])
  | .bidiOverride, .ltr => ([LRO], [PDF])
  | .isolateOverride, .rtl => ([RLI, RLO], [PDF, PDI])
  | .isolateOverride, .ltr => ([LRI, LRO], [PDF, PDI])
  | .embed, .rtl => ([RLE], [PDF])
  | .embed, .ltr => ([LRE], [PDF])
  | .isolate, .rtl => ([RLI], [PDI])
  | .isolate, .ltr => ([LRI], [PDI])
  | _, .rtl => ([RLE], [PDF])
  | _, .ltr => ([], [])

/-- `ApplyBrowserCompatibleControls`. -/
def applyControls (visual : Option (List Char)) (mode : Mode) (dir : Dir) (text : List Char) : List Char :=
  if text = [] then text else
  match visual with
  | some v => v
  | none => (controls mode dir).1 ++ text ++ (controls mode dir).2

/-- A precomputed visual text wins; otherwise the text is wrapped in balanced controls (one
    terminator per opener), and plain left-to-right text is left untouched. -/
theorem apply_controls_balanced (visual : Option (List Char)) (mode : Mode) (dir : Dir) (text : List Char) :
    (controls mode dir).1.length = (controls mode dir).2.length ∧
    (∀ v, text ≠ [] → visual = some v → applyControls visual mode dir text = v) ∧
    (visual = none → (mode = .normal ∨ mode = .plainText) → dir = .ltr → applyControls visual mode dir text = text) ∧
    (visual = none → text ≠ [] →
      applyControls visual mode dir text = (controls mode dir).1 ++ text ++ (controls mode dir).2) := by
  refine ⟨by cases mode <;> cases dir <;> rfl, ?_, ?_, ?_⟩
  · intro v hne hv; simp [applyControls, hne, hv]
  · rintro rfl (rfl | rfl) rfl <;> simp [applyControls, controls]
  · intro hv hne; simp [applyControls, hne, hv]

/-- `HasDeclaredTextProperty` over the element and its ancestors' own cascaded values. -/
def hasDeclared (blank : String → Bool) (chain : List (Option String)) : Bool :=
  chain.any (fun v => match v with | some s => !blank s | none => false)

theorem has_declared_iff (blank : String → Bool) (chain : List (Option String)) :
    hasDeclared blank chain = true ↔ ∃ s, some s ∈ chain ∧ blank s = false := by
  simp only [hasDeclared, List.any_eq_true]
  constructor
  · rintro ⟨v, hv, h⟩
    cases v with
    | none => simp at h
    | some s => exact ⟨s, hv, by simpa using h⟩
  · rintro ⟨s, hs, hb⟩
    exact ⟨some s, hs, by simp [hb]⟩

/-- One element for `HasRightToLeftWritingMode`: a `tspan` with its own attribute is skipped. -/
structure WmEl where
  skip : Bool
  value : Option String

/-- `HasRightToLeftWritingMode`: the first non-skipped element with a non-blank value decides. -/
def rtlWritingMode (blank : String → Bool) (norm : String → String) : List WmEl → Bool
  | [] => false
  | e :: rest =>
    if e.skip then rtlWritingMode blank norm rest
    else match e.value with
      | some v => if blank v then rtlWritingMode blank norm rest else (norm v = "rl" || norm v = "rl-tb")
      | none => rtlWritingMode blank norm rest

def decides (blank : String → Bool) (e : WmEl) : Bool :=
  !e.skip && (match e.value with | some v => !blank v | none => false)

theorem rtl_writing_mode_first (blank : String → Bool) (norm : String → String) (chain : List WmEl) :
    rtlWritingMode blank norm chain =
      match chain.find? (decides blank) with
      | some e => (match e.value with | some v => norm v = "rl" || norm v = "rl-tb" | none => false)
      | none => false := by
  induction chain with
  | nil => rfl
  | cons e rest ih =>
    obtain ⟨skip, value⟩ := e
    cases skip with
    | true => simp [rtlWritingMode, decides, ih]
    | false =>
      cases value with
      | none => simp [rtlWritingMode, decides, ih]
      | some v => cases hb : blank v <;> simp [rtlWritingMode, decides, ih, hb]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.cs"
  [ ⟨``resolve_unicode_bidi_declared, .impl, s, f, "L139-L148", [], "Undeclared unicode-bidi is normal; declared values are parsed."⟩,
    ⟨``apply_controls_balanced, .impl, s, f, "L163-L190", [], "Browser-compatible controls are balanced, skipped for plain LTR text and superseded by visual text."⟩,
    ⟨``parse_mode_keywords, .impl, s, f, "L420-L446", [], "unicode-bidi keywords map to their modes; anything else is normal."⟩,
    ⟨``has_declared_iff, .impl, s, f, "L448-L460", [], "A text property is declared when the element or an ancestor has a non-blank own value."⟩,
    ⟨``rtl_writing_mode_first, .impl, s, f, "L462-L482", [], "The nearest non-skipped declared writing-mode decides whether it is rl/rl-tb."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverDepthA
