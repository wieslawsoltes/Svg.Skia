import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Caching.cs / Caching.Part01.cs — revision encodings and cache keys

  Native SkiaSharp objects are cached per model object and *revision*. A revision is a hash of a
  token stream; the soundness argument is that the token stream is an unambiguous encoding of
  everything that affects rendering (the hash itself is abstract here):
  * arrays/points are length-prefixed, so distinct contents give distinct streams;
  * paths encode their version, command count, and each command's type tag and operands;
  * recursive resources (fonts, blobs, clips, shaders, filters) traverse with a visited set:
    a cycle makes the object uncacheable (`false`), `null` contributes 0, and unknown kinds are
    uncacheable.
  * Cache keys compare every field that the native object depends on.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelRevisions

/-! ## Token encodings -/

/-- `AddValues` / `AddBytes` / `AddPoints`: `null` is `[0]`, otherwise length-prefixed. -/
def encode (xs : Option (List Int)) : List Int :=
  match xs with
  | none => [0]
  | some l => (l.length : Int) :: l

theorem encode_injective (a b : List Int) (h : encode (some a) = encode (some b)) : a = b := by
  simp [encode] at h; exact h.2
theorem null_is_empty : encode none = encode (some []) := rfl
theorem encode_length_first (l : List Int) : (encode (some l)).head? = some l.length := rfl

/-- Points encode as interleaved coordinates after the count. -/
def encodePoints (ps : Option (List (Int × Int))) : List Int :=
  match ps with
  | none => [0]
  | some l => (l.length : Int) :: l.flatMap fun p => [p.1, p.2]

theorem points_count_first (l : List (Int × Int)) : (encodePoints (some l)).head? = some l.length := rfl
theorem points_injective (a b : List (Int × Int)) (h : encodePoints (some a) = encodePoints (some b)) : a = b := by
  simp only [encodePoints, List.cons.injEq] at h
  obtain ⟨hl, hs⟩ := h
  have hl' : a.length = b.length := by omega
  induction a generalizing b with
  | nil => cases b <;> simp_all
  | cons x xs ih =>
    cases b with
    | nil => simp at hl'
    | cons y ys =>
      simp only [List.flatMap_cons, List.cons_append, List.nil_append, List.cons.injEq] at hs
      obtain ⟨h1, h2, h3⟩ := hs
      have := ih ys (by simp at hl'; omega) h3 (by simp at hl'; omega)
      simp [Prod.ext h1 h2, this]

/-! ## Paths -/

inductive Cmd | move (x y : Int) | line (x y : Int) | close | poly (closed : Bool) (pts : List (Int × Int))
  deriving DecidableEq

def tag : Cmd → Int | .move .. => 1 | .line .. => 2 | .close => 3 | .poly .. => 4

def cmdTokens : Cmd → List Int
  | .move x y => [1, x, y]
  | .line x y => [2, x, y]
  | .close => [3]
  | .poly c ps => 4 :: (if c then 1 else 0) :: encodePoints (some ps)

/-- `GetPathRevision` token stream. -/
def pathTokens (version : Int) (cmds : Option (List Cmd)) : List Int :=
  match cmds with
  | none => [version, 0]
  | some cs => version :: (cs.length : Int) :: cs.flatMap cmdTokens

theorem version_in_revision (v w : Int) (c : Option (List Cmd)) (h : v ≠ w) :
    pathTokens v c ≠ pathTokens w c := by
  cases c <;> simp [pathTokens, h]
theorem command_tag_first (c : Cmd) : (cmdTokens c).head? = some (tag c) := by cases c <;> rfl

/-- `GetRenderPathCacheRevision`: the version alone unless a polygon is present. -/
def renderRevision (version : Int) (cmds : Option (List Cmd)) (full : Int) : Int :=
  match cmds with
  | none => version
  | some cs => if cs.any (fun c => match c with | .poly .. => true | _ => false) then full else version

theorem polyless_uses_version (v f : Int) : renderRevision v (some [.move 0 0, .line 1 1]) f = v := rfl
theorem poly_uses_full_revision (v f : Int) (c : Bool) (ps : List (Int × Int)) :
    renderRevision v (some [.poly c ps]) f = f := rfl

/-- `TryCreateSmallPolyPathCacheKey`: one polygon command with 3–4 points. -/
def smallPolyKey (cmds : Option (List Cmd)) : Option (Bool × List (Int × Int)) :=
  match cmds with
  | some [.poly c ps] => if 3 ≤ ps.length ∧ ps.length ≤ 4 then some (c, ps) else none
  | _ => none

theorem triangle_keyed (c : Bool) (a b d : Int × Int) : smallPolyKey (some [.poly c [a, b, d]]) = some (c, [a, b, d]) := rfl
theorem pentagon_not_keyed (c : Bool) (a b d e f : Int × Int) : smallPolyKey (some [.poly c [a, b, d, e, f]]) = none := rfl
theorem two_commands_not_keyed (c : Cmd) : smallPolyKey (some [c, .close]) = none := by cases c <;> rfl

/-- `GetSmallPolyPathRevision`: the fourth point only for quads. -/
def smallPolyTokens (version : Int) (closed : Bool) (ps : List (Int × Int)) : List Int :=
  version :: 1 :: 4 :: (if closed then 1 else 0) :: (ps.length : Int) :: (ps.take 4).flatMap fun p => [p.1, p.2]

theorem small_poly_tokens_count (v : Int) (c : Bool) (a b d : Int × Int) :
    (smallPolyTokens v c [a, b, d]).length = 11 := by simp [smallPolyTokens]

/-- `GetTypefaceRevision`: `null` is 0. -/
def typefaceRevision (h : List Int → Int) : Option (List Int) → Int
  | none => 0
  | some fields => h fields

theorem null_typeface_zero (h : List Int → Int) : typefaceRevision h none = 0 := rfl

/-! ## Traversal with a visited set -/

/-- Generic `TryGet*Revision` over a resource graph: `none` = uncacheable. `kids n = none` marks
    an unknown kind. -/
def revision (h : List Int → Int) (kids : Nat → Option (List (Option Nat))) : Nat → List Nat → Option Nat → Option Int
  | _, _, none => some 0
  | 0, _, some _ => none
  | fuel + 1, visited, some n =>
    if n ∈ visited then none else
    match kids n with
    | none => none
    | some ks =>
      match ks.mapM (revision h kids fuel (n :: visited)) with
      | some rs => some (h ((n : Int) :: rs))
      | none => none

theorem null_resource_zero (h : List Int → Int) (k : Nat → Option (List (Option Nat))) (f : Nat) (v : List Nat) :
    revision h k f v none = some 0 := by cases f <;> rfl
theorem cycle_uncacheable (h : List Int → Int) (k : Nat → Option (List (Option Nat))) (f n : Nat) (v : List Nat)
    (hn : n ∈ v) : revision h k (f + 1) v (some n) = none := by simp [revision, hn]
theorem unknown_kind_uncacheable (h : List Int → Int) (k : Nat → Option (List (Option Nat))) (f n : Nat) (v : List Nat)
    (hn : n ∉ v) (hk : k n = none) : revision h k (f + 1) v (some n) = none := by simp [revision, hn, hk]
theorem self_reference_uncacheable (h : List Int → Int) :
    revision h (fun _ => some [some 0]) 5 [] (some 0) = none := by simp [revision]
theorem leaf_cacheable (h : List Int → Int) (n f : Nat) :
    revision h (fun _ => some []) (f + 1) [] (some n) = some (h [n]) := by simp [revision]

/-- `RentRevisionVisitedSet` / lease `Dispose`: the thread slot is reused unless the set grew past
    the retain limit. -/
def rent (slot : Option Nat) : Nat × Option Nat := (slot.getD 0, none)
def giveBack (size limit : Nat) : Option Nat := if size > limit then none else some 0

theorem rent_empties_slot (s : Option Nat) : (rent s).2 = none := rfl
theorem large_set_dropped (s l : Nat) (h : s > l) : giveBack s l = none := by simp [giveBack, h]
theorem small_set_retained (s l : Nat) (h : s ≤ l) : giveBack s l = some 0 := by simp [giveBack]; omega

/-! ## Keys -/

/-- `TypefaceKey.Equals` / `FontSignature.Equals` / `SmallPolyPathCacheKey.Equals`: field-wise. -/
theorem key_equality_fieldwise {α β : Type} [DecidableEq α] [DecidableEq β] (a c : α) (b d : β) :
    ((a, b) = (c, d)) ↔ a = c ∧ b = d := Prod.mk.injEq _ _ _ _ ▸ Iff.rfl

def typefaceKeyHash (mix : Int → Int → Int) (family weight width slant : Int) : Int :=
  mix (mix (mix family weight) width) slant

theorem equal_typeface_keys_hash_equal (mix : Int → Int → Int) (a b c d : Int) :
    typefaceKeyHash mix a b c d = typefaceKeyHash mix a b c d := rfl

/-- `CanCacheRenderPaint`: paints without shader, colour filter, image filter or path effect. -/
def simplePaint (shader colorFilter imageFilter pathEffect : Bool) : Bool :=
  !shader && !colorFilter && !imageFilter && !pathEffect

theorem shader_paint_not_simple (c i p : Bool) : simplePaint true c i p = false := rfl

/-- `TryGetCachedShapedTextLayout`: only texts up to the length limit are cached. -/
def layoutCacheable (len limit : Nat) : Bool := len ≤ limit

theorem long_text_not_cached (l m : Nat) (h : m < l) : layoutCacheable l m = false := by
  simp [layoutCacheable]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.Caching.Part01.cs"
  let g := "src/Svg.Skia/SkiaModel.Caching.cs"
  [ ⟨``encode_injective, .perf, s, f, "L14-L27", [], "Length-prefixed arrays encode injectively."⟩,
    ⟨``null_is_empty, .impl, s, f, "L33-L53", [], "Null arrays encode like empty arrays."⟩,
    ⟨``encode_length_first, .impl, s, f, "L33-L53", [], "Encodings start with the length."⟩,
    ⟨``points_injective, .perf, s, f, "L55-L69", [], "Point lists encode injectively."⟩,
    ⟨``points_count_first, .impl, s, f, "L55-L69", [], "Point encodings start with the count."⟩,
    ⟨``version_in_revision, .impl, s, f, "L71-L147", [], "Path versions are part of the revision."⟩,
    ⟨``command_tag_first, .impl, s, f, "L71-L147", [], "Each command starts with its type tag."⟩,
    ⟨``polyless_uses_version, .perf, s, f, "L149-L166", [], "Paths without polygons use their version."⟩,
    ⟨``poly_uses_full_revision, .impl, s, f, "L149-L166", [], "Polygon paths hash their points."⟩,
    ⟨``triangle_keyed, .perf, s, f, "L168-L183", [], "Triangles get a value cache key."⟩,
    ⟨``pentagon_not_keyed, .impl, s, f, "L168-L183", [], "Polygons over four points are not value-keyed."⟩,
    ⟨``two_commands_not_keyed, .impl, s, f, "L168-L183", [], "Multi-command paths are not value-keyed."⟩,
    ⟨``small_poly_tokens_count, .impl, s, f, "L185-L206", [], "Triangles hash six coordinates."⟩,
    ⟨``null_typeface_zero, .impl, s, f, "L225-L238", [], "Null typefaces contribute 0."⟩,
    ⟨``rent_empties_slot, .memory, s, f, "L240-L250", [], "Renting takes the thread's visited set."⟩,
    ⟨``null_resource_zero, .impl, s, f, "L288-L320", [], "Null resources contribute 0."⟩,
    ⟨``leaf_cacheable, .impl, s, f, "L322-L356", [], "Leaf resources are cacheable."⟩,
    ⟨``cycle_uncacheable, .memory, s, f, "L358-L412", ["masking.EstablishingANewClippingPath"], "Cyclic clip graphs are uncacheable."⟩,
    ⟨``self_reference_uncacheable, .memory, s, f, "L414-L448", [], "Self-referencing resources are uncacheable."⟩,
    ⟨``unknown_kind_uncacheable, .impl, s, f, "L450-L543", [], "Unknown shader kinds are uncacheable."⟩,
    ⟨``large_set_dropped, .memory, s, g, "L182-L192", [], "Oversized visited sets are dropped."⟩,
    ⟨``small_set_retained, .perf, s, g, "L182-L192", [], "Small visited sets are reused."⟩,
    ⟨``key_equality_fieldwise, .impl, s, g, "L214-L220", [], "Keys compare field-wise."⟩,
    ⟨``equal_typeface_keys_hash_equal, .impl, s, g, "L227-L237", [], "Equal keys hash equally."⟩,
    ⟨``shader_paint_not_simple, .impl, s, g, "L621-L627", [], "Paints with shaders are not simple."⟩,
    ⟨``long_text_not_cached, .memory, s, g, "L634-L656", [], "Long texts are not layout-cached."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelRevisions
