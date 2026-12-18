import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.cs — font family candidates, typeface providers, draw state

  * `font-family` lists (CSS Fonts 3 §3.1) are split at commas, trimmed of white space and quotes,
    de-duplicated case-insensitively, and each generic family is followed by its concrete
    candidates; an empty list falls back to the `sans-serif` candidates.
  * Document typeface providers come before the configured ones; changing either list (or a
    provider's identity) clears every typeface and text cache.
  * System typefaces are accepted only for generic names or a case-insensitive family match.
  * The draw-picture state tracks save depths and which of them opened a layer.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelFontCandidates

/-! ## Candidates (names already lower-cased and trimmed) -/

def genericMap : String → Option (List String)
  | "serif" => some ["serif", "times", "times new roman", "georgia"]
  | "sans-serif" => some ["sans-serif", "helvetica", "arial", "dejavu sans"]
  | "monospace" => some ["monospace", "courier new", "menlo", "dejavu sans mono"]
  | _ => none

def addNew (seen : List String) (xs : List String) : List String :=
  xs.foldl (fun acc x => if x ∈ acc then acc else acc ++ [x]) seen

/-- `EnumerateFontFamilyCandidates` (with generic expansion). -/
def candidates (families : List String) : List String :=
  let out := families.foldl (fun acc f =>
    if f.isEmpty || f ∈ acc then acc
    else addNew (acc ++ [f]) ((genericMap f).getD [])) []
  if out.isEmpty then addNew [] ((genericMap "sans-serif").getD []) else out

theorem first_family_first : (candidates ["arial", "serif"]).head? = some "arial" := by decide
theorem duplicates_removed : candidates ["arial", "arial"] = ["arial"] := by decide
theorem generic_expanded : candidates ["serif"] = ["serif", "times", "times new roman", "georgia"] := by decide
theorem empty_list_sans_serif : candidates [] = ["sans-serif", "helvetica", "arial", "dejavu sans"] := by decide
theorem blank_entries_skipped : candidates ["", "arial"] = ["arial"] := by decide
theorem add_new_keeps_prefix (seen xs : List String) : seen <+: addNew seen xs := by
  unfold addNew
  suffices ∀ acc, seen <+: acc → seen <+: xs.foldl (fun acc x => if x ∈ acc then acc else acc ++ [x]) acc from
    this seen (List.prefix_refl _)
  induction xs with
  | nil => intro acc h; simpa using h
  | cons x xs ih =>
    intro acc h; simp only [List.foldl]; apply ih; split
    · exact h
    · exact h.trans (List.prefix_append _ _)

/-! ## Providers -/

/-- `EnumerateEffectiveTypefaceProviders`. -/
def effectiveProviders {α : Type} (document configured : Option (List α)) : List α :=
  document.getD [] ++ configured.getD []

theorem document_providers_first {α : Type} (d c : List α) : effectiveProviders (some d) (some c) = d ++ c := rfl
theorem no_providers {α : Type} : effectiveProviders (α := α) none none = [] := rfl

/-- `ComputeTypefaceProviderHash` contribution of one list (identities abstracted). -/
def listHash (mix : Int → Int → Int) (ids : Option (List Int)) (h : Int) : Int :=
  match ids with
  | none => mix h (-1)
  | some xs => xs.foldl mix (mix h xs.length)

theorem missing_list_hashed (mix : Int → Int → Int) (h : Int) : listHash mix none h = mix h (-1) := rfl
theorem provider_count_hashed (mix : Int → Int → Int) (h : Int) : listHash mix (some []) h = mix h 0 := rfl

/-- `EnsureTypefaceProviderCaches`: caches are cleared when the list or its hash changes. -/
def mustClear (sameList : Bool) (oldHash newHash : Int) : Bool := !sameList || oldHash != newHash

theorem unchanged_providers_keep_caches (h : Int) : mustClear true h h = false := by simp [mustClear]
theorem replaced_list_clears (a b : Int) : mustClear false a b = true := rfl

/-- `ClearPositionedTextCache`: every tracked blob is disposed and the picture history reset. -/
structure TextCaches where
  refs : Nat
  shaped : Bool
  last : Option Nat
  prev : Option Nat

def clearCaches (_c : TextCaches) : TextCaches := ⟨0, false, none, none⟩

theorem clear_resets_history (c : TextCaches) : (clearCaches c).last = none ∧ (clearCaches c).prev = none := ⟨rfl, rfl⟩

/-! ## System typefaces -/

/-- `ResolveTypeface`: cache, shared cache, matched family, then requested family; each accepted
    only for generic names or an exact (case-insensitive) family match. -/
def resolveSystem (candidateEmpty generic : Bool) (cached shared : Option (Option Nat))
    (matched requested : Option (Nat × Bool)) : Option Nat :=
  if candidateEmpty then none else
  match cached with
  | some (some t) => some t
  | _ =>
    match shared with
    | some r => r
    | none =>
      match matched with
      | some (t, sameFamily) =>
        if generic || sameFamily then some t else
        (match requested with | some (u, same) => if generic || same then some u else none | none => none)
      | none => match requested with | some (u, same) => if generic || same then some u else none | none => none

theorem empty_candidate_none (g : Bool) (c s : Option (Option Nat)) (m r : Option (Nat × Bool)) :
    resolveSystem true g c s m r = none := rfl
theorem substitute_rejected : resolveSystem false false none none (some (1, false)) (some (2, false)) = none := rfl
theorem generic_substitute_accepted : resolveSystem false true none none (some (1, false)) none = some 1 := rfl
theorem shared_cache_negative_result : resolveSystem false false none (some none) (some (1, true)) none = none := rfl

/-- `ResolveProviderTypeface`: zero handles are treated as missing. -/
def providerTypeface (handleZero : Bool) (t : Option Nat) : Option Nat := if handleZero then none else t

theorem zero_handle_missing (t : Option Nat) : providerTypeface true t = none := rfl

/-- `ToSKFontEdging`. -/
inductive Edging | alias | antialias | subpixel
  deriving DecidableEq

def edging (antialias lcd : Bool) : Edging := if !antialias then .alias else if lcd then .subpixel else .antialias

theorem aliased_text (l : Bool) : edging false l = .alias := rfl
theorem lcd_subpixel : edging true true = .subpixel := rfl

/-- `ToSKPoints`. -/
theorem points_length {α β : Type} (f : α → β) (ps : List α) : (ps.map f).length = ps.length := List.length_map _

/-! ## Draw-picture state -/

/-- Save depths that opened a layer (most recent first) and the save depth. -/
structure DrawState where
  depth : Nat
  layers : List Nat
  deriving DecidableEq

/-- `DrawPictureState.Save`. -/
def save (s : DrawState) (isLayer : Bool) : DrawState :=
  ⟨s.depth + 1, if isLayer then (s.depth + 1) :: s.layers else s.layers⟩

/-- `DrawPictureState.Restore`. -/
def restore (s : DrawState) : DrawState :=
  if s.depth = 0 then s else
  match s.layers with
  | l :: ls => if l = s.depth then ⟨s.depth - 1, ls⟩ else ⟨s.depth - 1, s.layers⟩
  | [] => ⟨s.depth - 1, []⟩

/-- `CurrentLayerSaveDepth`. -/
def currentLayer (s : DrawState) : Option Nat := s.layers.head?

theorem restore_undoes_save (s : DrawState) (b : Bool) (h : ∀ l ∈ s.layers, l ≤ s.depth) :
    restore (save s b) = s := by
  obtain ⟨d, ls⟩ := s
  cases b
  · cases ls with
    | nil => simp [save, restore]
    | cons l ls =>
      have hl : l ≤ d := h l (by simp)
      have hne : l ≠ d + 1 := by omega
      simp [save, restore, hne]
  · simp [save, restore]
theorem empty_restore_noop (ls : List Nat) : restore ⟨0, ls⟩ = ⟨0, ls⟩ := rfl
theorem layer_depth_counts_layers (s : DrawState) : (save s true).layers.length = s.layers.length + 1 := by
  simp [save]
theorem plain_save_keeps_layers (s : DrawState) : (save s false).layers = s.layers := rfl
theorem current_layer_after_save (s : DrawState) : currentLayer (save s true) = some (s.depth + 1) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.cs"
  [ ⟨``restore_undoes_save, .impl, s, f, "L27-L42", [], "Restore undoes the matching save."⟩,
    ⟨``layer_depth_counts_layers, .impl, s, f, "L27-L42", [], "Layer saves are tracked."⟩,
    ⟨``plain_save_keeps_layers, .impl, s, f, "L27-L42", [], "Plain saves do not open layers."⟩,
    ⟨``empty_restore_noop, .impl, s, f, "L44-L66", [], "Unbalanced restores are ignored."⟩,
    ⟨``current_layer_after_save, .impl, s, f, "L68-L69", [], "The current layer is the latest layer save."⟩,
    ⟨``points_length, .impl, s, f, "L106-L116", [], "Point arrays keep their length."⟩,
    ⟨``aliased_text, .impl, s, f, "L261-L271", ["property.text-rendering"], "Non-antialiased text uses aliased edging."⟩,
    ⟨``lcd_subpixel, .impl, s, f, "L261-L271", [], "LCD text uses subpixel edging."⟩,
    ⟨``first_family_first, .impl, s, f, "L320-L371", ["property.font-family"], "Families are tried in list order."⟩,
    ⟨``duplicates_removed, .perf, s, f, "L320-L371", [], "Duplicate families are tried once."⟩,
    ⟨``generic_expanded, .impl, s, f, "L320-L371", [], "Generic families expand to concrete candidates."⟩,
    ⟨``empty_list_sans_serif, .impl, s, f, "L320-L371", [], "Empty lists fall back to sans-serif."⟩,
    ⟨``blank_entries_skipped, .impl, s, f, "L320-L371", [], "Blank entries are skipped."⟩,
    ⟨``add_new_keeps_prefix, .impl, s, f, "L320-L371", [], "Expansion never reorders earlier candidates."⟩,
    ⟨``unchanged_providers_keep_caches, .perf, s, f, "L373-L387", [], "Unchanged providers keep the caches."⟩,
    ⟨``replaced_list_clears, .impl, s, f, "L373-L387", [], "Replaced provider lists clear the caches."⟩,
    ⟨``missing_list_hashed, .impl, s, f, "L389-L428", [], "Missing provider lists contribute a marker."⟩,
    ⟨``provider_count_hashed, .impl, s, f, "L389-L428", [], "Provider counts are part of the hash."⟩,
    ⟨``document_providers_first, .impl, s, f, "L430-L447", ["fonts.FontFaceElement"], "Document fonts come first."⟩,
    ⟨``no_providers, .impl, s, f, "L430-L447", [], "Without providers nothing is enumerated."⟩,
    ⟨``clear_resets_history, .memory, s, f, "L449-L467", [], "Clearing resets the picture history."⟩,
    ⟨``empty_candidate_none, .impl, s, f, "L499-L575", [], "Empty candidates resolve to nothing."⟩,
    ⟨``substitute_rejected, .impl, s, f, "L499-L575", ["text.FontPropertiesUsedBySVG"], "System substitutes for named families are rejected."⟩,
    ⟨``generic_substitute_accepted, .impl, s, f, "L499-L575", [], "Generic names accept the system choice."⟩,
    ⟨``shared_cache_negative_result, .perf, s, f, "L499-L575", [], "Negative shared-cache results are reused."⟩,
    ⟨``zero_handle_missing, .impl, s, f, "L577-L597", [], "Zero-handle provider typefaces are missing."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelFontCandidates
