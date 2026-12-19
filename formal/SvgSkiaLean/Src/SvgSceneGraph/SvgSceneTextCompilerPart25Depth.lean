import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part25.cs — quantified laws

  Splitting at ` keyword `, CSS image-shape detection and CSS reference URI extraction.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart25Depth

def lowerEq (a b : List Char) : Bool := a.map Char.toLower == b.map Char.toLower

/-- First index where `m` occurs (ignoring case), as `IndexOf(marker, OrdinalIgnoreCase)`. -/
def indexOfCI (v m : List Char) : Option Nat :=
  (List.range (v.length + 1)).find? (fun i => decide (i + m.length ≤ v.length) && lowerEq ((v.drop i).take m.length) m)

/-- `SplitShapeAtKeyword`: split around the first ` keyword `. -/
def splitAtKeyword (v kw : List Char) : List Char × List Char :=
  let m := ' ' :: kw ++ [' ']
  match indexOfCI v m with
  | none => (v, [])
  | some i => (v.take i, v.drop (i + m.length))

/-- Without the marker the value is left whole; otherwise the value is exactly the text before,
    an occurrence of ` keyword ` (ignoring case), and the text after. -/
theorem split_at_keyword_occurrence (v kw : List Char) :
    (indexOfCI v (' ' :: kw ++ [' ']) = none → splitAtKeyword v kw = (v, [])) ∧
    (∀ i, indexOfCI v (' ' :: kw ++ [' ']) = some i →
      ∃ occ, v = (splitAtKeyword v kw).1 ++ occ ++ (splitAtKeyword v kw).2 ∧
        lowerEq occ (' ' :: kw ++ [' ']) = true) := by
  constructor
  · intro h; simp only [splitAtKeyword, h]
  · intro i h
    have hp := List.find?_some h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hp
    refine ⟨(v.drop i).take (' ' :: kw ++ [' ']).length, ?_, hp.2⟩
    simp only [splitAtKeyword, h]
    rw [List.append_assoc, ← List.drop_drop, List.take_append_drop, List.take_append_drop]

def ws (c : Char) : Bool := c.isWhitespace

def trim (v : List Char) : List Char := ((v.dropWhile ws).reverse.dropWhile ws).reverse

def url : List Char := ['u', 'r', 'l', '(']

/-- `IsCssImageShapeFunction`. -/
def isImageShape (v : List Char) : Bool :=
  let t := trim v
  lowerEq (t.take 4) url && decide (4 ≤ t.length) && t.getLast? == some ')'

theorem drop_while_ws_prefix (w v : List Char) (h : ∀ c ∈ w, ws c = true) :
    (w ++ v).dropWhile ws = v.dropWhile ws := by
  induction w with
  | nil => rfl
  | cons c cs ih => simp [h c (by simp), ih (fun x hx => h x (by simp [hx]))]

/-- Leading whitespace does not matter, and an image shape always ends with `)`. -/
theorem is_image_shape_whitespace (w v : List Char) (h : ∀ c ∈ w, ws c = true) :
    isImageShape (w ++ v) = isImageShape v ∧
    (isImageShape v = true → (trim v).getLast? = some ')') := by
  refine ⟨by simp [isImageShape, trim, drop_while_ws_prefix w v h], fun hi => ?_⟩
  simp only [isImageShape, Bool.and_eq_true, beq_iff_eq] at hi
  exact hi.2

/-- `TryCreateCssReferenceUris`: `matches` are the `url(...)` group texts (already unquoted);
    without matches the whole value must be a single reference. -/
def referenceUris {U : Type} (blank : Bool) (ms0 : List (List Char)) (single : Option U)
    (parse : List Char → Option U) : Option (List U) :=
  if blank then none else
  match ms0 with
  | [] => single.map (fun u => [u])
  | ms => ms.mapM parse

theorem map_m_length {U : Type} (parse : List Char → Option U) (ms : List (List Char)) (us : List U)
    (h : ms.mapM parse = some us) : us.length = ms.length := by
  induction ms generalizing us with
  | nil => simp at h; subst h; rfl
  | cons m rest ih =>
    simp only [List.mapM_cons] at h
    cases hp : parse m with
    | none => simp [hp] at h
    | some u =>
      cases hr : rest.mapM parse with
      | none => simp [hp, hr] at h
      | some us' =>
        simp [hp, hr] at h
        subst h
        simp [ih us' hr]

/-- Reference lists are all-or-nothing: blank values give none; a value without `url()` yields
    exactly its single reference; otherwise every match must parse and each yields one URI. -/
theorem reference_uris_all_or_nothing {U : Type} (blank : Bool) (ms0 : List (List Char))
    (single : Option U) (parse : List Char → Option U) :
    (blank = true → referenceUris blank ms0 single parse = none) ∧
    (∀ us, referenceUris blank ms0 single parse = some us →
      ms0 ≠ [] → us.length = ms0.length) ∧
    (∀ us, referenceUris blank ms0 single parse = some us → us.length = max ms0.length 1) := by
  refine ⟨fun h => by simp [referenceUris, h], fun us h => ?_, fun us h => ?_⟩
  · intro hm
    unfold referenceUris at h
    split at h
    · simp at h
    · split at h
      · exact absurd rfl hm
      · exact map_m_length parse _ us h
  · unfold referenceUris at h
    split at h
    · simp at h
    · split at h
      · obtain ⟨u, _, rfl⟩ := Option.map_eq_some_iff.mp h; simp
      · rename_i ms hne
        have := map_m_length parse _ us h
        have hl : ms0.length ≠ 0 := fun e => hne (List.eq_nil_of_length_eq_zero e)
        rw [this]; omega

/-- Unquote a value wrapped in matching single or double quotes. -/
def unquote (v : List Char) : List Char :=
  match v with
  | q :: rest => if (q = '\'' ∨ q = '"') ∧ rest.getLast? = some q then rest.dropLast else v
  | [] => []

/-- The normalisation of `TryCreateCssReferenceUriText`: trim, unwrap `url(...)`, unquote. -/
def normalizeReference (v : List Char) : List Char :=
  let t := trim v
  let t := if lowerEq (t.take 4) url && decide (5 ≤ t.length) && t.getLast? == some ')' then
    trim ((t.drop 4).dropLast) else t
  unquote t

/-- `TryCreateCssReferenceUriText`: the normalised text must be non-blank and parse. -/
def referenceUriText {U : Type} (parse : List Char → Option U) (v : List Char) : Option (U × List Char) :=
  if (normalizeReference v).all ws then none
  else (parse (normalizeReference v)).map (fun u => (u, normalizeReference v))

theorem trim_url_wrapped (x : List Char) :
    trim (url ++ x ++ [')']) = url ++ x ++ [')'] := by
  have h1 : (url ++ x ++ [')']).dropWhile ws = url ++ x ++ [')'] := by
    simp [url, ws]
  have h2 : (url ++ x ++ [')']).reverse.dropWhile ws = (url ++ x ++ [')']).reverse := by
    simp [List.reverse_append, ws]
  simp only [trim, h1, h2, List.reverse_reverse]

/-- Wrapping a trimmed reference in `url( … )` does not change its normalised text, and a
    successful result always carries a non-blank normalised text that parses. -/
theorem reference_uri_text_url_transparent {U : Type} (parse : List Char → Option U) (x : List Char)
    (hx : trim x = x) :
    normalizeReference (url ++ x ++ [')']) = unquote x ∧
    (∀ u n v, referenceUriText parse v = some (u, n) → n.all ws = false ∧ parse n = some u) := by
  constructor
  · simp only [normalizeReference, trim_url_wrapped]
    have hl : lowerEq ((url ++ x ++ [')']).take 4) url = true := by simp [lowerEq, url]
    have hlen : 5 ≤ (url ++ x ++ [')']).length := by simp [url]
    simp only [hl, hlen, decide_true, Bool.true_and, List.getLast?_append, List.getLast?_singleton,
      Option.some_or, beq_self_eq_true, ↓reduceIte]
    simp [url, hx]
  · intro u n v h
    unfold referenceUriText at h
    split at h
    · simp at h
    · rename_i hb
      obtain ⟨u', hu, he⟩ := Option.map_eq_some_iff.mp h
      simp only [Prod.mk.injEq] at he
      obtain ⟨rfl, rfl⟩ := he
      exact ⟨by simpa using hb, hu⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part25"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part25.cs"
  [ ⟨``split_at_keyword_occurrence, .impl, s, f, "L21-L34", [], "Shapes split around the first ' keyword ' occurrence, or stay whole."⟩,
    ⟨``is_image_shape_whitespace, .impl, s, f, "L144-L149", [], "Image shape detection ignores leading whitespace and requires a closing parenthesis."⟩,
    ⟨``reference_uris_all_or_nothing, .impl, s, f, "L363-L403", [], "CSS reference URI lists are all-or-nothing, one URI per url() or the single value."⟩,
    ⟨``reference_uri_text_url_transparent, .impl, s, f, "L410-L441", [], "url() wrapping does not change a reference's normalised text; results are non-blank and parse."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart25Depth
