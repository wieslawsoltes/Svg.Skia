import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/VectorDrawableConverter.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.VectorDrawableConverterDepth

/-- `FromXml`: a null document is rejected, anything else goes to the reader. -/
def fromXml {α β : Type} (xml : Option α) (parse : α → β) : Except Unit β :=
  match xml with
  | none => .error ()
  | some x => .ok (parse x)

theorem from_xml_spec {α β : Type} (xml : Option α) (parse : α → β) (r : β) :
    fromXml xml parse = .ok r ↔ ∃ x, xml = some x ∧ parse x = r := by
  cases xml <;> simp [fromXml]

/-- `ConvertGroup`: the id comes from a non-blank name, the transform list from the matrix. -/
def groupParts {M : Type} (name : Option String) (blank : String → Bool) (matrix : Option M) :
    Option String × List M :=
  ((name.filter fun n => !blank n), matrix.toList)

theorem group_parts_spec {M : Type} (name : Option String) (blank : String → Bool) (m : Option M) :
    (groupParts name blank m).2.length ≤ 1 ∧
    (∀ t, (groupParts name blank m).2 = [t] ↔ m = some t) ∧
    (∀ i, (groupParts name blank m).1 = some i → name = some i ∧ blank i = false) := by
  refine ⟨by cases m <;> simp [groupParts], fun t => by cases m <;> simp [groupParts], ?_⟩
  intro i h
  cases name with
  | none => simp [groupParts] at h
  | some n =>
    by_cases hb : blank n = true
    · simp [groupParts, Option.filter, hb] at h
    · simp only [groupParts, Option.filter, hb, Bool.not_false, ↓reduceIte, Option.some.injEq] at h
      subst h
      simp_all

def clamp01 (v : Rat) : Rat := if v < 0 then 0 else if v > 1 then 1 else v

/-- `CombineOpacity` as used by `ConvertPath`. -/
def combineOpacity (explicitOpacity colorOpacity : Rat) : Rat := clamp01 (explicitOpacity * colorOpacity)

theorem combine_opacity_unit (e c : Rat) : 0 ≤ combineOpacity e c ∧ combineOpacity e c ≤ 1 := by
  unfold combineOpacity clamp01
  split
  · grind
  · split <;> grind

structure Argb where
  a : Nat
  r : Nat
  g : Nat
  b : Nat

/-- `ConvertPath` paint: absent colour → no paint; present colour → opaque RGB with the alpha
    folded into the opacity; trim attributes reject the path. -/
def pathPaint (trim : Bool) (color : Option Argb) (alpha : Rat) : Except Unit (Option (Argb × Rat)) :=
  if trim then .error ()
  else .ok (color.map fun c => ({ c with a := 255 }, combineOpacity alpha (c.a / 255)))

theorem path_paint_spec (trim : Bool) (color : Option Argb) (alpha : Rat) :
    (trim = true → pathPaint trim color alpha = .error ()) ∧
    (pathPaint false none alpha = .ok none) ∧
    (∀ c p o, pathPaint false color alpha = .ok (some (c, o)) → p = c → p.a = 255 ∧ 0 ≤ o ∧ o ≤ 1) := by
  refine ⟨fun h => by simp [pathPaint, h], by simp [pathPaint], ?_⟩
  intro c p o h hp
  subst hp
  cases color with
  | none => simp [pathPaint] at h
  | some x =>
    simp only [pathPaint, Bool.false_eq_true, ↓reduceIte, Option.map_some, Except.ok.injEq,
      Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    exact ⟨rfl, combine_opacity_unit _ _⟩

/-- `CreateClipPathDefinition`: the id candidate and whether a clip rule is set. -/
def clipCandidate (name : Option String) (blank : String → Bool) : String :=
  match name with
  | some n => if blank n then "clipPath" else n
  | none => "clipPath"

theorem clip_candidate_spec (name : Option String) (blank : String → Bool) :
    clipCandidate name blank = "clipPath" ∨ (∃ n, name = some n ∧ blank n = false ∧ clipCandidate name blank = n) := by
  cases name with
  | none => simp [clipCandidate]
  | some n =>
    by_cases h : blank n = true
    · simp [clipCandidate, h]
    · simp [clipCandidate, h]

/-- `EnsureUnsupportedAttributeAbsent`. -/
def ensureAbsent {α : Type} (attr : Option α) : Except Unit Unit :=
  match attr with
  | none => .ok ()
  | some _ => .error ()

theorem ensure_absent_spec {α : Type} (attr : Option α) :
    ensureAbsent attr = .ok () ↔ attr = none := by
  cases attr <;> simp [ensureAbsent]

/-- `EnsureLiteralAttributeValue` on the trimmed value (blank values pass). -/
def literalOk (trimmed : List Char) : Bool :=
  match trimmed with
  | '@' :: _ => false
  | '?' :: _ => false
  | _ => true

theorem literal_ok_spec (t : List Char) :
    literalOk t = false ↔ t.head? = some '@' ∨ t.head? = some '?' := by
  unfold literalOk
  split
  · simp
  · simp
  · rcases t with _ | ⟨c, tl⟩ <;> simp_all

/-- `GetOptionalAndroidAttribute`. -/
def optionalAttr {α : Type} (found : Bool) (v : α) : Option α := if found then some v else none

theorem optional_attr_spec {α : Type} (found : Bool) (v w : α) :
    optionalAttr found v = some w ↔ found = true ∧ v = w := by
  cases found <;> simp [optionalAttr]

/-- `EnsurePositiveVectorFloat`. -/
def ensurePositive (v : Rat) : Bool := !(v ≤ 0)

theorem ensure_positive_spec (v : Rat) : ensurePositive v = true ↔ 0 < v := by
  simp only [ensurePositive, Bool.not_eq_eq_eq_not, Bool.not_true, decide_eq_false_iff_not]
  grind

/-- `SanitizeId`: invalid characters become `_`; a leading digit gets the `prefix_` guard. -/
def sanitizeChar (ok : Char → Bool) (c : Char) : Char :=
  if ok c || c = '_' || c = '-' || c = '.' then c else '_'

def sanitize (ok digit : Char → Bool) (src pre : List Char) : List Char :=
  let b := src.map (sanitizeChar ok)
  let b := if b = [] then pre else b
  if (b.head?.map digit) = some true then pre ++ '_' :: b else b

theorem sanitize_char_valid (ok : Char → Bool) (c : Char) :
    let d := sanitizeChar ok c
    ok d = true ∨ d = '_' ∨ d = '-' ∨ d = '.' := by
  simp only [sanitizeChar]
  split
  · grind
  · simp

theorem sanitize_nonempty (ok digit : Char → Bool) (src pre : List Char) (hp : pre ≠ []) :
    sanitize ok digit src pre ≠ [] := by
  unfold sanitize
  by_cases h : src.map (sanitizeChar ok) = []
  · simp only [h, ↓reduceIte]; split <;> simp_all
  · simp only [h, ↓reduceIte]; split <;> simp_all

/-- With a prefix that does not start with a digit, the id never starts with a digit. -/
theorem sanitize_no_leading_digit (ok digit : Char → Bool) (src : List Char) (p : Char) (ps : List Char)
    (hp : digit p = false) :
    ((sanitize ok digit src (p :: ps)).head?.map digit) ≠ some true := by
  unfold sanitize
  by_cases h : src.map (sanitizeChar ok) = []
  · simp [h, hp]
  · simp only [h, ↓reduceIte]
    split
    · simp [hp]
    · assumption

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/VectorDrawableConverter"
  let f := "src/Svg.Model/Services/VectorDrawableConverter.cs"
  [ ⟨``from_xml_spec, .impl, s, f, "L56-L66", [], "FromXml rejects null and otherwise parses the given XML."⟩,
    ⟨``group_parts_spec, .impl, s, f, "L173-L202", [], "A group carries at most one transform and an id only from a non-blank name."⟩,
    ⟨``path_paint_spec, .impl, s, f, "L204-L280", [], "Trim attributes reject a path; colours become opaque paints with opacity in [0,1]."⟩,
    ⟨``combine_opacity_unit, .impl, s, f, "L204-L280", [], "Combined fill/stroke opacity is clamped to [0,1]."⟩,
    ⟨``clip_candidate_spec, .impl, s, f, "L282-L312", [], "Clip path ids come from a non-blank name, else the clipPath default."⟩,
    ⟨``ensure_absent_spec, .impl, s, f, "L442-L448", [], "An unsupported attribute passes only when absent."⟩,
    ⟨``literal_ok_spec, .impl, s, f, "L450-L463", [], "Resource (@) and theme (?) references are rejected."⟩,
    ⟨``optional_attr_spec, .impl, s, f, "L691-L694", [], "Optional attributes are present exactly when found."⟩,
    ⟨``ensure_positive_spec, .impl, s, f, "L726-L732", [], "Vector width/height values must be strictly positive."⟩,
    ⟨``sanitize_char_valid, .impl, s, f, "L782-L810", [], "Every sanitized id character is a letter/digit or one of _ - ."⟩,
    ⟨``sanitize_nonempty, .impl, s, f, "L782-L810", [], "Sanitized ids are never empty."⟩,
    ⟨``sanitize_no_leading_digit, .impl, s, f, "L782-L810", [], "Sanitized ids never start with a digit."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.VectorDrawableConverterDepth
