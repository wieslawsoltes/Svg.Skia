import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryAttributeRouting
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryPropertyValues

/-!
  # src/Svg.Custom/Compatibility/SvgElementFactory.cs — general laws of attribute routing

  Quantified companions of `SvgElementFactoryAttributeRouting` and `SvgElementFactoryPropertyValues`:
  * `CreateDocument` succeeds exactly for an `svg` root with a reader;
  * DOM attribute names keep unprefixed names and join prefixed ones with `:`;
  * only foreign namespaces are unbindable, and SVG 2 geometry names are never presentation attributes;
  * opacity, geometry and script attribute names are exactly their listed sets (every script name
    starts with `on` and has at least four characters, matching the fast-path check);
  * percentage opacities always normalise into [0, 1], and only malformed percentages are ignored;
  * computed-style declarations are kept exactly for filter functions, multi-keyword `white-space`
    and geometry keywords, never for `filter: none` or a single `url()`;
  * event attributes are known script names declared as events by the element type.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryGeneral

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryAttributeRouting
  (Str createDocument domAttributeName Ns canBind svg2Geometry isStyleAttribute scriptNames isKnownScript
   eventNames isEventAttribute)
open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryPropertyValues
  (opacityNames isOpacity geometryNames isGeometry clamp percentageOpacity isSingleUrl keepFilter
   multiKeywordWhiteSpace geometryKeyword keepComputed trim)

/-! ## Documents and names -/

theorem create_document_ok_iff (hasReader : Bool) (n : Str) :
    createDocument hasReader n = .ok () ↔ hasReader = true ∧ n = "svg".toList := by
  unfold createDocument
  cases hasReader <;> simp

theorem dom_name_unprefixed (n : Str) : domAttributeName [] n = n := by
  simp [domAttributeName, SvgElementFactoryAttributeRouting.lower]

theorem dom_name_prefixed (p n : Str) (hp : p ≠ [])
    (hx : ¬ (SvgElementFactoryAttributeRouting.lower p = "xlink".toList ∧
      SvgElementFactoryAttributeRouting.lower n = "href".toList)) :
    domAttributeName p n = p ++ [':'] ++ n := by
  unfold domAttributeName
  split
  · rename_i h; simp at h; exact absurd h hx
  · simp [hp]

theorem can_bind_false_iff (ns : Ns) : canBind ns = false ↔ ns = .other := by
  cases ns <;> simp [canBind]

theorem style_attribute_iff (isStyleName isCssOnly : Bool) (n : Str) :
    isStyleAttribute isStyleName isCssOnly n = true ↔
      isStyleName = true ∧ isCssOnly = false ∧ n ∉ svg2Geometry := by
  simp [isStyleAttribute, and_assoc]

theorem svg2_geometry_never_style (isStyleName isCssOnly : Bool) (n : Str) (h : n ∈ svg2Geometry) :
    isStyleAttribute isStyleName isCssOnly n = false := by
  simp [isStyleAttribute, h]

/-! ## Name sets -/

theorem opacity_iff (n : Str) : isOpacity n = true ↔ n ∈ opacityNames := by
  simp [isOpacity]

/-- Every opacity attribute name ends in `opacity`. -/
theorem opacity_names_suffix (n : Str) (h : isOpacity n = true) : "opacity".toList.isSuffixOf n = true := by
  rw [opacity_iff] at h
  revert n
  decide

theorem geometry_iff (n : Str) :
    isGeometry n = true ↔ SvgElementFactoryPropertyValues.lower n ∈ geometryNames := by
  simp [isGeometry]

theorem known_script_iff (n : Str) :
    isKnownScript n = true ↔ SvgElementFactoryAttributeRouting.lower n ∈ scriptNames := by
  simp [isKnownScript]

/-- The C# fast path (at least four characters, starting with `on`) never rejects a known name. -/
theorem known_script_prefix (n : Str) (h : isKnownScript n = true) :
    4 ≤ (SvgElementFactoryAttributeRouting.lower n).length ∧
      (SvgElementFactoryAttributeRouting.lower n).take 2 = "on".toList := by
  rw [known_script_iff] at h
  generalize SvgElementFactoryAttributeRouting.lower n = m at h ⊢
  revert m
  decide

/-! ## Opacity percentages -/

theorem clamp_unit_range (v : Rat) : 0 ≤ clamp v 0 1 ∧ clamp v 0 1 ≤ 1 := by
  unfold clamp; split <;> (try split) <;> grind

/-- A normalised percentage opacity is always in [0, 1]. -/
theorem percentage_opacity_range (a b : Bool) (p : Option Rat) (ig : Bool) (r : Rat)
    (h : percentageOpacity a b p = (ig, some r)) : 0 ≤ r ∧ r ≤ 1 := by
  unfold percentageOpacity at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · simp only [Prod.mk.injEq, Option.some.injEq] at h
      rw [← h.2]
      exact clamp_unit_range _

/-- Only malformed percentages on opacity attributes are ignored. -/
theorem percentage_opacity_ignored_iff (a b : Bool) (p : Option Rat) :
    (percentageOpacity a b p).1 = true ↔ a = true ∧ b = true ∧ p = none := by
  unfold percentageOpacity
  cases a <;> cases b <;> simp
  cases p <;> simp

theorem percentage_opacity_other_names (b : Bool) (p : Option Rat) : percentageOpacity false b p = (false, none) := by
  simp [percentageOpacity]

/-! ## Computed-style declarations -/

theorem single_url_shape (v : Str) (h : isSingleUrl v = true) :
    6 ≤ v.length ∧ v.getLast? = some ')' ∧ SvgElementFactoryPropertyValues.lower (v.take 4) = "url(".toList := by
  unfold isSingleUrl at h
  split at h
  · contradiction
  · rename_i hc
    simp only [Bool.or_eq_true, decide_eq_true_eq, bne_iff_ne, ne_eq, not_or, Decidable.not_not] at hc
    exact ⟨by omega, hc.2, hc.1.2⟩

theorem keep_filter_name (n v : Str) (h : keepFilter n v = true) :
    SvgElementFactoryPropertyValues.lower n = "filter".toList := by
  simp only [keepFilter, Bool.and_eq_true, beq_iff_eq] at h
  exact h.1.1

theorem keep_filter_drops_url (n v : Str) (h : isSingleUrl (trim v) = true) : keepFilter n v = false := by
  simp [keepFilter, h]

theorem keep_filter_drops_none (n v : Str) (h : SvgElementFactoryPropertyValues.lower (trim v) = "none".toList) :
    keepFilter n v = false := by
  simp [keepFilter, h]

theorem multi_keyword_iff (n : Str) (k : Nat) (p : Bool) :
    multiKeywordWhiteSpace n k p = true ↔
      SvgElementFactoryPropertyValues.lower n = "white-space".toList ∧ 1 < k ∧ p = true := by
  simp [multiKeywordWhiteSpace, and_assoc]

theorem keep_computed_iff (n v : Str) (k : Nat) (p : Bool) :
    keepComputed n v k p = true ↔
      keepFilter n v = true ∨ multiKeywordWhiteSpace n k p = true ∨
        (isGeometry n = true ∧ geometryKeyword v = true) := by
  simp [keepComputed, or_assoc]

/-! ## Event attributes -/

theorem event_names_mem (props : List (Bool × Str)) (x : Str) :
    x ∈ eventNames props ↔
      ∃ p ∈ props, p.1 = true ∧ p.2 ≠ [] ∧ SvgElementFactoryAttributeRouting.lower p.2 = x := by
  simp [eventNames, and_assoc]

theorem event_names_length (props : List (Bool × Str)) : (eventNames props).length ≤ props.length := by
  simp only [eventNames, List.length_map]
  exact List.length_filter_le _ _

theorem event_attribute_known (props : List (Bool × Str)) (n : Str) (h : isEventAttribute props n = true) :
    isKnownScript n = true := by
  simp only [isEventAttribute, Bool.and_eq_true] at h
  exact h.1

theorem event_attribute_declared (props : List (Bool × Str)) (n : Str) (h : isEventAttribute props n = true) :
    SvgElementFactoryAttributeRouting.lower n ∈ eventNames props := by
  simp only [isEventAttribute, Bool.and_eq_true, List.contains_iff_mem] at h
  exact h.2

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementFactory"
  let f := "src/Svg.Custom/Compatibility/SvgElementFactory.cs"
  let pa := ["styling.UsingPresentationAttributes"]
  [ ⟨``create_document_ok_iff, .impl, s, f, "L49-L62", ["struct.SVGElement"],
      "A document is created exactly for an svg root with a reader."⟩,
    ⟨``dom_name_unprefixed, .impl, s, f, "L232-L241", [], "Unprefixed attribute names are kept."⟩,
    ⟨``dom_name_prefixed, .impl, s, f, "L232-L241", ["linking.xlinkRefAttrs"],
      "Prefixed names other than xlink:href are joined with a colon."⟩,
    ⟨``can_bind_false_iff, .impl, s, f, "L243-L249", ["extend.ForeignNamespaces"], "Only foreign namespaces are unbindable."⟩,
    ⟨``style_attribute_iff, .impl, s, f, "L251-L256", pa, "Presentation attributes are characterised."⟩,
    ⟨``svg2_geometry_never_style, .impl, s, f, "L251-L256", pa, "SVG 2 geometry names are never presentation attributes."⟩,
    ⟨``opacity_iff, .impl, s, f, "L277-L290", ["masking.ObjectAndGroupOpacityProperties"], "Opacity names are exactly the listed five."⟩,
    ⟨``opacity_names_suffix, .impl, s, f, "L277-L290", [], "Every opacity name ends in opacity."⟩,
    ⟨``percentage_opacity_range, .impl, s, f, "L322-L345", ["masking.ObjectAndGroupOpacityProperties"],
      "Normalised percentage opacities are always in [0, 1]."⟩,
    ⟨``percentage_opacity_ignored_iff, .impl, s, f, "L322-L345", [], "Only malformed opacity percentages are ignored."⟩,
    ⟨``percentage_opacity_other_names, .impl, s, f, "L322-L345", [], "Other attributes are never normalised."⟩,
    ⟨``keep_computed_iff, .impl, s, f, "L457-L466", pa, "Kept computed-style declarations are characterised."⟩,
    ⟨``keep_filter_name, .impl, s, f, "L468-L478", ["filters.FilterProperty"], "Only filter declarations are kept as filters."⟩,
    ⟨``keep_filter_drops_url, .impl, s, f, "L468-L478", ["filters.FilterProperty"], "A single url() filter is not kept."⟩,
    ⟨``keep_filter_drops_none, .impl, s, f, "L468-L478", ["filters.FilterProperty"], "filter: none is not kept."⟩,
    ⟨``single_url_shape, .impl, s, f, "L480-L521", ["linking.IRIReference"],
      "A single url() reference starts with url( and ends with )."⟩,
    ⟨``multi_keyword_iff, .impl, s, f, "L523-L528", ["text.WhiteSpace"], "Multi-keyword white-space declarations are characterised."⟩,
    ⟨``geometry_iff, .impl, s, f, "L530-L545", [], "Geometry names are exactly the listed thirteen, in any case."⟩,
    ⟨``event_attribute_known, .impl, s, f, "L557-L569", [], "Event attributes are known script names."⟩,
    ⟨``event_attribute_declared, .impl, s, f, "L557-L569", [], "Event attributes are declared by the element type."⟩,
    ⟨``known_script_iff, .impl, s, f, "L571-L627", [], "Script names are exactly the listed 21, in any case."⟩,
    ⟨``known_script_prefix, .impl, s, f, "L571-L627", [], "The on-prefix fast path never rejects a known script name."⟩,
    ⟨``event_names_mem, .impl, s, f, "L629-L642", [], "Event names are exactly the named event properties."⟩,
    ⟨``event_names_length, .memory, s, f, "L629-L642", [], "The event name set is no larger than the property list."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryGeneral
