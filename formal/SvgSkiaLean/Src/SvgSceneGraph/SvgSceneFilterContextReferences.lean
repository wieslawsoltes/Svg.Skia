import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — filter reference discovery

  `HasFilterDeclaration`, `GetFilterReferenceUri`, `GetFilterReferenceUris`,
  `GetLegacyFilterReferenceUri`, `TryGetRawFilterReferenceUri`, `NormalizeFilterReferenceUri`.
  SVG 1.1 §15.4 (`filter` property: `<funciri> | none | inherit`). A CSS filter list, when the
  element has one, is authoritative; otherwise the legacy `filter` property / raw attribute is used.
  Text is modelled as `List Char`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextReferences

/-- A parsed CSS filter step: a `url(...)` reference or a filter function. -/
inductive Step (U : Type)
  | uri (u : U)
  | fn (name : String)

def stepUri {U : Type} : Step U → Option U
  | .uri u => some u
  | .fn _ => none

/-- `GetFilterReferenceUris`. `css` is `TryGetCssFilterSteps` (`none` when it fails). -/
def referenceUris {U : Type} (css : Option (List (Step U))) (legacy : Option U) : List U :=
  match css with
  | some steps => steps.filterMap stepUri
  | none => legacy.toList

/-- `GetFilterReferenceUri`. -/
def referenceUri {U : Type} (css : Option (List (Step U))) (legacy : Option U) : Option U :=
  match css with
  | some steps => steps.findSome? stepUri
  | none => legacy

/-- `GetFilterReferenceUri` is the first of `GetFilterReferenceUris` (the two never disagree). -/
theorem reference_uri_is_head {U : Type} (css : Option (List (Step U))) (legacy : Option U) :
    referenceUri css legacy = (referenceUris css legacy).head? := by
  cases css with
  | none => cases legacy <;> rfl
  | some steps =>
    simp only [referenceUri, referenceUris]
    induction steps with
    | nil => rfl
    | cons s rest ih =>
      cases s with
      | uri u => rfl
      | fn n => simp only [List.findSome?, stepUri, List.filterMap_cons]; exact ih

/-- A CSS list without `url()` steps has no filter reference even if a legacy attribute exists. -/
theorem css_list_authoritative {U : Type} (names : List String) (legacy : Option U) :
    referenceUris (some (names.map Step.fn)) legacy = [] := by
  induction names with
  | nil => rfl
  | cons n rest ih => simp [referenceUris, stepUri]

/-- `HasFilterDeclaration`: a non-empty CSS list, or a legacy reference that resolves. -/
def hasDeclaration {U : Type} (css : Option (List (Step U))) (legacy : Option U) (resolves : U → Bool) : Bool :=
  match css with
  | some steps => decide (0 < steps.length)
  | none => match legacy with
    | some u => resolves u
    | none => false

theorem has_declaration_iff {U : Type} (css : Option (List (Step U))) (legacy : Option U) (res : U → Bool) :
    hasDeclaration css legacy res = true ↔
      (∃ steps, css = some steps ∧ steps ≠ []) ∨ (css = none ∧ ∃ u, legacy = some u ∧ res u = true) := by
  cases css with
  | some steps => cases steps <;> simp [hasDeclaration]
  | none => cases legacy <;> simp [hasDeclaration]

/-- `GetLegacyFilterReferenceUri`: the `filter` property unless it is `none`, else the raw attribute.
    (`NormalizeFilterReferenceUri` never returns null for a non-null URI.) -/
def legacyUri {U : Type} (prop : Option U) (isNone : U → Bool) (normalize : U → U) (raw : Option U) : Option U :=
  match prop with
  | some f => if !isNone f then some (normalize f) else raw
  | none => raw

theorem legacy_property_wins {U : Type} (f : U) (isNone : U → Bool) (n : U → U) (raw : Option U)
    (h : isNone f = false) : legacyUri (some f) isNone n raw = some (n f) := by
  simp [legacyUri, h]

theorem legacy_none_falls_back {U : Type} (prop : Option U) (isNone : U → Bool) (n : U → U) (raw : Option U)
    (h : ∀ f, prop = some f → isNone f = true) : legacyUri prop isNone n raw = raw := by
  cases prop with
  | none => rfl
  | some f => simp [legacyUri, h f rfl]

/-! ## Text level: `NormalizeFilterReferenceUri`, `TryGetRawFilterReferenceUri` -/

def ws (c : Char) : Bool := c.isWhitespace

def trim (l : List Char) : List Char := ((l.dropWhile ws).reverse.dropWhile ws).reverse

def startsUrl (t : List Char) : Bool := (t.take 4).map Char.toLower == "url(".toList

def isQuote (c : Char) : Bool := c == '"' || c == '\''

/-- Strip one pair of matching quotes. -/
def stripQuotes (t : List Char) : List Char :=
  match t with
  | c :: rest => if isQuote c && rest.getLast? == some c then trim rest.dropLast else t
  | [] => []

/-- `NormalizeFilterReferenceUri` (text part; `parse` = `Uri.TryCreate`). -/
def normText (s : List Char) : List Char :=
  let t := trim s
  if startsUrl t && t.getLast? == some ')' then stripQuotes (trim (t.drop 4).dropLast) else t

def normalize (parse : List Char → Bool) (s : List Char) : List Char :=
  if parse (normText s) then normText s else s

/-- Text that is not a `url(...)` wrapper is only trimmed. -/
theorem plain_reference_trimmed (s : List Char) (h : startsUrl (trim s) = false) : normText s = trim s := by
  simp [normText, h]

/-- Unparsable normalized text keeps the original reference. -/
theorem unparsable_keeps_original (parse : List Char → Bool) (s : List Char) (h : parse (normText s) = false) :
    normalize parse s = s := by
  simp [normalize, h]

theorem normalize_vectors :
    normText "url(#f)".toList = "#f".toList ∧ normText " URL( '#f' ) ".toList = "#f".toList ∧
    normText "url(\"#a b\")".toList = "#a b".toList ∧ normText "#g".toList = "#g".toList := by
  decide

/-- `TryGetRawFilterReferenceUri`. `consumeUrl` is `TryConsumeCssUrl` (URL text and the rest). -/
def rawUri (attr : Option (List Char)) (consumeUrl : List Char → Option (List Char × List Char))
    (parse : List Char → Bool) : Option (List Char) :=
  match attr with
  | none => none
  | some v =>
    let t := trim v
    if t.isEmpty then none
    else if t.map Char.toLower == "none".toList then none
    else match consumeUrl t with
      | some (u, rest) =>
        if rest.all ws then (if parse (normText u) then some (normText u) else some u)
        else if !t.contains '#' || t.contains '(' || !parse t then none else some (normalize parse t)
      | none => if !t.contains '#' || t.contains '(' || !parse t then none else some (normalize parse t)

/-- `none` (any case) and blank attributes carry no reference. -/
theorem raw_none_keyword (v : List Char) (c : List Char → Option (List Char × List Char)) (p : List Char → Bool)
    (h : (trim v).map Char.toLower = "none".toList) : rawUri (some v) c p = none := by
  simp only [rawUri]
  split
  · rfl
  · simp [h]

/-- A raw reference that is not a single `url()` needs a `#` fragment and no parentheses. -/
theorem raw_requires_fragment (v : List Char) (c : List Char → Option (List Char × List Char))
    (p : List Char → Bool) (hc : c (trim v) = none) (h : (trim v).contains '#' = false) :
    rawUri (some v) c p = none := by
  simp only [rawUri]
  split
  · rfl
  · split
    · rfl
    · have : '#' ∉ trim v := by simpa using h
      simp [hc, this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``reference_uri_is_head, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L474-L490", ["property.filter"],
      "GetFilterReferenceUri is the first URI GetFilterReferenceUris enumerates."⟩,
    ⟨``css_list_authoritative, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L497-L516", ["property.filter"],
      "A CSS filter list without url() steps yields no references, whatever the legacy attribute says."⟩,
    ⟨``has_declaration_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L457-L472", ["property.filter"],
      "HasFilterDeclaration: a non-empty CSS list or a resolvable legacy reference."⟩,
    ⟨``legacy_property_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L518-L530", ["property.filter"],
      "A non-none filter property is normalized and used."⟩,
    ⟨``legacy_none_falls_back, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L518-L530", ["property.filter"],
      "A missing or none filter property falls back to the raw attribute."⟩,
    ⟨``plain_reference_trimmed, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L325-L348", ["property.filter"],
      "NormalizeFilterReferenceUri only trims references that are not url() wrappers."⟩,
    ⟨``unparsable_keeps_original, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L325-L348", [],
      "An unparsable normalized reference keeps the original URI."⟩,
    ⟨``normalize_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L325-L348", ["property.filter"],
      "url(#f), URL( '#f' ) and quoted references normalize to the bare IRI."⟩,
    ⟨``raw_none_keyword, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L532-L565", ["property.filter"],
      "A raw filter attribute equal to none in any case carries no reference."⟩,
    ⟨``raw_requires_fragment, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L532-L565", ["property.filter"],
      "A raw non-url() filter value needs a # fragment to be a reference."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextReferences
