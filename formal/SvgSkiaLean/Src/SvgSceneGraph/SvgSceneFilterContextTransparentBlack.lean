import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextRegion

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — the transparent-black filter cache

  Transparent black (SVG 1.1 §15.3 empty filter, §15.6 unavailable background) is an empty picture
  filter over a region. `GetTransparentBlackFilter` caches one per finite region in a bounded,
  process-wide table (cleared when it reaches 128 entries); the alpha-only variant wraps the plain
  one. `TransparentBlackFilterCacheKey.Equals` compares the four edges with `float.Equals`
  (which, unlike `==`, treats NaN as equal to itself).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextTransparentBlack

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextRegion

/-- `float.Equals`: NaN equals NaN, otherwise numeric equality (the model has no signed zero). -/
def flEquals (a b : Fl) : Bool := a == b

/-- `TransparentBlackFilterCacheKey.Equals(TransparentBlackFilterCacheKey)`. -/
def keyEquals (a b : Rect) : Bool :=
  flEquals a.l b.l && flEquals a.t b.t && flEquals a.r b.r && flEquals a.b b.b

theorem key_equals_iff (a b : Rect) : keyEquals a b = true ↔ a = b := by
  obtain ⟨_, _, _, _⟩ := a
  obtain ⟨_, _, _, _⟩ := b
  simp [keyEquals, flEquals, and_assoc]

/-- Even a key with NaN edges equals itself, so the dictionary contract (reflexivity) holds. -/
theorem key_equals_refl_nan (r : Rect) : keyEquals r r = true := (key_equals_iff r r).mpr rfl

/-- `Equals(object)`: only another cache key can be equal. -/
def objEquals (a : Rect) (other : Option Rect) : Bool :=
  match other with
  | some b => keyEquals a b
  | none => false

theorem obj_equals_spec (a : Rect) (o : Option Rect) : objEquals a o = true ↔ o = some a := by
  cases o with
  | none => simp [objEquals]
  | some b =>
    simp only [objEquals, key_equals_iff, Option.some.injEq]
    exact ⟨fun h => h.symm, fun h => h.symm⟩

/-- `CanCacheTransparentBlackRegion`: all four edges finite. -/
def cacheable (x : Rect) : Bool := x.l.isFinite && x.t.isFinite && x.r.isFinite && x.b.isFinite

theorem usable_cacheable (x : Rect) (h : usable x = true) : cacheable x = true := by
  simp only [usable, Bool.and_eq_true] at h
  simp only [cacheable, h.1.1.1.1, h.1.1.1.2, h.1.1.2, h.1.2, Bool.and_self]

theorem cacheable_iff (x : Rect) :
    cacheable x = true ↔ ∃ l t r b, x = ⟨.fin l, .fin t, .fin r, .fin b⟩ := by
  obtain ⟨l, t, r, b⟩ := x
  cases l <;> cases t <;> cases r <;> cases b <;> simp [cacheable, Fl.isFinite]

def maxEntries : Nat := 128

/-- The plain (non-alpha) branch: returned filter and the new cache. `create` stands for
    `CreateTransparentBlackFilter` (a fresh object per call). -/
def getPlain (create : Rect → Nat) (cache : List (Rect × Nat)) (region : Rect) : Nat × List (Rect × Nat) :=
  if !cacheable region then (create region, cache)
  else match cache.lookup region with
    | some f => (f, cache)
    | none =>
      let f := create region
      (f, (region, f) :: (if cache.length ≥ maxEntries then [] else cache))

inductive TB
  | plain (f : Nat)
  | alphaOnly (f : Nat)
  deriving DecidableEq, Repr

/-- `GetTransparentBlackFilter(region, isAlphaOnly)`. -/
def getTB (create : Rect → Nat) (cache : List (Rect × Nat)) (region : Rect) (alphaOnly : Bool) :
    TB × List (Rect × Nat) :=
  let p := getPlain create cache region
  (if alphaOnly then .alphaOnly p.1 else .plain p.1, p.2)

/-- A cache hit returns the cached filter and leaves the cache unchanged. -/
theorem cache_hit (c : Rect → Nat) (cache : List (Rect × Nat)) (r : Rect) (f : Nat)
    (hc : cacheable r = true) (h : cache.lookup r = some f) : getPlain c cache r = (f, cache) := by
  simp [getPlain, hc, h]

/-- After a cacheable call the region maps to the returned filter (the next call hits). -/
theorem cached_after_call (c : Rect → Nat) (cache : List (Rect × Nat)) (r : Rect) (hc : cacheable r = true) :
    (getPlain c cache r).2.lookup r = some (getPlain c cache r).1 := by
  unfold getPlain
  simp only [hc, Bool.not_true, Bool.false_eq_true, ite_false]
  split
  · assumption
  · simp [List.lookup]

/-- The cache never grows beyond 128 entries. -/
theorem cache_bounded (c : Rect → Nat) (cache : List (Rect × Nat)) (r : Rect) (h : cache.length ≤ maxEntries) :
    (getPlain c cache r).2.length ≤ maxEntries := by
  unfold getPlain
  split
  · exact h
  · split
    · exact h
    · simp only [List.length_cons]
      split
      · simp [maxEntries]
      · simp only [maxEntries] at *; omega

/-- Non-finite regions are never cached. -/
theorem uncacheable_not_stored (c : Rect → Nat) (cache : List (Rect × Nat)) (r : Rect) (h : cacheable r = false) :
    getPlain c cache r = (c r, cache) := by
  simp [getPlain, h]

/-- The alpha-only variant is the alpha channel of the very same plain filter (shared cache). -/
theorem alpha_wraps_plain (c : Rect → Nat) (cache : List (Rect × Nat)) (r : Rect) :
    getTB c cache r true = (.alphaOnly (getPlain c cache r).1, (getPlain c cache r).2) ∧
    getTB c cache r false = (.plain (getPlain c cache r).1, (getPlain c cache r).2) := by
  simp [getTB]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``key_equals_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L470-L476", [],
      "Two transparent-black cache keys are equal exactly when their four edges are equal."⟩,
    ⟨``key_equals_refl_nan, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L470-L476", [],
      "A cache key equals itself even with NaN edges (float.Equals semantics)."⟩,
    ⟨``obj_equals_spec, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L478-L479", [],
      "Equals(object) holds only for an equal cache key."⟩,
    ⟨``usable_cacheable, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L16-L20", ["filters.FilterEffectsRegion"],
      "Every usable region is cacheable."⟩,
    ⟨``cacheable_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L16-L20", [],
      "A region is cacheable exactly when its four edges are finite."⟩,
    ⟨``cache_hit, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L566-L595", ["filters.FilterElement"],
      "A cached transparent-black filter is returned for the same region."⟩,
    ⟨``cached_after_call, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L566-L595", [],
      "After a cacheable call the region is cached with the returned filter."⟩,
    ⟨``cache_bounded, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L566-L595", [],
      "The process-wide transparent-black cache never exceeds 128 entries."⟩,
    ⟨``uncacheable_not_stored, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L566-L595", [],
      "Regions with non-finite edges get a fresh filter and are not cached."⟩,
    ⟨``alpha_wraps_plain, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part05.cs", "L566-L595", ["filters.AccessingBackgroundImage"],
      "The alpha-only transparent black wraps the same cached plain filter."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextTransparentBlack
