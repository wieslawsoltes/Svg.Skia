import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `feImage` re-entry guards

  Thread-static key sets break `feImage` recursion. `PushActiveFeImageDocumentReferences` (with its
  local `AddReference`) adds the keys of the active references, the initial reference and the
  document, remembering only the keys it newly added; `ActiveFeImageDocumentReferenceScope.Dispose`
  removes exactly those, so a push/dispose pair restores the set. `PushActiveLocalFeImageReference`
  enters only when its key is new; `ActiveLocalFeImageReferenceScope.Dispose` removes the key only
  when it entered. `CreateFeImageDocumentReferenceKey` and `CreateLocalFeImageReferenceKey` build
  the keys.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImageScopes

/-- `AddReference`: `(active set, keys added by this scope)`. -/
def addKey (st : List String × List String) (k : String) : List String × List String :=
  if k ∈ st.1 then st else (k :: st.1, k :: st.2)

/-- `PushActiveFeImageDocumentReferences` over the keys (references, initial, document). -/
def push (active keys : List String) : List String × List String := keys.foldl addKey (active, [])

/-- `ActiveFeImageDocumentReferenceScope.Dispose`. -/
def dispose (active added : List String) : List String := active.filter (· ∉ added)

theorem add_key_spec (st : List String × List String) (k : String) :
    k ∈ (addKey st k).1 ∧ (k ∈ st.1 → addKey st k = st) ∧ (k ∉ st.1 → (addKey st k).2 = k :: st.2) := by
  unfold addKey
  by_cases h : k ∈ st.1 <;> simp [h]

theorem push_invariant (orig : List String) : ∀ (keys : List String) (st : List String × List String),
    (∀ x, x ∈ st.1 ↔ x ∈ orig ∨ x ∈ st.2) → (∀ x ∈ st.2, x ∉ orig) →
    (∀ x, x ∈ (keys.foldl addKey st).1 ↔ x ∈ orig ∨ x ∈ (keys.foldl addKey st).2) ∧
    (∀ x ∈ (keys.foldl addKey st).2, x ∉ orig) ∧ (∀ k ∈ keys, k ∈ (keys.foldl addKey st).1) ∧
    (∀ x ∈ st.1, x ∈ (keys.foldl addKey st).1) := by
  intro keys
  induction keys with
  | nil => intro st h1 h2; exact ⟨h1, h2, by simp, fun _ hx => hx⟩
  | cons k ks ih =>
    intro st h1 h2
    simp only [List.foldl_cons]
    have step : (∀ x, x ∈ (addKey st k).1 ↔ x ∈ orig ∨ x ∈ (addKey st k).2) ∧ (∀ x ∈ (addKey st k).2, x ∉ orig) := by
      unfold addKey
      by_cases hk : k ∈ st.1
      · simp only [hk, ite_true]; exact ⟨h1, h2⟩
      · simp only [hk, ite_false, List.mem_cons]
        refine ⟨fun x => ?_, fun x hx => ?_⟩
        · rw [h1 x]; grind
        · rcases hx with rfl | hx
          · exact fun ho => hk ((h1 _).mpr (Or.inl ho))
          · exact h2 x hx
    obtain ⟨a, b, c, d⟩ := ih _ step.1 step.2
    refine ⟨a, b, fun k' hk' => ?_, fun x hx => d x ?_⟩
    · rcases List.mem_cons.mp hk' with rfl | hk'
      · exact d _ (add_key_spec st k').1
      · exact c k' hk'
    · unfold addKey; split
      · exact hx
      · exact List.mem_cons_of_mem _ hx

/-- After the push every key is active; disposing the scope restores the original active set. -/
theorem push_dispose_restores (active keys : List String) :
    (∀ k ∈ keys, k ∈ (push active keys).1) ∧
    ∀ x, x ∈ dispose (push active keys).1 (push active keys).2 ↔ x ∈ active := by
  obtain ⟨h1, h2, h3, h4⟩ := push_invariant active keys (active, []) (fun x => by simp) (by simp)
  refine ⟨h3, fun x => ?_⟩
  simp only [dispose, List.mem_filter, decide_eq_true_eq]
  constructor
  · rintro ⟨hx, hn⟩
    rcases (h1 x).mp hx with h | h
    · exact h
    · exact absurd h hn
  · intro hx
    exact ⟨h4 x hx, fun ha => h2 x ha hx⟩

/-- `CreateFeImageDocumentReferenceKey`: the absolute URI when absolute, else the original text. -/
def docKey (isAbsolute : Bool) (absoluteUri original : String) : String :=
  if isAbsolute then absoluteUri else original

theorem doc_key_selects (a o : String) : docKey true a o = a ∧ docKey false a o = o := ⟨rfl, rfl⟩

/-! ## Local `#fragment` references -/

/-- `PushActiveLocalFeImageReference`: `(entered, new set)`. -/
def pushLocal (active : List String) (key : String) : Bool × List String :=
  if key ∈ active then (false, active) else (true, key :: active)

/-- `ActiveLocalFeImageReferenceScope.Dispose`. -/
def disposeLocal (entered : Bool) (key : String) (active : List String) : List String :=
  if entered then active.erase key else active

/-- A nested push of an active key does not enter, and disposing it leaves the outer key active. -/
theorem nested_push_not_entered (active : List String) (k : String) :
    (pushLocal (pushLocal active k).2 k).1 = false ∧
    k ∈ disposeLocal (pushLocal (pushLocal active k).2 k).1 k (pushLocal (pushLocal active k).2 k).2 := by
  unfold pushLocal disposeLocal
  by_cases h : k ∈ active <;> simp [h]

/-- An entered scope removes its key on dispose (when the key was not active before). -/
theorem entered_dispose_restores (active : List String) (k : String) (h : k ∉ active) :
    disposeLocal (pushLocal active k).1 k (pushLocal active k).2 = active := by
  simp [pushLocal, disposeLocal, h]

/-- `CreateLocalFeImageReferenceKey`: `document|owningFilterId|href.Trim()`. -/
def localKey (doc filterId href : List Char) : List Char := doc ++ ('|' :: (filterId ++ ('|' :: href)))

theorem split_at_bar : ∀ (a b r s : List Char), '|' ∉ a → '|' ∉ b → a ++ '|' :: r = b ++ '|' :: s → a = b ∧ r = s := by
  intro a
  induction a with
  | nil =>
    intro b r s _ hb h
    cases b with
    | nil => simp_all
    | cons c cs =>
      simp only [List.nil_append, List.cons_append, List.cons.injEq] at h
      obtain ⟨rfl, -⟩ := h; simp at hb
  | cons c cs ih =>
    intro b r s ha hb h
    cases b with
    | nil =>
      simp only [List.nil_append, List.cons_append, List.cons.injEq] at h
      obtain ⟨rfl, -⟩ := h; simp at ha
    | cons d ds =>
      simp only [List.cons_append, List.cons.injEq] at h
      obtain ⟨rfl, h⟩ := h
      have := ih ds r s (fun hm => ha (List.mem_cons_of_mem _ hm)) (fun hm => hb (List.mem_cons_of_mem _ hm)) h
      exact ⟨by rw [this.1], this.2⟩

/-- Keys of `|`-free documents and filter ids determine all three fields (no cross-filter collisions). -/
theorem local_key_injective (d d' f f' h h' : List Char) (hd : '|' ∉ d) (hd' : '|' ∉ d') (hf : '|' ∉ f)
    (hf' : '|' ∉ f') (e : localKey d f h = localKey d' f' h') : d = d' ∧ f = f' ∧ h = h' := by
  unfold localKey at e
  obtain ⟨rfl, e2⟩ := split_at_bar d d' _ _ hd hd' e
  have := split_at_bar f f' h h' hf hf' e2
  exact ⟨rfl, this.1, this.2⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``add_key_spec, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L253-L261", [], "AddReference records a key only when it was not already active."⟩,
    ⟨``push_invariant, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L231-L262", ["filters.feImageElement"],
      "Pushing feImage document references only records keys that were not active before."⟩,
    ⟨``push_dispose_restores, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L281-L292", ["filters.feImageElement"],
      "Disposing a document-reference scope restores the previous active set."⟩,
    ⟨``doc_key_selects, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L264-L270", [], "Document keys use the absolute URI when there is one."⟩,
    ⟨``nested_push_not_entered, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L350-L357", ["filters.feImageElement"],
      "A nested push of an active local reference does not enter."⟩,
    ⟨``entered_dispose_restores, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L378-L384", [],
      "An entered local scope removes its key on dispose."⟩,
    ⟨``local_key_injective, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L359-L364", [],
      "Local feImage keys separate documents, owning filters and hrefs."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImageScopes
