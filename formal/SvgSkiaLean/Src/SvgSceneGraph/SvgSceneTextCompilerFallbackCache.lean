import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part01.cs — fallback code point cache and cache keys

  `FlattenedCodepointTextList` (indexer and enumerator over a slice), the structural equality of
  `TextPathGeometryCacheKey` and `FallbackCodepointCacheKey` (both `Equals` overloads), the
  `FallbackCodepointCacheKey` constructor and `GetHashCode` (`hash = hash·397 ^ field`, so equal
  keys hash equally), `FallbackCodepointResolver.Resolve` / `ResolveWithLocalBounds` (memoised,
  cleared past 4096 entries but always keeping the fresh entry), `GetFallbackCodepointResolver`
  and `AddLocalBounds`. Keys are records of their fields; resolution and bounds are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFallbackCache

/-- `FlattenedCodepointTextList.this[]`. -/
def item (cps : List String) (start count i : Nat) : Option String := if i < count then cps[start + i]? else none

/-- `FlattenedCodepointTextList.GetEnumerator`. -/
def enumerate (cps : List String) (start count : Nat) : List String := (cps.drop start).take count

theorem item_matches_enumerate (cps : List String) (st c i : Nat) (hi : i < c) :
    item cps st c i = (enumerate cps st c)[i]? := by
  simp [item, enumerate, hi]

theorem enumerate_length (cps : List String) (st c : Nat) (h : st + c ≤ cps.length) : (enumerate cps st c).length = c := by
  simp [enumerate]; omega

/-- `TextPathGeometryCacheKey` (source identity, signature, transform, side, scale, viewport). -/
structure GeoKey where
  inline : Bool
  source : Nat
  signature : Int
  transform : List Rat
  rightSide : Bool
  scale : Rat
  viewport : Rat × Rat × Rat × Rat
  deriving DecidableEq, Repr

def geoEquals (a b : GeoKey) : Bool := a.inline == b.inline && a.source == b.source && a.signature == b.signature &&
  a.transform == b.transform && a.rightSide == b.rightSide && a.scale == b.scale && a.viewport == b.viewport

theorem geo_equals_iff (a b : GeoKey) : geoEquals a b = true ↔ a = b := by
  cases a; cases b; simp [geoEquals]; grind

/-- `Equals(object)`: only another key can be equal. -/
def geoEqualsObj (a : GeoKey) (o : Option GeoKey) : Bool := match o with | some b => geoEquals a b | none => false

theorem geo_equals_obj_refl (a : GeoKey) : geoEqualsObj a (some a) = true ∧ geoEqualsObj a none = false := by
  simp [geoEqualsObj, (geo_equals_iff a a).mpr rfl]

/-- `FallbackCodepointCacheKey` (text, family, paint fields; reduced to representative fields). -/
structure FbKey where
  text : String
  family : Option String
  size : Rat
  stroke : Rat
  typeface : Option String
  deriving DecidableEq, Repr

def mkKey (text : String) (family : Option String) (size stroke : Rat) (tf : Option String) : FbKey :=
  ⟨text, family, size, stroke, tf⟩

theorem key_text_distinct (t u : String) (f : Option String) (s k : Rat) (tf : Option String) (h : t ≠ u) :
    mkKey t f s k tf ≠ mkKey u f s k tf := by simp [mkKey, h]

def fbEquals (a b : FbKey) : Bool := a.text == b.text && a.family == b.family && a.size == b.size &&
  a.stroke == b.stroke && a.typeface == b.typeface

theorem fb_equals_iff (a b : FbKey) : fbEquals a b = true ↔ a = b := by
  cases a; cases b; simp [fbEquals]; grind

def fbEqualsObj (a : FbKey) (o : Option FbKey) : Bool := match o with | some b => fbEquals a b | none => false

theorem fb_equals_obj_none (a : FbKey) : fbEqualsObj a none = false ∧ fbEqualsObj a (some a) = true := by
  simp [fbEqualsObj, (fb_equals_iff a a).mpr rfl]

/-- `GetHashCode`: `hash·397 ^ field` over the field hashes (32-bit). -/
def combine (h v : BitVec 32) : BitVec 32 := (h * 397) ^^^ v

def hashFields (fields : List (BitVec 32)) : BitVec 32 :=
  match fields with
  | [] => 0
  | f :: fs => fs.foldl combine f

/-- Equal keys produce equal hashes (the field hash function is applied pointwise), and the last
    field always influences the hash. -/
theorem hash_consistent (fh : FbKey → List (BitVec 32)) (a b : FbKey) (h : fbEquals a b = true) :
    hashFields (fh a) = hashFields (fh b) := by
  rw [(fb_equals_iff a b).mp h]

theorem hash_last_field (pre : BitVec 32) (fs : List (BitVec 32)) (x y : BitVec 32) (h : x ≠ y) :
    hashFields (pre :: fs ++ [x]) ≠ hashFields (pre :: fs ++ [y]) := by
  simp only [hashFields, List.cons_append, List.foldl_append, List.foldl_cons, List.foldl_nil, combine]
  intro e
  apply h
  have := congrArg (fun z => (List.foldl combine pre fs * 397) ^^^ z) e
  simpa [← BitVec.xor_assoc, BitVec.xor_self, BitVec.zero_xor] using this

/-- `FallbackCodepointResolver.Resolve` over an association-list cache with limit `n`. -/
def resolve (cache : List (FbKey × Nat)) (k : FbKey) (compute : Nat) (n : Nat) : Nat × List (FbKey × Nat) :=
  match cache.lookup k with
  | some v => (v, cache)
  | none =>
    let c := (k, compute) :: cache
    if c.length > n then (compute, [(k, compute)]) else (compute, c)

/-- After resolving, the key is cached with the returned value, and the cache stays bounded. -/
theorem resolve_caches (c : List (FbKey × Nat)) (k : FbKey) (v n : Nat) (hn : c.length ≤ n) :
    ((resolve c k v n).2.lookup k = some (resolve c k v n).1) ∧ (resolve c k v n).2.length ≤ n + 1 := by
  unfold resolve
  split
  · rename_i w hw; simp [hw]; omega
  · dsimp only
    split
    · simp
    · simp; omega

/-- `ResolveWithLocalBounds`: entries carry `(value, hasBounds)`; a cached entry without bounds is
    upgraded in place. -/
def resolveBounds (cache : List (FbKey × (Nat × Bool))) (k : FbKey) (compute : Nat) (addBounds : Nat → Nat × Bool) :
    Nat × Bool :=
  match cache.lookup k with
  | some (v, true) => (v, true)
  | some (v, false) => addBounds v
  | none => addBounds compute

theorem resolve_bounds_cached (c : List (FbKey × (Nat × Bool))) (k : FbKey) (v m : Nat) (f : Nat → Nat × Bool)
    (h : c.lookup k = some (v, true)) : resolveBounds c k m f = (v, true) := by simp [resolveBounds, h]

/-- `AddLocalBounds`. -/
def addLocalBounds (v : Nat) (bounds : Option Nat) : Nat × Bool := match bounds with | some _ => (v, true) | none => (v, false)

theorem add_local_bounds_flag (v : Nat) (b : Option Nat) : (addLocalBounds v b).2 = b.isSome ∧ (addLocalBounds v b).1 = v := by
  cases b <;> simp [addLocalBounds]

/-- `GetFallbackCodepointResolver`: shared per owner document, fresh otherwise. -/
def resolverFor (doc : Option Nat) (table : Nat → Nat) (fresh : Nat) : Nat := match doc with | some d => table d | none => fresh

theorem resolver_shared (d : Nat) (t : Nat → Nat) (a b : Nat) : resolverFor (some d) t a = resolverFor (some d) t b := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part01.cs"
  [ ⟨``item_matches_enumerate, .impl, s, f, "L182-L190", [], "The flattened code point indexer matches the enumeration."⟩,
    ⟨``enumerate_length, .impl, s, f, "L193-L200", [], "The flattened code point enumeration yields count items."⟩,
    ⟨``geo_equals_iff, .impl, s, f, "L259-L271", ["element.textPath"], "TextPathGeometryCacheKey equality is structural."⟩,
    ⟨``geo_equals_obj_refl, .impl, s, f, "L273-L273", [], "Equals(object) only matches another key."⟩,
    ⟨``key_text_distinct, .impl, s, f, "L342-L387", [], "Fallback cache keys distinguish code points."⟩,
    ⟨``fb_equals_iff, .impl, s, f, "L421-L454", [], "FallbackCodepointCacheKey equality is structural."⟩,
    ⟨``fb_equals_obj_none, .impl, s, f, "L456-L459", [], "FallbackCodepointCacheKey.Equals(object) only matches keys."⟩,
    ⟨``hash_consistent, .impl, s, f, "L461-L498", [], "Equal fallback keys have equal hash codes."⟩,
    ⟨``hash_last_field, .impl, s, f, "L461-L498", [], "The last hashed field always changes the hash."⟩,
    ⟨``resolve_caches, .perf, s, f, "L514-L541", [], "Resolve caches the result and keeps the cache bounded."⟩,
    ⟨``resolve_bounds_cached, .impl, s, f, "L543-L577", [], "Cached entries with bounds are reused."⟩,
    ⟨``resolver_shared, .impl, s, f, "L580-L585", [], "Fallback resolvers are shared per document."⟩,
    ⟨``add_local_bounds_flag, .impl, s, f, "L587-L592", [], "AddLocalBounds flags found bounds."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFallbackCache
