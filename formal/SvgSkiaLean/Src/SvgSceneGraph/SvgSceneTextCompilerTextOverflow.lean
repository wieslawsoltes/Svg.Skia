import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part25.cs — `text-overflow`, inline size and CSS references

  `ResolveTextOverflowMarker` (`clip` → none, `ellipsis` → U+2026, a quoted string → its
  content), `TryUnquoteCssString`, `CreateEllipsizedInlineSizeTextRuns` (text runs trimmed to
  `inlineSize − markerAdvance`, then the marker), `CreateInlineSizeTextRuns`, `TryGetInlineSize`
  (`auto`/blank → none, negative sizes rejected), `TryCreateCssReferenceUriText` (strip `url( )`
  and quotes), `IsCssBasicShapeFunction`, `IsCssImageShapeFunction` and `SplitShapeAtKeyword`.
  Strings are `List Char` already trimmed and lower-cased where the C# compares
  case-insensitively; text measurement (`TakeTextByAdvance`) is an opaque function per run.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextOverflow

/-- `TryUnquoteCssString`. -/
def unquote (v : List Char) : Option (List Char) :=
  match v with
  | q :: rest@(_ :: _) =>
    if (q = '"' ∨ q = '\'') ∧ rest.getLast? = some q then some rest.dropLast else none
  | _ => none

theorem unquote_round_trip (s : List Char) : unquote ('"' :: s ++ ['"']) = some s := by
  cases s with
  | nil => simp [unquote]
  | cons c cs =>
    show unquote ('"' :: (c :: (cs ++ ['"']))) = some (c :: cs)
    unfold unquote
    have e1 : (c :: (cs ++ ['"'])).getLast? = some '"' := List.getLast?_concat (l := c :: cs)
    have e2 : (c :: (cs ++ ['"'])).dropLast = c :: cs := List.dropLast_concat (l₁ := c :: cs)
    simp [e1, e2]

/-- `ResolveTextOverflowMarker` (`none` = no marker). -/
def marker (v : Option (List Char)) : Option (List Char) :=
  match v with
  | none => none
  | some t =>
    if t.all Char.isWhitespace || t = "clip".toList then none
    else if t = "ellipsis".toList then some ['\u2026']
    else unquote t

theorem marker_vectors : marker (some "clip".toList) = none ∧ marker (some "ellipsis".toList) = some ['…'] ∧
    marker (some "'>>'".toList) = some ">>".toList ∧ marker (some "fade".toList) = none ∧ marker none = none := by
  decide

/-- One run of `CreateEllipsizedInlineSizeTextRuns`: `take remaining` = (advance of the kept
    prefix, prefix non-empty, whole run kept). -/
abbrev Run := Rat → Rat × Bool × Bool

def ellipsize (avail : Rat) : Rat → List Run → List Rat
  | _, [] => []
  | used, r :: rs =>
    if avail - used ≤ 0 then []
    else
      let t := r (avail - used)
      let out := if t.2.1 then [t.1] else []
      let used' := if t.2.1 then used + t.1 else used
      if !t.2.2 then out else out ++ ellipsize avail used' rs

/-- When every `TakeTextByAdvance` call respects its budget, the kept text never exceeds the
    space left for it. -/
theorem ellipsize_fits (avail : Rat) (rs : List Run) (hr : ∀ r ∈ rs, ∀ rem, (r rem).1 ≤ rem) :
    ∀ used, used + (ellipsize avail used rs).sum ≤ max used avail := by
  induction rs with
  | nil => intro used; simp [ellipsize]; grind
  | cons r rs ih =>
    intro used
    have hb := hr r (by simp) (avail - used)
    have ih' := ih (fun x hx => hr x (by simp [hx]))
    simp only [ellipsize]
    split
    · simp; grind
    · rename_i hpos
      generalize r (avail - used) = t at *
      obtain ⟨a, ne, comp⟩ := t
      have h1 := ih' used
      have h2 := ih' (used + a)
      cases ne <;> cases comp <;> simp at * <;> grind

/-- The marker advance is reserved: text runs get at most `max 0 (inlineSize − marker)`. -/
def available (inlineSize markerAdvance : Rat) : Rat := max 0 (inlineSize - markerAdvance)

theorem ellipsized_text_fits (w m : Rat) (rs : List Run) (hr : ∀ r ∈ rs, ∀ rem, (r rem).1 ≤ rem) :
    (ellipsize (available w m) 0 rs).sum ≤ available w m := by
  have := ellipsize_fits (available w m) rs hr 0
  unfold available at *; grind

/-- `CreateInlineSizeTextRuns`: empty runs are dropped. -/
def inlineRuns (rs : List (List Char × Rat)) : List (List Char × Rat) := rs.filter (!·.1.isEmpty)

theorem inline_runs_nonempty (rs : List (List Char × Rat)) : ∀ r ∈ inlineRuns rs, r.1 ≠ [] := by
  intro r hr; simp [inlineRuns] at hr; exact hr.2

/-- `TryGetInlineSize` (`parsed` = resolved unit value, `none` when parsing throws). -/
def inlineSize (raw : List Char) (parsed : Option Rat) : Option Rat :=
  if raw.all Char.isWhitespace || raw = "auto".toList then none
  else match parsed with | some v => if 0 ≤ v then some v else none | none => none

theorem inline_size_nonneg (raw : List Char) (p : Option Rat) (v : Rat) (h : inlineSize raw p = some v) : 0 ≤ v := by
  unfold inlineSize at h; repeat' split at h
  all_goals simp_all

theorem inline_size_auto (p : Option Rat) : inlineSize "auto".toList p = none := by simp [inlineSize]

/-- `TryCreateCssReferenceUriText`: strip `url( … )`, then one pair of matching quotes. -/
def stripUrl (v : List Char) : List Char :=
  if "url(".toList.isPrefixOf v && v.getLast? == some ')' then ((v.drop 4).dropLast) else v

def stripQuotes (v : List Char) : List Char :=
  match v with
  | q :: rest@(_ :: _) => if (q = '"' ∨ q = '\'') ∧ rest.getLast? = some q then rest.dropLast else v
  | _ => v

def referenceText (v : List Char) : Option (List Char) :=
  let r := stripQuotes (stripUrl v)
  if r.all Char.isWhitespace then none else some r

theorem reference_text_vectors : referenceText "url('#clip')".toList = some "#clip".toList ∧
    referenceText "\"#a\"".toList = some "#a".toList ∧ referenceText "url()".toList = none := by decide

/-- `IsCssBasicShapeFunction` / `IsCssImageShapeFunction`. -/
def isBasicShape (v : List Char) : Bool :=
  (["inset(", "circle(", "ellipse(", "polygon("].any fun p => p.toList.isPrefixOf v) && v.getLast? == some ')'

def isImageShape (v : List Char) : Bool := "url(".toList.isPrefixOf v && v.getLast? == some ')'

/-- A value is never both a basic shape and an image (`url(`) shape. -/
theorem basic_image_exclusive (v : List Char) : ¬ (isBasicShape v = true ∧ isImageShape v = true) := by
  rintro ⟨h1, h2⟩
  simp only [isImageShape, Bool.and_eq_true] at h2
  obtain ⟨hp, -⟩ := h2
  obtain ⟨t, rfl⟩ := List.isPrefixOf_iff_prefix.mp hp
  simp [isBasicShape] at h1

theorem image_shape_vector : isImageShape "url(#img)".toList = true ∧ isBasicShape "circle(5px)".toList = true := by
  decide

/-- `SplitShapeAtKeyword`: split around the first `" keyword "`. -/
def splitAt (v kw : List Char) : List Char × List Char :=
  let m := ' ' :: kw ++ [' ']
  match (List.range v.length).find? (fun i => m.isPrefixOf (v.drop i)) with
  | some i => (v.take i, v.drop (i + m.length))
  | none => (v, [])

theorem split_at_vector : splitAt "circle(5px) at 1px 2px".toList "at".toList = ("circle(5px)".toList, "1px 2px".toList) ∧
    splitAt "circle(5px)".toList "at".toList = ("circle(5px)".toList, []) := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part25.cs"
  [ ⟨``split_at_vector, .impl, s, f, "L21-L34", [], "SplitShapeAtKeyword splits around the first spaced keyword."⟩,
    ⟨``basic_image_exclusive, .impl, s, f, "L134-L142", [], "Basic shapes and url() image shapes are exclusive."⟩,
    ⟨``image_shape_vector, .impl, s, f, "L144-L149", [], "IsCssImageShapeFunction recognises url( … )."⟩,
    ⟨``reference_text_vectors, .impl, s, f, "L374-L405", ["attribute.xlink:href"], "TryCreateCssReferenceUriText strips url() and quotes."⟩,
    ⟨``inline_size_nonneg, .impl, s, f, "L407-L433", [], "TryGetInlineSize rejects negative inline sizes."⟩,
    ⟨``marker_vectors, .impl, s, f, "L435-L453", [], "text-overflow: clip has no marker, ellipsis is U+2026, strings are unquoted."⟩,
    ⟨``unquote_round_trip, .impl, s, f, "L455-L471", [], "TryUnquoteCssString inverts double quoting."⟩,
    ⟨``inline_runs_nonempty, .impl, s, f, "L473-L485", [], "CreateInlineSizeTextRuns drops empty runs."⟩,
    ⟨``ellipsize_fits, .impl, s, f, "L487-L529", [], "Ellipsized runs never exceed the advance left for them."⟩,
    ⟨``ellipsized_text_fits, .impl, s, f, "L547-L589", [], "The ellipsis marker's advance is reserved from the inline size."⟩,
    ⟨``inline_size_auto, .impl, s, f, "L407-L433", [], "inline-size: auto disables the inline-size layout."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextOverflow
