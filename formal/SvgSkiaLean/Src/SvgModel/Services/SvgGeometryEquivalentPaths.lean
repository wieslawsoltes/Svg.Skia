import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgGeometryService.cs — equivalent paths and computed geometry

  `TryCreateEquivalentPath` builds the equivalent path of a basic shape (SVG 1.1 §9.1) with its
  `fill-rule`; for `path` a computed CSS `d` (`path("…")` or `none`) overrides the attribute.
  `GetComputedUnit` reads a cascaded geometry property: `inherit`/`unset` take the computed
  value, `initial` gives no value, `auto` sets the auto flag, unparsable values fall back to
  the attribute. Results of `d` parsing are cached per raw value.

  Strings are character lists; unit parsing and path parsing are parameters.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgGeometryEquivalentPaths

def isWs (c : Char) : Bool := c.isWhitespace

def blank (s : List Char) : Bool := s.all isWs

def trim (s : List Char) : List Char := ((s.dropWhile isWs).reverse.dropWhile isWs).reverse

def lower (s : List Char) : List Char := s.map Char.toLower

/-! ## GetFillType (L410-L411), fill rules (L34-L49) -/

inductive FillRule where
  | nonZero | evenOdd
  deriving DecidableEq

inductive FillType where
  | winding | evenOdd
  deriving DecidableEq

def fillType : FillRule → FillType
  | .evenOdd => .evenOdd
  | .nonZero => .winding

theorem fill_type_map : fillType .evenOdd = .evenOdd ∧ fillType .nonZero = .winding := ⟨rfl, rfl⟩

/-- Element kinds: shapes carry their own `fill-rule`. -/
inductive El where
  | shape (rule : FillRule) (equivalent : Option Nat)
  | path (rule : FillRule) (computedOk hasComputed : Bool) (computed attr : Option Nat)
  | other

def fillRuleOf : El → FillRule
  | .shape r _ => r
  | .path r _ _ _ _ => r
  | .other => .nonZero

theorem fill_rule_other_nonzero : fillRuleOf .other = .nonZero := rfl

theorem fill_rule_shape (r : FillRule) (e : Option Nat) : fillRuleOf (.shape r e) = r := rfl

/-- `TryCreateEquivalentPath(element, fillRule, …)` (L51-L68); the result is `(found, path)`. -/
def equivalentPath : El → Bool × Option Nat
  | .shape _ e => (e.isSome, e)
  | .path _ ok has computed attr =>
    let p := if ok then computed else if has then none else attr
    (p.isSome, p)
  | .other => (false, none)

theorem equivalent_other_none : equivalentPath .other = (false, none) := rfl

/-- An invalid or `none` computed `d` suppresses the `d` attribute. -/
theorem computed_d_hides_attribute (r : FillRule) (c a : Option Nat) :
    equivalentPath (.path r false true c a) = (false, none) := rfl

theorem attribute_d_without_css (r : FillRule) (c a : Option Nat) :
    equivalentPath (.path r false false c a) = (a.isSome, a) := rfl

/-! ## CreateCirclePath (L304-L324) -/

def circlePath (rule : FillRule) (cx cy r : Rat) : Option (FillType × Rat × Rat × Rat) :=
  if r ≤ 0 then none else some (fillType rule, cx, cy, r)

theorem circle_nonpositive_radius (rule : FillRule) (cx cy r : Rat) (h : r ≤ 0) : circlePath rule cx cy r = none := by
  simp [circlePath, h]

theorem circle_fill_type (cx cy : Rat) : (circlePath .evenOdd cx cy 1).map (·.1) = some .evenOdd := by
  have : ¬ (1 : Rat) ≤ 0 := by decide +kernel
  simp [circlePath, this, fillType]

/-! ## GetComputedUnit (L146-L209) -/

structure Res (U : Type) where
  unit : U
  isAuto : Bool
  author : Bool

def resolveValue {U : Type} (none' : U) (parse : List Char → Option U) (fallback : U) (hasAttr defaultAuto : Bool)
    (v : List Char) : Res U :=
  if lower v == "initial".toList then ⟨none', defaultAuto, false⟩
  else if lower v == "auto".toList then ⟨none', true, true⟩
  else match parse v with
    | some u => ⟨u, false, true⟩
    | none => ⟨fallback, false, hasAttr⟩

/-- `raw`: the own cascaded CSS declaration (when CSS may declare geometry); `computed`: the
    computed value used for `inherit`/`unset`. -/
def computedUnit {U : Type} (none' : U) (parse : List Char → Option U) (fallback : U) (hasAttr defaultAuto : Bool)
    (raw computed : Option (List Char)) : Res U :=
  let noCss : Res U := ⟨fallback, defaultAuto && !hasAttr, hasAttr⟩
  match raw with
  | none => noCss
  | some r =>
    if blank r then noCss
    else
      let r := trim r
      if lower r == "inherit".toList || lower r == "unset".toList then
        match computed with
        | none => ⟨none', defaultAuto, false⟩
        | some c => if blank c then ⟨none', defaultAuto, false⟩ else resolveValue none' parse fallback hasAttr defaultAuto (trim c)
      else resolveValue none' parse fallback hasAttr defaultAuto r

theorem computed_unit_no_css {U : Type} (n : U) (p : List Char → Option U) (fb : U) (ha da : Bool) (c : Option (List Char)) :
    computedUnit n p fb ha da none c = ⟨fb, da && !ha, ha⟩ := rfl

theorem computed_unit_auto {U : Type} (n : U) (p : List Char → Option U) (fb : U) (ha da : Bool) (c : Option (List Char)) :
    computedUnit n p fb ha da (some " AUTO ".toList) c = ⟨n, true, true⟩ := by
  have h1 : blank " AUTO ".toList = false := by decide
  have h2 : (lower (trim " AUTO ".toList) == "inherit".toList || lower (trim " AUTO ".toList) == "unset".toList) = false := by decide
  have h3 : (lower (trim " AUTO ".toList) == "initial".toList) = false := by decide
  have h4 : (lower (trim " AUTO ".toList) == "auto".toList) = true := by decide
  simp only [computedUnit, h1, h2, resolveValue, h3, h4]; rfl

theorem computed_unit_initial {U : Type} (n : U) (p : List Char → Option U) (fb : U) (ha da : Bool) (c : Option (List Char)) :
    computedUnit n p fb ha da (some "initial".toList) c = ⟨n, da, false⟩ := by
  have h1 : blank "initial".toList = false := by decide
  have h2 : (lower (trim "initial".toList) == "inherit".toList || lower (trim "initial".toList) == "unset".toList) = false := by decide
  have h3 : (lower (trim "initial".toList) == "initial".toList) = true := by decide
  simp only [computedUnit, h1, h2, resolveValue, h3]; rfl

theorem computed_unit_inherit_missing {U : Type} (n : U) (p : List Char → Option U) (fb : U) (ha da : Bool) :
    computedUnit n p fb ha da (some "inherit".toList) none = ⟨n, da, false⟩ := by
  have h1 : blank "inherit".toList = false := by decide
  have h2 : (lower (trim "inherit".toList) == "inherit".toList || lower (trim "inherit".toList) == "unset".toList) = true := by decide
  simp only [computedUnit, h1, h2]; rfl

theorem computed_unit_parse_failure {U : Type} (n : U) (fb : U) (ha da : Bool) (c : Option (List Char)) :
    computedUnit n (fun _ => none) fb ha da (some "1q".toList) c = ⟨fb, false, ha⟩ := by
  have h1 : blank "1q".toList = false := by decide
  have h2 : (lower (trim "1q".toList) == "inherit".toList || lower (trim "1q".toList) == "unset".toList) = false := by decide
  have h3 : (lower (trim "1q".toList) == "initial".toList) = false := by decide
  have h4 : (lower (trim "1q".toList) == "auto".toList) = false := by decide
  simp only [computedUnit, h1, h2, resolveValue, h3, h4]; rfl

/-! ## NormalizeCssPathData (L459-L477) -/

def unquote (inner : List Char) : List Char :=
  match inner with
  | q :: rest =>
    if 2 ≤ inner.length && (q == '\'' || q == '"') && rest.getLast? == some q then rest.dropLast else inner
  | [] => inner

def normalizeCssPathData (v : List Char) : List Char :=
  let t := trim v
  if lower (t.take 5) == "path(".toList && t.getLast? == some ')' then unquote (trim ((t.drop 5).dropLast)) else t

theorem normalize_examples :
    normalizeCssPathData " path(\"M0 0 L1 1\") ".toList = "M0 0 L1 1".toList ∧
    normalizeCssPathData "PATH( 'M 1 1' )".toList = "M 1 1".toList ∧
    normalizeCssPathData "path(M0 0)".toList = "M0 0".toList ∧
    normalizeCssPathData " none ".toList = "none".toList ∧
    normalizeCssPathData "path(\"M0 0'')".toList = "\"M0 0''".toList := by decide

/-! ## TryGetComputedPathData (L413-L457) -/

structure Cache where
  raw : Option (List Char)
  data : Option Nat

/-- Result: `(found, hasComputedPathData, cache)`; `parse` returns the segment count. -/
def computedPathData (parse : List Char → Option Nat) (cache : Cache) (raw : Option (List Char)) :
    Bool × Bool × Cache :=
  match raw with
  | none => (false, false, cache)
  | some r =>
    if blank r then (false, false, cache)
    else if cache.raw == some r then (decide (0 < cache.data.getD 0), true, cache)
    else
      let n := normalizeCssPathData r
      if blank n || lower n == "none".toList then (false, true, ⟨some r, none⟩)
      else match parse n with
        | some k => (decide (0 < k), true, ⟨some r, some k⟩)
        | none => (false, true, ⟨some r, none⟩)

theorem computed_path_absent (p : List Char → Option Nat) (c : Cache) : computedPathData p c none = (false, false, c) := rfl

/-- A second lookup of the same raw value answers from the cache with the same result. -/
theorem computed_path_cache_stable (p : List Char → Option Nat) (c : Cache) (r : List Char) :
    let first := computedPathData p c (some r)
    let second := computedPathData p first.2.2 (some r)
    second.1 = first.1 ∧ second.2.1 = first.2.1 := by
  simp only [computedPathData]
  by_cases hb : blank r = true
  · simp [hb]
  · have hb' : blank r = false := by simpa using hb
    simp only [hb', ite_false, Bool.false_eq_true]
    by_cases hc : (c.raw == some r) = true
    · simp [hc]
    · simp only [hc, ite_false, Bool.false_eq_true]
      by_cases hn : (blank (normalizeCssPathData r) || lower (normalizeCssPathData r) == "none".toList) = true
      · simp only [hn, ite_true]; simp
      · have hn' : (blank (normalizeCssPathData r) || lower (normalizeCssPathData r) == "none".toList) = false := by
          simpa using hn
        simp only [hn', ite_false, Bool.false_eq_true]
        cases p (normalizeCssPathData r) <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgGeometryService"
  let f := "src/Svg.Model/Services/SvgGeometryService.cs"
  [ ⟨``fill_rule_other_nonzero, .impl, s, f, "L34-L49", ["property.fill-rule"], "Non-shapes use nonzero."⟩,
    ⟨``fill_rule_shape, .impl, s, f, "L34-L49", ["property.fill-rule"], "Shapes use their own fill-rule."⟩,
    ⟨``equivalent_other_none, .impl, s, f, "L51-L68", ["shapes.Introduction"], "Non-shapes have no equivalent path."⟩,
    ⟨``computed_d_hides_attribute, .impl, s, f, "L51-L68", ["paths.PathElement"], "An invalid CSS d hides the attribute."⟩,
    ⟨``attribute_d_without_css, .impl, s, f, "L51-L68", ["paths.PathElement"], "Without CSS d the attribute is used."⟩,
    ⟨``computed_unit_no_css, .impl, s, f, "L146-L209", ["types.BasicDataTypes"], "Without CSS the attribute value is used."⟩,
    ⟨``computed_unit_auto, .impl, s, f, "L146-L209", ["types.BasicDataTypes"], "auto sets the auto flag."⟩,
    ⟨``computed_unit_initial, .impl, s, f, "L146-L209", ["types.BasicDataTypes"], "initial gives no value."⟩,
    ⟨``computed_unit_inherit_missing, .impl, s, f, "L146-L209", ["types.BasicDataTypes"], "inherit without value gives none."⟩,
    ⟨``computed_unit_parse_failure, .impl, s, f, "L146-L209", ["implnote.ErrorProcessing"], "Unparsable values fall back."⟩,
    ⟨``circle_nonpositive_radius, .impl, s, f, "L320-L340", ["shapes.CircleElement"], "r ≤ 0 disables rendering."⟩,
    ⟨``circle_fill_type, .impl, s, f, "L320-L340", ["shapes.CircleElement", "property.fill-rule"], "Circles keep the fill type."⟩,
    ⟨``fill_type_map, .impl, s, f, "L426-L427", ["property.fill-rule"], "evenodd maps to EvenOdd."⟩,
    ⟨``computed_path_absent, .impl, s, f, "L429-L473", ["paths.PathElement"], "No CSS d means no computed path."⟩,
    ⟨``computed_path_cache_stable, .impl, s, f, "L429-L473", ["paths.PathElement"], "Cached d lookups are stable."⟩,
    ⟨``normalize_examples, .impl, s, f, "L475-L493", ["paths.PathData"], "path() wrappers and quotes are removed."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgGeometryEquivalentPaths
