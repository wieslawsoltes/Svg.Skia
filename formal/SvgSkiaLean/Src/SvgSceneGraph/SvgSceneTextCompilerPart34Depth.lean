import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part34.cs — quantified laws

  The FIFO text-path geometry cache, reference transforms and the sampling scale.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart34Depth

/-- `AddCachedTextPathGeometry` over the insertion-ordered entries (oldest first): existing
    keys are kept, new ones appended, and the oldest evicted beyond the limit. -/
def addCached {K E : Type} [DecidableEq K] (limit : Nat) (q : List (K × E)) (k : K) (e : E) : List (K × E) :=
  if q.any (·.1 == k) then q
  else
    let q' := q ++ [(k, e)]
    q'.drop (q'.length - limit)

/-- An existing entry is never replaced; the cache never exceeds its limit after an insertion;
    and a newly inserted entry survives eviction (only older entries are dropped). -/
theorem add_cached_fifo {K E : Type} [DecidableEq K] (limit : Nat) (q : List (K × E)) (k : K) (e : E) :
    (q.any (·.1 == k) = true → addCached limit q k e = q) ∧
    (q.any (·.1 == k) = false → (addCached limit q k e).length = min (q.length + 1) limit) ∧
    (q.any (·.1 == k) = false → 1 ≤ limit → (addCached limit q k e).getLast? = some (k, e)) := by
  refine ⟨fun h => by simp [addCached, h], fun h => ?_, fun h hl => ?_⟩
  · simp only [addCached, h, Bool.false_eq_true, ↓reduceIte, List.length_drop, List.length_append,
      List.length_singleton]
    omega
  · simp only [addCached, h, Bool.false_eq_true, ↓reduceIte]
    rw [List.getLast?_drop]
    simp only [List.length_append, List.length_singleton, List.getLast?_append, List.getLast?_singleton,
      Option.some_or]
    split <;> first | rfl | omega

/-- `GetTextPathReferenceTransform`: the element's transform list, identity without one. -/
def referenceTransform {M : Type} (identity : M) (toMatrix : List M → M) (el : Option (List M)) : M :=
  match el with
  | some ts => if ts.isEmpty then identity else toMatrix ts
  | none => identity

theorem reference_transform_identity {M : Type} (identity : M) (toMatrix : List M → M) (el : Option (List M)) :
    (el = none → referenceTransform identity toMatrix el = identity) ∧
    (el = some [] → referenceTransform identity toMatrix el = identity) ∧
    (∀ ts, el = some ts → ts ≠ [] → referenceTransform identity toMatrix el = toMatrix ts) := by
  refine ⟨fun h => by simp [h, referenceTransform], fun h => by simp [h, referenceTransform], ?_⟩
  rintro ts rfl hne
  cases ts with
  | nil => exact absurd rfl hne
  | cons t ts => rfl

/-- `GetTextPathSamplingScale`: the reference scale times the max scale of every ancestor that
    has transforms (`none` for ancestors without), then normalised. -/
def samplingScale (normalize : Int → Int) (refScale : Int) (ancestors : List (Option Int)) : Int :=
  normalize (ancestors.foldl (fun s a => match a with | some k => s * k | none => s) refScale)

theorem foldl_mul_eq (l : List Int) (a : Int) : l.foldl (· * ·) a = a * l.foldl (· * ·) 1 := by
  induction l generalizing a with
  | nil => simp
  | cons x xs ih => simp only [List.foldl_cons]; rw [ih (a * x), ih (1 * x)]; simp [Int.mul_assoc]

theorem fold_scale (ancestors : List (Option Int)) (s : Int) :
    ancestors.foldl (fun s a => match a with | some k => s * k | none => s) s =
      s * (ancestors.filterMap id).foldl (· * ·) 1 := by
  induction ancestors generalizing s with
  | nil => simp
  | cons a rest ih =>
    cases a with
    | none => simp [ih]
    | some k =>
      simp only [List.foldl_cons, ih, List.filterMap_cons, id]
      rw [foldl_mul_eq _ (1 * k)]
      simp [Int.mul_assoc]

/-- The sampling scale is the reference scale times the product of the transformed ancestors'
    scales; ancestors without transforms have no effect. -/
theorem sampling_scale_product (normalize : Int → Int) (refScale : Int) (ancestors : List (Option Int)) :
    samplingScale normalize refScale ancestors =
      normalize (refScale * (ancestors.filterMap id).foldl (· * ·) 1) ∧
    samplingScale normalize refScale (none :: ancestors) = samplingScale normalize refScale ancestors := by
  constructor
  · simp [samplingScale, fold_scale]
  · simp [samplingScale]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part34"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part34.cs"
  [ ⟨``add_cached_fifo, .impl, s, f, "L21-L52", [], "The text-path geometry cache keeps existing entries, stays bounded and evicts oldest first."⟩,
    ⟨``reference_transform_identity, .impl, s, f, "L477-L482", [], "Text-path references without transforms use the identity transform."⟩,
    ⟨``sampling_scale_product, .impl, s, f, "L484-L496", [], "The sampling scale multiplies the scales of all transformed ancestors."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart34Depth
