import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs — quantified laws (references)

  Paint-server resource prefilters, trimmed ranges, case-insensitive prefixes and `clip-path`
  reference extraction.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart08DepthA

/-- Number of leading whitespace characters (`TryGetTrimmedRange` first loop). -/
def lead : List Char → Nat
  | [] => 0
  | c :: cs => if c.isWhitespace then lead cs + 1 else 0

theorem lead_le (v : List Char) : lead v ≤ v.length := by
  induction v with
  | nil => simp [lead]
  | cons c cs ih => simp only [lead, List.length_cons]; split <;> omega

theorem lead_eq_length_iff (v : List Char) : lead v = v.length ↔ ∀ c ∈ v, c.isWhitespace = true := by
  induction v with
  | nil => simp [lead]
  | cons c cs ih =>
    simp only [lead, List.length_cons, List.mem_cons, forall_eq_or_imp]
    split
    · rename_i h; simp [h, ih]
    · rename_i h; simp [h]

theorem lead_le_of_non_ws (v : List Char) (i : Nat) (hi : i < v.length)
    (h : v[i].isWhitespace = false) : lead v ≤ i := by
  induction v generalizing i with
  | nil => simp at hi
  | cons c cs ih =>
    simp only [lead]
    split
    · rename_i hc
      cases i with
      | zero => simp_all
      | succ j =>
        have := ih j (by simp at hi; omega) (by simpa using h)
        omega
    · omega

theorem get_lead_non_ws (v : List Char) (h : lead v < v.length) :
    v[lead v].isWhitespace = false := by
  induction v with
  | nil => simp at h
  | cons c cs ih =>
    by_cases hc : c.isWhitespace = true
    · have e : lead (c :: cs) = lead cs + 1 := by simp [lead, hc]
      simp only [e, List.getElem_cons_succ]
      exact ih (by simp [e] at h; omega)
    · have e : lead (c :: cs) = 0 := by simp [lead, hc]
      simp only [e, List.getElem_cons_zero]
      simpa using hc

/-- `TryGetTrimmedRange`: `(start, length)` of the non-whitespace core, `none` when blank. -/
def trimmedRange (v : List Char) : Option (Nat × Nat) :=
  if lead v = v.length then none else some (lead v, v.length - lead v - lead v.reverse)

/-- The range exists exactly for non-blank text; it is non-empty, lies inside the text and its
    first character is not whitespace. -/
theorem trimmed_range_spec (v : List Char) :
    ((trimmedRange v).isSome = true ↔ ∃ c ∈ v, c.isWhitespace = false) ∧
    (∀ s n, trimmedRange v = some (s, n) →
      0 < n ∧ s + n ≤ v.length ∧ ∃ h : s < v.length, v[s].isWhitespace = false) := by
  constructor
  · unfold trimmedRange
    rw [← Decidable.not_iff_not]
    simp only [Option.isSome_iff_ne_none, ne_eq, Decidable.not_not, not_exists, not_and,
      Bool.not_eq_false]
    rw [← lead_eq_length_iff]
    split <;> simp_all
  · intro s n h
    unfold trimmedRange at h
    split at h
    · simp at h
    · rename_i hne
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl⟩ := h
      have hl := lead_le v
      have hlt : lead v < v.length := by omega
      have hnw := get_lead_non_ws v hlt
      have hr : lead v.reverse ≤ v.length - 1 - lead v := by
        have := lead_le_of_non_ws v.reverse (v.length - 1 - lead v) (by simp; omega)
          (by rw [List.getElem_reverse]; have e : v.length - 1 - (v.length - 1 - lead v) = lead v := by omega
              simp only [e]; exact hnw)
        exact this
      exact ⟨by omega, by omega, hlt, hnw⟩

/-- `StartsWithRange`: the range is long enough and begins with `expected` ignoring case. -/
def startsWithRange (v : List Char) (start len : Nat) (expected : List Char) : Bool :=
  decide (expected.length ≤ len) &&
    ((v.drop start).take expected.length).map Char.toLower == expected.map Char.toLower

/-- A match survives widening the range, needs a range at least as long as the prefix, and the
    empty prefix always matches. -/
theorem starts_with_range_monotone (v : List Char) (start len len' : Nat) (e : List Char) :
    (startsWithRange v start len e = true → e.length ≤ len) ∧
    (startsWithRange v start len e = true → len ≤ len' → startsWithRange v start len' e = true) ∧
    startsWithRange v start len [] = true := by
  refine ⟨?_, ?_, by simp [startsWithRange]⟩
  · intro h; simp only [startsWithRange, Bool.and_eq_true, decide_eq_true_eq] at h; exact h.1
  · intro h hl
    simp only [startsWithRange, Bool.and_eq_true, decide_eq_true_eq] at h ⊢
    exact ⟨by omega, h.2⟩

/-- Text trimmed of surrounding whitespace (list form of the trimmed range). -/
def trim (v : List Char) : List Char := ((v.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

def url : List Char := ['u', 'r', 'l', '(']

/-- `IsDeferredPaintServerReference`: the trimmed id starts with `#` or `url(` (any case). -/
def isDeferredReference (v : List Char) : Bool :=
  match trim v with
  | [] => false
  | c :: rest => c == '#' || ((c :: rest).take 4).map Char.toLower == url

theorem drop_while_ws_prefix (ws v : List Char) (h : ∀ c ∈ ws, c.isWhitespace = true) :
    (ws ++ v).dropWhile Char.isWhitespace = v.dropWhile Char.isWhitespace := by
  induction ws with
  | nil => rfl
  | cons c cs ih => simp [h c (by simp), ih (fun x hx => h x (by simp [hx]))]

theorem drop_while_snoc (p : Char → Bool) (l : List Char) (x : Char) (hx : p x = false) :
    ∃ m, (l ++ [x]).dropWhile p = m ++ [x] := by
  induction l with
  | nil => exact ⟨[], by simp [hx]⟩
  | cons c cs ih =>
    by_cases hc : p c = true
    · simpa [List.dropWhile_cons, hc] using ih
    · exact ⟨c :: cs, by simp [hc]⟩

/-- Leading whitespace never changes the decision, `#id` is always a reference and blank ids
    never are. -/
theorem deferred_reference_whitespace_insensitive (ws v : List Char)
    (h : ∀ c ∈ ws, c.isWhitespace = true) :
    isDeferredReference (ws ++ v) = isDeferredReference v ∧
    isDeferredReference ('#' :: v) = true ∧
    isDeferredReference ws = false := by
  refine ⟨by simp [isDeferredReference, trim, drop_while_ws_prefix ws v h], ?_, ?_⟩
  · have hn : ('#'.isWhitespace) = false := by decide
    obtain ⟨m, hm⟩ := drop_while_snoc Char.isWhitespace v.reverse '#' hn
    simp [isDeferredReference, trim, hn, hm]
  · have := drop_while_ws_prefix ws [] h
    simp only [List.append_nil, List.dropWhile_nil] at this
    simp [isDeferredReference, trim, this]

inductive Server | null | none | inherit | notSet | colour | context | deferred (id : List Char) | resource
  deriving DecidableEq

/-- `MayResolvePaintServerResource`. -/
def mayResolvePaintServer : Server → Bool
  | .null | .none | .inherit | .notSet | .colour | .context => false
  | .deferred id => isDeferredReference id
  | .resource => true

theorem may_resolve_paint_server_iff (s : Server) :
    mayResolvePaintServer s = true ↔ s = .resource ∨ ∃ id, s = .deferred id ∧ isDeferredReference id = true := by
  cases s <;> simp [mayResolvePaintServer]

/-- `GetClipPathReferenceUri`: an own cascaded style value (even blank) shadows the attribute. -/
def clipPathReferenceUri {U : Type} (create : List Char → Option U) (style attr : Option (List Char)) : Option U :=
  match style.or attr with
  | none => none
  | some v =>
    match trim v with
    | [] => none
    | c :: rest => if c = '#' ∨ ((c :: rest).take 4).map Char.toLower = url then create v else none

theorem clip_path_reference_uri_source {U : Type} (create : List Char → Option U)
    (style attr : Option (List Char)) :
    (∀ s, style = some s → clipPathReferenceUri create style attr = clipPathReferenceUri create (some s) none) ∧
    (∀ u, clipPathReferenceUri create style attr = some u →
      ∃ v c rest, style.or attr = some v ∧ trim v = c :: rest ∧ create v = some u ∧
        (c = '#' ∨ ((c :: rest).take 4).map Char.toLower = url)) := by
  constructor
  · rintro s rfl; rfl
  · intro u h
    unfold clipPathReferenceUri at h
    split at h
    · simp at h
    · rename_i v hv
      split at h
      · simp at h
      · rename_i c rest ht
        split at h
        · rename_i hc; exact ⟨v, c, rest, hv, ht, h, hc⟩
        · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part08"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs"
  [ ⟨``may_resolve_paint_server_iff, .impl, s, f, "L35-L49", [], "Only resource servers and deferred references may resolve paint-server resources."⟩,
    ⟨``deferred_reference_whitespace_insensitive, .impl, s, f, "L56-L67", [], "Deferred references ignore leading whitespace, accept #id and reject blank ids."⟩,
    ⟨``clip_path_reference_uri_source, .impl, s, f, "L391-L408", [], "clip-path URIs come from url()/# values and an own style value shadows the attribute."⟩,
    ⟨``trimmed_range_spec, .impl, s, f, "L427-L444", [], "The trimmed range exists exactly for non-blank text, is non-empty and starts on a non-space."⟩,
    ⟨``starts_with_range_monotone, .impl, s, f, "L446-L450", [], "Range prefix matches need enough length and survive widening the range."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart08DepthA
