import SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderMatching

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.cs — general laws of typeface matching and caches

  Quantified companions of `SkiaSvgAssetLoaderMatching`:
  * image alpha exists exactly for decoded images with positive size and has one byte per pixel;
  * distinct renderable code points have no duplicates and are exactly the kept code points;
  * combining marks, variation selectors and bidi controls are span glue, ASCII letters never are;
    surrogate pairs decode to supplementary code points;
  * synthetic bold keeps the heavier of resolved and requested weight; synthetic slant only
    applies to upright faces;
  * provider typefaces come from one of the three sources, caches are rebuilt exactly when the
    providers change, and trimmed caches stay within their limits.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderGeneral

open SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderMatching

/-! ## Images and code points -/

theorem alpha_length_some_iff (d : Option (Nat × Nat)) (n : Nat) :
    alphaLength d = some n ↔ ∃ w h, d = some (w, h) ∧ 0 < w ∧ 0 < h ∧ n = w * h := by
  rcases d with _ | ⟨w, h⟩
  · simp [alphaLength]
  · simp only [alphaLength]
    split <;> grind

/-- The fold behind `CollectDistinctRenderableCodepoints`. -/
def collectStep (keep : Nat → Bool) (acc : List Nat) (c : Nat) : List Nat :=
  if keep c && !acc.contains c then acc ++ [c] else acc

theorem collect_fold_nodup (keep : Nat → Bool) (cps acc : List Nat) (h : acc.Nodup) :
    (cps.foldl (collectStep keep) acc).Nodup := by
  induction cps generalizing acc with
  | nil => exact h
  | cons c cs ih =>
    simp only [List.foldl_cons]
    apply ih
    unfold collectStep
    split
    · rename_i hc
      have hn : c ∉ acc := by simp at hc; exact hc.2
      rw [List.nodup_append]
      refine ⟨h, by simp, ?_⟩
      intro a ha b hb
      simp at hb; subst hb
      intro e; subst e; exact hn ha
    · exact h

theorem collect_fold_mem (keep : Nat → Bool) (cps acc : List Nat) (x : Nat) :
    x ∈ cps.foldl (collectStep keep) acc ↔ x ∈ acc ∨ (x ∈ cps ∧ keep x = true) := by
  induction cps generalizing acc with
  | nil => simp
  | cons c cs ih =>
    simp only [List.foldl_cons, ih, collectStep]
    split <;> rename_i hc <;> simp at hc <;> simp <;> grind

/-- Distinct renderable code points have no duplicates. -/
theorem distinct_visible_nodup (keep : Nat → Bool) (cps : List Nat) : (distinctVisible keep cps).Nodup :=
  collect_fold_nodup keep cps [] List.nodup_nil

/-- Distinct renderable code points are exactly the kept code points of the text. -/
theorem distinct_visible_mem (keep : Nat → Bool) (cps : List Nat) (x : Nat) :
    x ∈ distinctVisible keep cps ↔ x ∈ cps ∧ keep x = true := by
  have := collect_fold_mem keep cps [] x
  simp only [List.not_mem_nil, false_or] at this
  exact this

theorem combining_marks_glue (cp : Nat) (m w : Bool) (h1 : 0x0300 ≤ cp) (h2 : cp ≤ 0x036F) : isGlue cp m w = true := by
  simp [isGlue]; omega

theorem variation_selectors_glue (cp : Nat) (m w : Bool) (h1 : 0xFE00 ≤ cp) (h2 : cp ≤ 0xFE0F) : isGlue cp m w = true := by
  simp [isGlue]; omega

/-- Below the combining marks only whitespace and marks are glue. -/
theorem low_code_points_not_glue (cp : Nat) (h : cp < 0x0300) : isGlue cp false false = false := by
  simp [isGlue]; omega

/-- Surrogate pairs decode to supplementary code points. -/
theorem surrogate_pair_range (hi lo : Nat) (h1 : 0xD800 ≤ hi) (h2 : hi ≤ 0xDBFF) (h3 : 0xDC00 ≤ lo) (h4 : lo ≤ 0xDFFF) :
    0x10000 ≤ surrogatePair hi lo ∧ surrogatePair hi lo ≤ 0x10FFFF := by
  unfold surrogatePair; omega

theorem explicit_family_nonempty (f : Option String) (n : String) (h : explicitFamily f = some n) : n ≠ "" := by
  simp only [explicitFamily, Option.filter_eq_some_iff, Bool.not_eq_true', String.isEmpty_eq_false_iff] at h
  exact h.2

/-! ## Synthetic styles -/

theorem shim_weight_max (r w : Nat) : shimWeight r (some w) = max r w := by
  simp only [shimWeight]; split <;> omega

theorem shim_weight_ge (r : Nat) (req : Option Nat) : r ≤ shimWeight r req := by
  cases req with
  | none => exact Nat.le_refl _
  | some w => rw [shim_weight_max]; exact Nat.le_max_left _ _

theorem shim_slant_non_upright (req face : Nat) : shimSlant false req face = face := by
  simp [shimSlant]

theorem shim_slant_cases (u : Bool) (req face : Nat) : shimSlant u req face = req ∨ shimSlant u req face = face := by
  unfold shimSlant; split <;> simp

/-! ## Providers and caches -/

theorem provider_typeface_source (c : Option (Option Nat)) (s f : Option Nat) (t : Nat)
    (h : providerTypeface c s f = some t) : c = some (some t) ∨ s = some t ∨ f = some t := by
  unfold providerTypeface at h
  split at h
  · simp at h; subst h; exact Or.inl rfl
  · split at h
    · simp at h; subst h; exact Or.inr (Or.inl rfl)
    · exact Or.inr (Or.inr h)

theorem clear_on_change_false_iff (same : Bool) (a b : Int) :
    clearOnChange same a b = false ↔ same = true ∧ a = b := by
  simp [clearOnChange]

theorem trim_iff (c l : Nat) : trim c l = true ↔ l < c := by
  simp [trim]

theorem trim_both_bounded (a la b lb : Nat) : (trimBoth a la b lb).1 ≤ la ∧ (trimBoth a la b lb).2 ≤ lb := by
  simp only [trimBoth]; constructor <;> split <;> omega

theorem prune_refs_length (t : Nat) (r : List Bool) : (pruneRefs t r).length ≤ r.length := by
  unfold pruneRefs; split
  · exact Nat.le_refl _
  · exact List.length_filter_le _ _

theorem prune_refs_under_threshold (t : Nat) (r : List Bool) (h : r.length ≤ t) : pruneRefs t r = r := by
  simp [pruneRefs, h]

theorem paint_cache_hit_iff (e : Option (Bool × Bool)) : paintCache e = true ↔ e = some (true, true) := by
  cases e with
  | none => simp [paintCache]
  | some p => obtain ⟨a, b⟩ := p; cases a <;> cases b <;> simp [paintCache]

theorem is_generic_iff (n : String) :
    isGeneric n = true ↔ n ∈ ["serif", "sans-serif", "monospace", "cursive", "fantasy"] := by
  simp [isGeneric]

theorem serif_eligible_latin (cp : Nat) (h : cp ≤ 0x024F) : serifEligible cp = true := by
  simp [serifEligible, h]

theorem serif_eligible_iff (cp : Nat) :
    serifEligible cp = true ↔ cp ≤ 0x024F ∨ (0x0370 ≤ cp ∧ cp ≤ 0x03FF) ∨ (0x1E00 ≤ cp ∧ cp ≤ 0x1EFF) := by
  simp [serifEligible, or_assoc]

theorem text_path_none_iff (t : Option Nat) : textPath t = none ↔ t = none := Iff.rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.cs"
  let ft := ["text.FontPropertiesUsedBySVG"]
  [ ⟨``alpha_length_some_iff, .impl, s, f, "L48-L82", [], "Image alpha exists exactly for decoded images with positive size."⟩,
    ⟨``text_path_none_iff, .impl, s, f, "L406-L416", [], "Only null text has no path."⟩,
    ⟨``clear_on_change_false_iff, .impl, s, f, "L418-L432", [], "Caches survive exactly when the providers are unchanged."⟩,
    ⟨``trim_iff, .impl, s, f, "L434-L437", [], "The span cache is cleared exactly above its limit."⟩,
    ⟨``prune_refs_under_threshold, .impl, s, f, "L497-L512", [], "Paint references under the threshold are kept."⟩,
    ⟨``prune_refs_length, .impl, s, f, "L497-L512", [], "Pruning never adds paint references."⟩,
    ⟨``paint_cache_hit_iff, .impl, s, f, "L514-L543", [], "A cached paint is reused exactly when live with an equal signature."⟩,
    ⟨``trim_both_bounded, .impl, s, f, "L545-L550", [], "Trimmed caches stay within their limits."⟩,
    ⟨``explicit_family_nonempty, .impl, s, f, "L613-L616", ft, "Explicit family names are never empty."⟩,
    ⟨``is_generic_iff, .impl, s, f, "L731-L738", ft, "Generic families are exactly the five CSS generics."⟩,
    ⟨``serif_eligible_iff, .impl, s, f, "L740-L749", ft, "Serif fallback applies to Latin, Greek and Latin Extended Additional."⟩,
    ⟨``serif_eligible_latin, .impl, s, f, "L740-L749", ft, "Every Latin code point is serif-eligible."⟩,
    ⟨``distinct_visible_nodup, .impl, s, f, "L751-L782", [], "Renderable code points have no duplicates."⟩,
    ⟨``distinct_visible_mem, .impl, s, f, "L751-L782", [], "Renderable code points are exactly the kept code points."⟩,
    ⟨``surrogate_pair_range, .impl, s, f, "L784-L787", [], "Surrogate pairs decode to supplementary code points."⟩,
    ⟨``combining_marks_glue, .impl, s, f, "L795-L823", [], "Combining marks are span glue."⟩,
    ⟨``variation_selectors_glue, .impl, s, f, "L795-L823", [], "Variation selectors are span glue."⟩,
    ⟨``low_code_points_not_glue, .impl, s, f, "L795-L823", [], "Plain code points below the combining marks are not glue."⟩,
    ⟨``shim_weight_max, .impl, s, f, "L844-L872", ["property.font-weight"], "Synthetic bold keeps the heavier weight."⟩,
    ⟨``shim_weight_ge, .impl, s, f, "L844-L872", ["property.font-weight"], "The shim weight is never lighter than the face."⟩,
    ⟨``shim_slant_non_upright, .impl, s, f, "L844-L872", ["property.font-style"], "Slanted faces keep their own slant."⟩,
    ⟨``shim_slant_cases, .impl, s, f, "L844-L872", ["property.font-style"], "The shim slant is the requested or the face slant."⟩,
    ⟨``provider_typeface_source, .impl, s, f, "L874-L902", [], "Provider typefaces come from the cache, the shared cache or the provider."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderGeneral
