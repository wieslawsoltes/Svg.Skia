import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs — quantified laws

  Path segment lookup with a preferred segment, and same-document fragment references.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart33Depth

/-- `ResolvePathSegmentIndex`: `next` is `FindNextUsablePathSegmentIndex`, `dist i` the sample
    distances, and `search lo hi` the binary search over `[lo, hi]`. -/
def resolveSegment (count : Nat) (dist : Nat → Int) (next : Nat → Nat) (search : Nat → Nat → Nat)
    (d : Int) (preferred : Int) : Nat :=
  let p := next (if preferred < 1 then 1 else preferred.toNat)
  if p < count then
    if dist (p - 1) ≤ d ∧ d ≤ dist p then p
    else if d > dist p then search (p + 1) (count - 1)
    else search 1 (count - 1)
  else search 1 (count - 1)

/-- A preferred usable segment that contains the distance is returned without searching;
    otherwise the result comes from a binary search over a range starting at index 1 or later. -/
theorem resolve_segment_preferred (count : Nat) (dist : Nat → Int) (next : Nat → Nat)
    (search : Nat → Nat → Nat) (d preferred : Int) :
    (let p := next (if preferred < 1 then 1 else preferred.toNat)
     p < count → dist (p - 1) ≤ d → d ≤ dist p → resolveSegment count dist next search d preferred = p) ∧
    (∃ lo, 1 ≤ lo ∧ (resolveSegment count dist next search d preferred = search lo (count - 1) ∨
      resolveSegment count dist next search d preferred = next (if preferred < 1 then 1 else preferred.toNat))) := by
  constructor
  · intro p hp h1 h2
    simp [resolveSegment, p, hp, h1, h2]
  · unfold resolveSegment
    simp only
    generalize next (if preferred < 1 then 1 else preferred.toNat) = p
    split
    · split
      · exact ⟨1, Nat.le_refl _, Or.inr rfl⟩
      · split
        · exact ⟨_, by omega, Or.inl rfl⟩
        · exact ⟨1, Nat.le_refl _, Or.inl rfl⟩
    · exact ⟨1, Nat.le_refl _, Or.inl rfl⟩

/-- `TryResolveSameDocumentFragmentReference`: succeeds whenever the href is a same-document
    fragment, even if the element is missing or there is no owner document. -/
def resolveFragment {E : Type} (parseId : Option String → Option String) (lookup : Option (String → Option E))
    (href : Option String) : Option (Option E) :=
  match parseId href with
  | none => none
  | some id => some (match lookup with | some f => f id | none => none)

theorem resolve_fragment_cases {E : Type} (parseId : Option String → Option String)
    (lookup : Option (String → Option E)) (href : Option String) :
    ((resolveFragment parseId lookup href).isSome = (parseId href).isSome) ∧
    (∀ id, parseId href = some id → lookup = none → resolveFragment parseId lookup href = some none) ∧
    (∀ id f, parseId href = some id → lookup = some f → resolveFragment parseId lookup href = some (f id)) := by
  refine ⟨?_, ?_, ?_⟩
  · cases h : parseId href <;> simp [resolveFragment, h]
  · intro id h hl; simp [resolveFragment, h, hl]
  · intro id f h hl; simp [resolveFragment, h, hl]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part33"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs"
  [ ⟨``resolve_segment_preferred, .impl, s, f, "L356-L376", [], "A containing preferred segment is used directly; otherwise binary search from index ≥ 1."⟩,
    ⟨``resolve_fragment_cases, .impl, s, f, "L517-L527", [], "Fragment references resolve exactly for same-document hrefs, possibly to no element."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart33Depth
