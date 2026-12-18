import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part34.cs — text-path geometry cache and signatures

  The text-path geometry cache (`AddCachedTextPathGeometry`: insert once, FIFO eviction past 256
  entries) is keyed by a geometry signature built with `MixSignature(s, v) = s·397 ^ (uint)v` on
  64-bit integers: `CreateReferencedElementGeometrySignature`, `MixSvgPathGeometrySignature`,
  `GetRawPathData`, `MixPathBasedGeometrySignature`, `MixGeometryUnitPropertySignature`,
  `MixCascadedCssPropertySignature`, `MixComputedPropertySignature`,
  `MixComputedStylePropertySignature`, `MixPathSegmentListGeometrySignature`,
  `MixPathSegmentSignature` (one tag per segment kind), `MixPointCollectionSignature`, and the
  string `MixSignature` (length then characters). Also `MatrixEquals`, `IsIdentityTransform`,
  `GetTransformMaxScale`, `GetTextPathReferenceTransform`, `GetTextPathSamplingScale`,
  `TryResolveTextPathGeometry` and `ReversePathSamples`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerGeometrySignature

/-- `MixSignature(long, int)` (the int is zero-extended through `uint`). -/
def mix (s : BitVec 64) (v : BitVec 32) : BitVec 64 := (s * 397) ^^^ v.setWidth 64

theorem mix_injective (s : BitVec 64) (a b : BitVec 32) (h : mix s a = mix s b) : a = b := by
  unfold mix at h
  have := congrArg (fun x => (s * 397) ^^^ x) h
  simp only [← BitVec.xor_assoc, BitVec.xor_self, BitVec.zero_xor] at this
  have h2 := congrArg (fun x : BitVec 64 => x.setWidth 32) this
  simpa using h2

def mixAll (s : BitVec 64) (vs : List (BitVec 32)) : BitVec 64 := vs.foldl mix s

/-- `MixSignature(long, string)`: length, then every character; `null` mixes 0. -/
def mixString (s : BitVec 64) (v : Option (List (BitVec 32))) : BitVec 64 :=
  match v with | none => mix s 0 | some cs => mixAll (mix s (BitVec.ofNat 32 cs.length)) cs

theorem mix_string_last_char (s : BitVec 64) (cs : List (BitVec 32)) (a b : BitVec 32) (h : a ≠ b) :
    mixString s (some (cs ++ [a])) ≠ mixString s (some (cs ++ [b])) := by
  simp only [mixString, mixAll, List.length_append, List.length_singleton, List.foldl_append, List.foldl_cons,
    List.foldl_nil]
  intro e; exact h (mix_injective _ _ _ e)

/-- `MixPathSegmentSignature` kind tags. -/
inductive Seg | move | line | cubic | quad | arc | close
  deriving DecidableEq, Repr

def segTag : Seg → BitVec 32 | .move => 1 | .line => 2 | .cubic => 3 | .quad => 4 | .arc => 5 | .close => 6

theorem seg_tag_injective (a b : Seg) (h : segTag a = segTag b) : a = b := by
  cases a <;> cases b <;> simp_all [segTag] <;> contradiction

/-- `MixPathSegmentSignature`: kind tag, relative flag, then the end point. -/
def segSig (s : BitVec 64) (k : Seg) (rel : Bool) (pt : List (BitVec 32)) : BitVec 64 :=
  mixAll (mix (mix s (segTag k)) (if rel then 1 else 0)) pt

theorem seg_sig_kind (s : BitVec 64) (a b : Seg) (h : a ≠ b) : mix s (segTag a) ≠ mix s (segTag b) := by
  intro e; exact h (seg_tag_injective _ _ (mix_injective _ _ _ e))

/-- `MixPathSegmentListGeometrySignature`: `null` mixes 0, otherwise the count then the segments. -/
def listSig (s : BitVec 64) (segs : Option (List (BitVec 64 → BitVec 64))) : BitVec 64 :=
  match segs with | none => mix s 0 | some l => l.foldl (fun acc f => f acc) (mix s (BitVec.ofNat 32 l.length))

theorem list_sig_null_empty (s : BitVec 64) : listSig s none = listSig s (some []) := rfl

/-- `MixPointCollectionSignature`: `null` mixes 0, otherwise the count then (type, value, empty). -/
def pointsSig (s : BitVec 64) (ps : Option (List (BitVec 32 × BitVec 32 × Bool))) : BitVec 64 :=
  match ps with
  | none => mix s 0
  | some l => l.foldl (fun acc p => mix (mix (mix acc p.1) p.2.1) (if p.2.2 then 1 else 0)) (mix s (BitVec.ofNat 32 l.length))

theorem points_sig_count (s : BitVec 64) (p : BitVec 32 × BitVec 32 × Bool) :
    pointsSig s none = pointsSig s (some []) ∧
    pointsSig s (some [p]) = mix (mix (mix (mix s 1) p.1) p.2.1) (if p.2.2 then 1 else 0) := by
  simp [pointsSig]

/-- `MixCascadedCssPropertySignature` / `MixComputedPropertySignature` /
    `MixComputedStylePropertySignature`: a presence flag is mixed before the value, so a present
    value never shares the absent prefix. -/
def presence (s : BitVec 64) (v : Option (BitVec 64 → BitVec 64)) : BitVec 64 :=
  match v with | some f => f (mix s 1) | none => mix s 0

theorem presence_flag (s : BitVec 64) : mix s 1 ≠ mix s 0 := by
  intro e; have := mix_injective _ _ _ e; exact absurd this (by decide)

theorem presence_absent (s : BitVec 64) : presence s none = mix s 0 := rfl

theorem presence_present (s : BitVec 64) (f : BitVec 64 → BitVec 64) : presence s (some f) = f (mix s 1) := rfl

/-- `inherit`/`unset` additionally mix the computed value. -/
def cascaded (s : BitVec 64) (own : Option (BitVec 32 × Bool)) (computed : BitVec 64 → BitVec 64) : BitVec 64 :=
  match own with
  | none => mix s 0
  | some (v, inheritLike) => let t := mix (mix s 1) v; if inheritLike then computed t else t

theorem cascaded_plain (s : BitVec 64) (v : BitVec 32) (c : BitVec 64 → BitVec 64) :
    cascaded s (some (v, false)) c = mix (mix s 1) v := rfl

/-- `MixGeometryUnitPropertySignature`: unit type, value and emptiness of the fallback. -/
def unitSig (s : BitVec 64) (ty val : BitVec 32) (empty : Bool) : BitVec 64 := mix (mix (mix s ty) val) (if empty then 1 else 0)

theorem unit_sig_empty_flag (s : BitVec 64) (t v : BitVec 32) : unitSig s t v true ≠ unitSig s t v false := by
  intro e; have := mix_injective _ _ _ e; simp at this

/-- `MixPathBasedGeometrySignature`: fill rule then path length. -/
def pathBasedSig (s : BitVec 64) (fillRule pathLength : BitVec 32) : BitVec 64 := mix (mix s fillRule) pathLength

theorem path_based_length (s : BitVec 64) (f a b : BitVec 32) (h : a ≠ b) : pathBasedSig s f a ≠ pathBasedSig s f b := by
  intro e; exact h (mix_injective _ _ _ e)

/-- `MixSvgPathGeometrySignature` order: fill rule, path length, segments, `d` declaration. -/
def svgPathSig (s : BitVec 64) (fillRule pathLength : BitVec 32) (segs css : BitVec 64 → BitVec 64) : BitVec 64 :=
  css (segs (mix (mix s fillRule) pathLength))

theorem svg_path_sig_composes (s : BitVec 64) (f p : BitVec 32) (g c : BitVec 64 → BitVec 64) :
    svgPathSig s f p g c = c (g (pathBasedSig s f p)) := rfl

/-- `GetRawPathData`: the raw `d` attribute only when it is a segment list. -/
def rawPathData {P : Type} (attr : Option (Option P)) : Option P := attr.bind id

theorem raw_path_data_missing {P : Type} : rawPathData (none : Option (Option P)) = none := rfl

/-- `CreateReferencedElementGeometrySignature`: shape-specific mixing; unknown elements keep the
    type-name signature. -/
inductive Elem | path | rect | circle | ellipse | line | polyline | polygon | other
  deriving DecidableEq, Repr

def elementSig (base : BitVec 64) (shape : Elem → BitVec 64 → BitVec 64) (e : Elem) : BitVec 64 :=
  if e = .other then base else shape e base

theorem element_sig_other (b : BitVec 64) (f : Elem → BitVec 64 → BitVec 64) : elementSig b f .other = b := rfl

/-- `AddCachedTextPathGeometry`: insert once; evict the oldest keys past the limit. -/
def addCached (cache order : List Nat) (k limit : Nat) : List Nat × List Nat :=
  if k ∈ cache then (cache, order)
  else
    let c := k :: cache
    let o := order ++ [k]
    let excess := c.length - limit
    (c.filter (· ∉ o.take excess), o.drop excess)

theorem add_cached_existing (c o : List Nat) (k n : Nat) (h : k ∈ c) : addCached c o k n = (c, o) := by
  simp [addCached, h]

/-- `MatrixEquals` / `IsIdentityTransform`: component-wise. -/
def matrixEq (a b : List Rat) : Bool := a == b

def identity : List Rat := [1, 0, 0, 0, 1, 0, 0, 0, 1]

theorem matrix_eq_refl (a : List Rat) : matrixEq a a = true := by simp [matrixEq]

theorem identity_check (m : List Rat) : matrixEq m identity = true ↔ m = identity := by simp [matrixEq]

/-- `GetTransformMaxScale` from the squared column lengths: identity → 1, degenerate → 1. -/
def maxScale (isIdentity : Bool) (sx sy : Rat) : Rat := if isIdentity then 1 else if 0 < max sx sy then max sx sy else 1

theorem max_scale_positive (i : Bool) (a b : Rat) : 0 < maxScale i a b := by
  unfold maxScale; split
  · decide
  · split
    · assumption
    · decide

/-- `GetTextPathReferenceTransform`: identity without transforms. -/
def referenceTransform (transforms : Option (List Rat)) : List Rat := transforms.getD identity

theorem reference_transform_none : referenceTransform none = identity := rfl

/-- `GetTextPathSamplingScale`: the product of the scales along the chain. -/
def samplingScale (scales : List Rat) : Rat := scales.foldl (· * ·) 1

theorem sampling_scale_identity : samplingScale [1, 1] = 1 ∧ samplingScale [2, 3] = 6 := by decide +kernel

/-- `TryResolveTextPathGeometry`: no cache key → empty geometry and failure. -/
def resolveGeometry (key : Option Nat) (lookup : Nat → Option Rat) (build : Nat → Option Rat) : Option Rat :=
  key.bind fun k => (lookup k).or (build k)

theorem resolve_geometry_no_key (l b : Nat → Option Rat) : resolveGeometry none l b = none := rfl

/-- `ReversePathSamples`: distances measured from the other end. -/
def reverseDistances (ds : List Rat) : List Rat :=
  match ds.getLast? with | none => [] | some t => (ds.reverse.map fun d => t - d)

theorem reverse_distances_start (ds : List Rat) (t : Rat) (h : ds.getLast? = some t) :
    (reverseDistances ds).head? = some 0 := by
  simp only [reverseDistances, h]
  simp <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part34.cs"
  let tp := ["element.textPath"]
  [ ⟨``add_cached_existing, .perf, s, f, "L21-L52", tp, "AddCachedTextPathGeometry never overwrites an entry."⟩,
    ⟨``element_sig_other, .impl, s, f, "L54-L70", tp, "Unknown referenced elements keep the type signature."⟩,
    ⟨``svg_path_sig_composes, .impl, s, f, "L72-L79", tp, "Path signatures mix fill rule, length, segments and d."⟩,
    ⟨``raw_path_data_missing, .impl, s, f, "L81-L86", tp, "Without a raw d attribute no raw path data is used."⟩,
    ⟨``path_based_length, .impl, s, f, "L141-L167", ["attribute.pathLength"], "Different pathLength values give different signatures."⟩,
    ⟨``unit_sig_empty_flag, .impl, s, f, "L169-L175", [], "Empty and set geometry units are distinguished."⟩,
    ⟨``cascaded_plain, .impl, s, f, "L177-L195", [], "Plain CSS declarations mix presence and value."⟩,
    ⟨``presence_flag, .impl, s, f, "L197-L225", [], "Attribute presence is distinguished from absence."⟩,
    ⟨``presence_absent, .impl, s, f, "L227-L240", [], "A missing computed value mixes 0."⟩,
    ⟨``list_sig_null_empty, .impl, s, f, "L247-L261", tp, "Missing and empty path data share a signature."⟩,
    ⟨``seg_sig_kind, .impl, s, f, "L263-L286", tp, "Different segment kinds give different signatures."⟩,
    ⟨``points_sig_count, .impl, s, f, "L298-L314", ["attribute.points"], "Point collections mix their count first."⟩,
    ⟨``mix_string_last_char, .impl, s, f, "L323-L337", [], "Strings differing in their last character get different signatures."⟩,
    ⟨``matrix_eq_refl, .impl, s, f, "L360-L371", [], "MatrixEquals is reflexive."⟩,
    ⟨``resolve_geometry_no_key, .impl, s, f, "L373-L475", tp, "Without a cache key no text-path geometry resolves."⟩,
    ⟨``reference_transform_none, .impl, s, f, "L477-L482", ["attribute.transform"], "No transforms means the identity."⟩,
    ⟨``sampling_scale_identity, .impl, s, f, "L484-L496", ["attribute.transform"], "Sampling scales multiply along the ancestor chain."⟩,
    ⟨``max_scale_positive, .impl, s, f, "L498-L509", [], "The transform scale is positive."⟩,
    ⟨``identity_check, .impl, s, f, "L511-L522", [], "IsIdentityTransform is component equality with the identity."⟩,
    ⟨``reverse_distances_start, .impl, s, f, "L542-L564", ["element.textPath"], "Reversed samples start at distance 0."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerGeometrySignature
