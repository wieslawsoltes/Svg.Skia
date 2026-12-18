import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `feImage` resource handling

  `CreateImage` (SVG 1.1 §15.16: an image that cannot be loaded, a recursive document reference or an
  empty image yields transparent black over the subregion), `TryCreateLocalFragmentImage`
  (`#id` references render the element, guarded against re-entry), `GetCachedFeImageResource`,
  `CreateFeImageResourceCacheKey`, `ContainsFeImageDocumentReference`, `HasLinearPngGamma`
  (a PNG whose first `gAMA` chunk is `100000`, i.e. gamma 1.0).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImage

/-- A loaded resource: nothing, a raster of a size, or an SVG document (size, compiles+renders). -/
inductive Resource
  | none
  | raster (w h : Nat)
  | svg (w h : Nat) (renders : Bool)

inductive Img
  | transparent
  | local (f : Nat)
  | picture (raster : Bool)
  deriving DecidableEq, Repr

/-- `CreateImage`. `localFragment` is `TryCreateLocalFragmentImage` (`some r` when it handled the href). -/
def createImage (hrefBlank : Bool) (localFragment : Option (Option Nat)) (recursiveDoc : Bool)
    (res : Resource) : Option Img :=
  if hrefBlank then none
  else match localFragment with
    | some (some f) => some (.local f)
    | some none => some .transparent
    | none =>
      if recursiveDoc then some .transparent
      else match res with
        | .none => some .transparent
        | .raster w h => if w = 0 ∨ h = 0 then some .transparent else some (.picture true)
        | .svg w h r => if w = 0 ∨ h = 0 ∨ !r then some .transparent else some (.picture false)

/-- Only a blank `href` yields no filter; every failure renders transparent black instead. -/
theorem image_total (lf : Option (Option Nat)) (rec : Bool) (res : Resource) :
    (createImage false lf rec res).isSome = true ∧ createImage true lf rec res = none := by
  refine ⟨?_, rfl⟩
  unfold createImage
  simp only [Bool.false_eq_true, ite_false]
  split
  · rfl
  · rfl
  · split
    · rfl
    · split
      · rfl
      · split <;> rfl
      · split <;> rfl

/-- A document already being rendered (recursion through `feImage`) is transparent black. -/
theorem recursive_document_transparent (res : Resource) :
    createImage false none true res = some .transparent := rfl

theorem missing_or_empty_transparent (w : Nat) :
    createImage false none false .none = some .transparent ∧
    createImage false none false (.raster 0 w) = some .transparent ∧
    createImage false none false (.svg w 0 true) = some .transparent := by
  simp [createImage]

/-- `TryCreateLocalFragmentImage`: handled iff the trimmed href starts with `#`; a re-entered
    reference (feImage → element → same filter) renders nothing. -/
def localFragment (startsHash entered : Bool) (render : Option Nat) : Option (Option Nat) :=
  if !startsHash then none else if !entered then some none else some render

theorem local_fragment_rules (e : Bool) (r : Option Nat) :
    localFragment false e r = none ∧ localFragment true false r = some none ∧
    localFragment true true r = some r := by
  cases e <;> simp [localFragment]

/-- `GetCachedFeImageResource`: lookup, else load and store (keys compared case-insensitively). -/
def cached {V : Type} (cache : List (String × V)) (key : String) (load : Unit → V) : V × List (String × V) :=
  match cache.lookup key with
  | some v => (v, cache)
  | none => let v := load (); (v, (key, v) :: cache)

theorem cache_hit_returns_stored {V : Type} (cache : List (String × V)) (k : String) (v : V) (load : Unit → V)
    (h : cache.lookup k = some v) : cached cache k load = (v, cache) := by
  simp [cached, h]

theorem cache_miss_stores {V : Type} (cache : List (String × V)) (k : String) (load : Unit → V)
    (h : cache.lookup k = none) :
    (cached cache k load).1 = load () ∧ (cached cache k load).2.lookup k = some (load ()) := by
  simp [cached, h]

/-- `CreateFeImageResourceCacheKey`: the document URI plus the fragment when there is one. -/
def resourceKey (doc frag : List Char) : List Char := if frag.isEmpty then doc else doc ++ frag

/-- Different fragments of one document are cached separately; no fragment means the document. -/
theorem resource_key_separates_fragments (doc f1 f2 : List Char) (h1 : f1 ≠ []) (h2 : f2 ≠ [])
    (h : resourceKey doc f1 = resourceKey doc f2) : f1 = f2 := by
  have e1 : f1.isEmpty = false := by cases f1 <;> simp_all
  have e2 : f2.isEmpty = false := by cases f2 <;> simp_all
  simp only [resourceKey, e1, e2, Bool.false_eq_true, ite_false] at h
  exact List.append_cancel_left h

/-- `ContainsFeImageDocumentReference` over precomputed (lower-cased) document keys. -/
def containsRef (doc : String) (initial : Option String) (refs : Option (List String)) : Bool :=
  initial == some doc || (refs.getD []).contains doc

theorem contains_ref_iff (doc : String) (i : Option String) (refs : Option (List String)) :
    containsRef doc i refs = true ↔ i = some doc ∨ ∃ rs, refs = some rs ∧ doc ∈ rs := by
  cases refs <;> simp [containsRef]

/-! ## `HasLinearPngGamma` -/

def be32 (d : List Nat) (o : Nat) : Nat :=
  d.getD o 0 * 16777216 + d.getD (o + 1) 0 * 65536 + d.getD (o + 2) 0 * 256 + d.getD (o + 3) 0

def isGama (d : List Nat) (o : Nat) : Bool :=
  d.getD o 0 == 103 && d.getD (o + 1) 0 == 65 && d.getD (o + 2) 0 == 77 && d.getD (o + 3) 0 == 65

/-- The chunk walk (fuel = data length; a length with the top bit set is negative in C#). -/
def scanChunks (d : List Nat) : Nat → Nat → Bool
  | 0, _ => false
  | fuel + 1, off =>
    if off + 12 ≤ d.length then
      let len := be32 d off
      if 2147483648 ≤ len ∨ off + 12 + len > d.length then false
      else if isGama d (off + 4) then len == 4 && be32 d (off + 8) == 100000
      else scanChunks d fuel (off + 12 + len)
    else false

def hasLinearPngGamma (d : List Nat) : Bool :=
  decide (33 ≤ d.length) && d.getD 0 0 == 0x89 && d.getD 1 0 == 80 && d.getD 2 0 == 78 && d.getD 3 0 == 71 &&
    scanChunks d d.length 8

theorem linear_gamma_requires_png (d : List Nat) (h : hasLinearPngGamma d = true) :
    33 ≤ d.length ∧ d.getD 0 0 = 0x89 ∧ d.getD 1 0 = 80 ∧ d.getD 2 0 = 78 ∧ d.getD 3 0 = 71 := by
  simp only [hasLinearPngGamma, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at h
  exact ⟨h.1.1.1.1.1, h.1.1.1.1.2, h.1.1.1.2, h.1.1.2, h.1.2⟩

def sig : List Nat := [0x89, 80, 78, 71, 13, 10, 26, 10]
def ihdr : List Nat := [0, 0, 0, 13, 73, 72, 68, 82] ++ List.replicate 13 0 ++ [0, 0, 0, 0]
def gama (g : Nat) : List Nat := [0, 0, 0, 4, 103, 65, 77, 65, g / 16777216 % 256, g / 65536 % 256, g / 256 % 256, g % 256, 0, 0, 0, 0]

theorem gamma_vectors :
    hasLinearPngGamma (sig ++ ihdr ++ gama 100000) = true ∧
    hasLinearPngGamma (sig ++ ihdr ++ gama 45455) = false ∧
    hasLinearPngGamma ([0x47] ++ (sig ++ ihdr ++ gama 100000).tail) = false := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``image_total, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L73-L181", ["filters.feImageElement", "attribute.xlink:href"],
      "feImage yields a filter for every non-blank href; failures render transparent black."⟩,
    ⟨``recursive_document_transparent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L73-L181", ["filters.feImageElement"],
      "A recursive feImage document reference renders transparent black."⟩,
    ⟨``missing_or_empty_transparent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L73-L181", ["filters.feImageElement"],
      "Unloadable and empty images render transparent black."⟩,
    ⟨``local_fragment_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L348-L401", ["filters.feImageElement"],
      "Local #fragment references are handled locally and a re-entered reference renders nothing."⟩,
    ⟨``cache_hit_returns_stored, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L183-L195", [],
      "A cached feImage resource is returned without reloading."⟩,
    ⟨``cache_miss_stores, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L183-L195", [],
      "A loaded feImage resource is stored under its key."⟩,
    ⟨``resource_key_separates_fragments, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L197-L206", [],
      "Different fragments of one document get different cache keys."⟩,
    ⟨``contains_ref_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L208-L231", ["filters.feImageElement"],
      "A document is a recursive reference iff it is the initial reference or an active reference."⟩,
    ⟨``linear_gamma_requires_png, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L302-L338", [],
      "HasLinearPngGamma only accepts data with a PNG signature."⟩,
    ⟨``gamma_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L302-L338", [],
      "gAMA 100000 is linear, 45455 is not, a broken signature is rejected."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImage
