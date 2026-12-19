import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.cs — quantified laws

  The compile context's memo caches (references, solid fill paints, marker declaration scans)
  are transparent: with a consistent cache every lookup returns what direct computation would,
  and the updated cache stays consistent.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerDepth

/-- Association-list lookup used for the dictionaries. -/
def find {K V : Type} [DecidableEq K] : List (K × V) → K → Option V
  | [], _ => none
  | (k, v) :: rest, q => if k = q then some v else find rest q

/-- Every cached value is the value direct computation gives for its key. -/
def Consistent {K V : Type} (f : K → V) (cache : List (K × V)) : Prop := ∀ p ∈ cache, p.2 = f p.1

theorem find_consistent {K V : Type} [DecidableEq K] (f : K → V) (cache : List (K × V)) (k : K) (v : V)
    (hc : Consistent f cache) (h : find cache k = some v) : v = f k := by
  induction cache with
  | nil => simp [find] at h
  | cons p rest ih =>
    obtain ⟨k', v'⟩ := p
    simp only [find] at h
    split at h
    · rename_i he; subst he
      simp only [Option.some.injEq] at h; subst h
      exact hc (k', v') (by simp)
    · exact ih (fun q hq => hc q (by simp [hq])) h

/-- Generic memo step: hit returns the cached value, miss computes and stores it. -/
def memo {K V : Type} [DecidableEq K] (f : K → V) (cache : List (K × V)) (k : K) : V × List (K × V) :=
  match find cache k with
  | some v => (v, cache)
  | none => (f k, (k, f k) :: cache)

theorem memo_transparent {K V : Type} [DecidableEq K] (f : K → V) (cache : List (K × V)) (k : K)
    (hc : Consistent f cache) : (memo f cache k).1 = f k ∧ Consistent f (memo f cache k).2 := by
  unfold memo
  split
  · rename_i v hv; exact ⟨find_consistent f cache k v hc hv, hc⟩
  · refine ⟨rfl, ?_⟩
    intro p hp
    rcases List.mem_cons.mp hp with rfl | hp
    · rfl
    · exact hc p hp

/-- `ResolveReference<T>`: uncacheable references resolve directly, others through the cache. -/
def resolveReference {U E : Type} [DecidableEq U] (cacheable : U → Bool) (resolve : U → E)
    (cache : List (U × E)) (u : U) : E × List (U × E) :=
  if cacheable u then memo resolve cache u else (resolve u, cache)

theorem resolve_reference_transparent {U E : Type} [DecidableEq U] (cacheable : U → Bool)
    (resolve : U → E) (cache : List (U × E)) (u : U) (hc : Consistent resolve cache) :
    (resolveReference cacheable resolve cache u).1 = resolve u ∧
    Consistent resolve (resolveReference cacheable resolve cache u).2 := by
  unfold resolveReference
  split
  · exact memo_transparent resolve cache u hc
  · exact ⟨rfl, hc⟩

/-- `TryGetCachedSolidFillPaint`: no cache key means no cached paint. -/
def cachedSolidFillPaint {K P : Type} [DecidableEq K] (create : K → P) (cache : List (K × P))
    (key : Option K) : Option P × List (K × P) :=
  match key with
  | none => (none, cache)
  | some k => let r := memo create cache k; (some r.1, r.2)

theorem cached_solid_fill_paint_transparent {K P : Type} [DecidableEq K] (create : K → P)
    (cache : List (K × P)) (key : Option K) (hc : Consistent create cache) :
    (cachedSolidFillPaint create cache key).1 = key.map create ∧
    Consistent create (cachedSolidFillPaint create cache key).2 := by
  cases key with
  | none => exact ⟨rfl, hc⟩
  | some k =>
    have := memo_transparent create cache k hc
    exact ⟨by simp [cachedSolidFillPaint, this.1], this.2⟩

/-- `MayContainMarkerReferenceDeclarations`: elements outside a document are scanned directly;
    documents are scanned once and the answer is cached per document. -/
def mayContainMarkerRefs {D El : Type} [DecidableEq D] (scanDoc : D → Bool) (scanEl : El → Bool)
    (cache : List (D × Bool)) (doc : Option D) (el : El) : Bool × List (D × Bool) :=
  match doc with
  | none => (scanEl el, cache)
  | some d => memo scanDoc cache d

theorem may_contain_marker_refs_transparent {D El : Type} [DecidableEq D] (scanDoc : D → Bool)
    (scanEl : El → Bool) (cache : List (D × Bool)) (doc : Option D) (el : El)
    (hc : Consistent scanDoc cache) :
    (mayContainMarkerRefs scanDoc scanEl cache doc el).1 =
      (match doc with | some d => scanDoc d | none => scanEl el) ∧
    Consistent scanDoc (mayContainMarkerRefs scanDoc scanEl cache doc el).2 := by
  cases doc with
  | none => exact ⟨rfl, hc⟩
  | some d => exact memo_transparent scanDoc cache d hc

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.cs"
  [ ⟨``resolve_reference_transparent, .impl, s, f, "L280-L301", [], "Cached reference resolution returns the direct resolution and keeps the cache consistent."⟩,
    ⟨``cached_solid_fill_paint_transparent, .impl, s, f, "L303-L324", [], "Cached solid fill paints equal freshly created paints for their key."⟩,
    ⟨``may_contain_marker_refs_transparent, .impl, s, f, "L326-L343", [], "Per-document marker declaration answers equal a fresh scan."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerDepth
