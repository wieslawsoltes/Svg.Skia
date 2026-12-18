import SvgSkiaLean.Spec.Struct.Conditional

/-!
  # SVG 1.1 §5.8.5 The `systemLanguage` attribute: guidance notes

  * Matching is exact or by prefix of the *document* tag, so a user who selects only `en-gb`
    is not served `en` content. Preference UIs should therefore guide users and add the
    primary tag (`en`), after which every document tagged with that language matches.
  * `systemLanguage` describes the intended audience, not the languages present: a Latin
    primer for English readers is tagged only `en`, so it is not chosen for Latin readers.
  * If no alternative in a `switch` matches, nothing is displayed; a final catch-all child
    (without test attributes) guarantees some content.
-/

namespace SvgSkiaLean.Spec.Struct.ConditionalProcessingSystemLanguageAttribute

open SvgSkiaLean.Spec.Struct.Conditional

def primary (tag : String) : String := String.ofList (tag.toList.takeWhile (· != '-'))

/-- Preference list after UI guidance: each preference followed by its primary tag. -/
def guided (prefs : List String) : List String := prefs.flatMap fun p => [p, primary p]

theorem guidance_adds_primary (prefs : List String) (p : String) (hp : p ∈ prefs) :
    systemLanguage (guided prefs) (some [primary p]) = true := by
  simp only [systemLanguage, List.any_cons, List.any_nil, Bool.or_false, List.any_eq_true]
  exact ⟨primary p, List.mem_flatMap.mpr ⟨p, hp, by simp⟩, by simp [langMatches]⟩

theorem unguided_misses :
    systemLanguage ["en-gb"] (some ["en"]) = false ∧
    systemLanguage (guided ["en-gb"]) (some ["en"]) = true ∧
    systemLanguage (guided ["en-gb"]) (some ["en-us"]) = true := by decide

theorem tag_audience_not_content :
    systemLanguage ["la"] (some ["en"]) = false ∧ systemLanguage ["en"] (some ["en"]) = true ∧
    systemLanguage ["la"] (some ["la", "en"]) = true := by decide

/-- A catch-all alternative: no test attributes. -/
def catchAll : Tests := {}

theorem catch_all_alternative (feat ext : String → Bool) (ul : List String) (ts : List Tests)
    (h : ∀ t ∈ ts, evalTests feat ext ul t = false) :
    switchChoice feat ext ul ts = none ∧ switchChoice feat ext ul (ts ++ [catchAll]) = some ts.length := by
  induction ts with
  | nil => exact ⟨rfl, by simpa [catchAll] using (switch_default_child feat ext ul []).1⟩
  | cons t ts ih =>
    have ht := h t (by simp)
    have ih' := ih (fun x hx => h x (by simp [hx]))
    refine ⟨?_, ?_⟩
    · rw [switch_skips_false feat ext ul t ts ht, ih'.1]; rfl
    · rw [List.cons_append, switch_skips_false feat ext ul t _ ht, ih'.2]; simp

/-- Tagging content for its audience: with only `en`, exactly users accepting English select
  it; adding the content language `la` would also select it for every Latin reader. -/
theorem audience_tag_only_en (ul : List String) :
    (systemLanguage ul (some ["en"]) = true ↔ ∃ u ∈ ul, langMatches u "en" = true) ∧
    ("la" ∈ ul → systemLanguage ul (some ["la", "en"]) = true) := by
  refine ⟨by simp [systemLanguage], fun h => ?_⟩
  simp only [systemLanguage, List.any_cons, List.any_nil, Bool.or_false, Bool.or_eq_true,
    List.any_eq_true]
  exact Or.inl ⟨"la", h, by decide⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  let a := "spec:struct.html#ConditionalProcessingSystemLanguageAttribute"
  [ ⟨``guidance_adds_primary, .spec, s, a, "-",
      ["struct.ConditionalProcessingSystemLanguageAttribute#1",
       "struct.ConditionalProcessingSystemLanguageAttribute#2", "attribute.systemLanguage"],
      "Guided preferences include the primary tag, which matches documents in that language."⟩,
    ⟨``unguided_misses, .spec, s, a, "-",
      ["struct.ConditionalProcessingSystemLanguageAttribute#1",
       "struct.ConditionalProcessingSystemLanguageAttribute#2"],
      "Selecting only en-gb misses en content; adding en (guidance) fixes it."⟩,
    ⟨``audience_tag_only_en, .spec, s, a, "-",
      ["struct.ConditionalProcessingSystemLanguageAttribute#3", "attribute.systemLanguage"],
      "For every user: an en-only tag selects exactly English readers; adding la admits Latin readers."⟩,
    ⟨``tag_audience_not_content, .spec, s, a, "-",
      ["struct.ConditionalProcessingSystemLanguageAttribute#3"],
      "Tagging a Latin primer only en targets English readers, not Latin readers."⟩,
    ⟨``catch_all_alternative, .spec, s, a, "-",
      ["struct.ConditionalProcessingSystemLanguageAttribute#4"],
      "A switch with no matching child shows nothing; a final catch-all child is always chosen."⟩ ]

end SvgSkiaLean.Spec.Struct.ConditionalProcessingSystemLanguageAttribute
