import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs — path segment lookup and `textPath` references

  `FindNextUsablePathSegmentIndex` (skip samples that start a subpath),
  `BinarySearchPathSegmentIndex` (lower bound on the cumulative sample distance),
  `ResolvePathSegmentIndex` (preferred segment first), `ResolveTextPathStartOffset`
  (SVG 1.1 §10.13.2: a percentage `startOffset` is a fraction of the path length),
  `TryGetSameDocumentFragmentReferenceId` (a trimmed `#id` without `%` or white space), its
  `Uri` overload, `TryResolveSameDocumentFragmentReference`,
  `TryResolveSameDocumentTextPathReference` and `ResolveTextPathGeometryReference`. The id
  lookup is an opaque function.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSegments

/-- `FindNextUsablePathSegmentIndex` over the `StartsSubpath` flags. -/
def nextUsable (starts : List Bool) (start : Nat) : Int :=
  match ((List.range starts.length).filter (fun i => max 1 start ≤ i)).find? (fun i => starts.getD i true = false) with
  | some i => i
  | none => (starts.length : Int) - 1

theorem next_usable_spec (starts : List Bool) (st : Nat) (i : Nat) (h : nextUsable starts st = i) (hlt : i + 1 < starts.length) :
    1 ≤ i ∧ starts.getD i true = false := by
  unfold nextUsable at h
  split at h
  · rename_i j hj
    have hji : j = i := by omega
    subst hji
    have := List.find?_some hj
    have hm := List.mem_of_find?_eq_some hj
    simp only [List.mem_filter, List.mem_range, decide_eq_true_eq] at hm
    simp only [decide_eq_true_eq] at this
    exact ⟨by omega, this⟩
  · omega

theorem next_usable_vectors : nextUsable [true, true, false, true, false] 0 = 2 ∧
    nextUsable [true, false, true] 2 = 2 ∧ nextUsable [false, true, true] 1 = 2 := by decide

/-- The search loop of `BinarySearchPathSegmentIndex` (`low < high`). -/
def lowerBound (dist : List Rat) (d : Rat) : Nat → Nat → Nat → Nat
  | 0, low, _ => low
  | fuel + 1, low, high =>
    if low < high then
      let mid := low + (high - low) / 2
      if dist.getD mid 0 < d then lowerBound dist d fuel (mid + 1) high else lowerBound dist d fuel low mid
    else low

theorem lower_bound_le (dist : List Rat) (d : Rat) : ∀ fuel low high, low ≤ high → lowerBound dist d fuel low high ≤ high := by
  intro fuel
  induction fuel with
  | zero => intro low high h; exact h
  | succ n ih =>
    intro low high h
    simp only [lowerBound]
    split
    · split
      · exact ih _ _ (by omega)
      · have := ih low (low + (high - low) / 2) (by omega); omega
    · exact h

/-- `BinarySearchPathSegmentIndex`. -/
def binarySearch (dist : List Rat) (starts : List Bool) (d : Rat) (low high : Nat) : Int :=
  if low > high then (dist.length : Int) - 1 else nextUsable starts (lowerBound dist d dist.length low high)

theorem binary_search_vectors :
    binarySearch [0, 10, 20, 30] [true, false, false, false] 15 1 3 = 2 ∧
    binarySearch [0, 10, 20, 30] [true, false, false, false] 30 1 3 = 3 ∧
    binarySearch [0, 10, 20, 30] [true, false, false, false] 5 1 3 = 1 := by decide

/-- `ResolvePathSegmentIndex`: the preferred segment when it contains the distance. -/
def resolveSegment (dist : List Rat) (starts : List Bool) (d : Rat) (pref : Nat) : Int :=
  let p := nextUsable starts (if pref < 1 then 1 else pref)
  if p < dist.length ∧ 1 ≤ p then
    if dist.getD (p.toNat - 1) 0 ≤ d ∧ d ≤ dist.getD p.toNat 0 then p
    else if dist.getD p.toNat 0 < d then binarySearch dist starts d (p.toNat + 1) (dist.length - 1)
    else binarySearch dist starts d 1 (dist.length - 1)
  else binarySearch dist starts d 1 (dist.length - 1)

theorem resolve_segment_vectors :
    resolveSegment [0, 10, 20, 30] [true, false, false, false] 15 2 = 2 ∧
    resolveSegment [0, 10, 20, 30] [true, false, false, false] 25 1 = 3 ∧
    resolveSegment [0, 10, 20, 30] [true, false, false, false] 5 3 = 1 := by decide

/-- `ResolveTextPathStartOffset`. -/
inductive StartOffset | none | empty | percent (v : Rat) | length (device : Rat)
  deriving DecidableEq, Repr

def startOffset (o : StartOffset) (pathLength estimated : Rat) : Rat :=
  match o with
  | .none | .empty => 0
  | .percent v => (if 0 < pathLength then pathLength else estimated) * (v / 100)
  | .length d => d

/-- `startOffset="50%"` is the midpoint of the path; `0%` is its start, `100%` its end. -/
theorem start_offset_percent (L e : Rat) (h : 0 < L) :
    startOffset (.percent 50) L e = L / 2 ∧ startOffset (.percent 0) L e = 0 ∧ startOffset (.percent 100) L e = L := by
  simp only [startOffset, h, ite_true]; refine ⟨?_, ?_, ?_⟩ <;> grind

theorem start_offset_unset (L e : Rat) : startOffset .none L e = 0 ∧ startOffset .empty L e = 0 := ⟨rfl, rfl⟩

/-- `TryGetSameDocumentFragmentReferenceId` (string overload). -/
def trimWs (s : List Char) : List Char := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

def fragmentOf : List Char → Option (List Char)
  | '#' :: id@(_ :: _) => if id.any (fun c => c = '%' || c.isWhitespace) then none else some id
  | _ => none

def fragmentId (href : List Char) : Option (List Char) := fragmentOf (trimWs href)

theorem fragment_id_clean (h : List Char) (id : List Char) (e : fragmentId h = some id) :
    id ≠ [] ∧ ∀ c ∈ id, c ≠ '%' ∧ c.isWhitespace = false := by
  unfold fragmentId at e
  generalize trimWs h = t at e
  unfold fragmentOf at e
  split at e
  · rename_i id' _
    split at e
    · simp at e
    · rename_i hn
      simp only [Option.some.injEq] at e; subst e
      simp only [List.any_eq_true, Bool.or_eq_true, decide_eq_true_eq, not_exists, not_and] at hn
      refine ⟨by simp, fun c hc => ⟨fun hp => hn c hc (Or.inl hp), ?_⟩⟩
      cases hw : c.isWhitespace
      · rfl
      · exact absurd (Or.inr hw) (hn c hc)
  · simp at e

theorem fragment_id_vectors : fragmentId " #arc ".toList = some "arc".toList ∧ fragmentId "#".toList = none ∧
    fragmentId "#a%20b".toList = none ∧ fragmentId "file.svg#a".toList = none := by decide

/-- `Uri` overload: absolute or empty URIs are never same-document fragments. -/
def uriFragmentId (absolute : Bool) (original : List Char) : Option (List Char) :=
  if absolute || original.isEmpty then none else fragmentId original

theorem uri_fragment_absolute (o : List Char) : uriFragmentId true o = none := by simp [uriFragmentId]

/-- `TryResolveSameDocumentFragmentReference` / `TryResolveSameDocumentTextPathReference` /
    `ResolveTextPathGeometryReference`: the href string first, then the parsed `Uri`, then the
    generic reference resolution. -/
def resolveRef {E : Type} (lookup : List Char → Option E) (hrefString : Option (List Char))
    (uri : Option (Bool × List Char)) (generic : Option E) : Option E :=
  match hrefString with
  | some h => match fragmentId h with | some id => lookup id | none => generic
  | none => match uri with
    | some (abs, o) => match uriFragmentId abs o with | some id => lookup id | none => generic
    | none => generic

theorem resolve_ref_same_document {E : Type} (lookup : List Char → Option E) (u : Option (Bool × List Char))
    (g : Option E) : resolveRef lookup (some "#p".toList) u g = lookup "p".toList := by
  simp [resolveRef, fragmentId, trimWs, fragmentOf]

theorem resolve_ref_external {E : Type} (lookup : List Char → Option E) (g : Option E) :
    resolveRef lookup none (some (true, "http://x/a.svg#p".toList)) g = g := by
  simp [resolveRef, uriFragmentId]

/-- `ResolveTextPathGeometryReference` keeps the resolved element only when it is a `path`
    (SVG 1.1 10.13 and Chrome): any other target is an error and the text path renders nothing. -/
def textPathTarget {E : Type} (isPath : E → Bool) (resolved : Option E) : Option E :=
  resolved.filter isPath

theorem non_path_target_rejected {E : Type} (isPath : E → Bool) (e : E) (h : isPath e = false) :
    textPathTarget isPath (some e) = none := by simp [textPathTarget, Option.filter, h]

theorem path_target_kept {E : Type} (isPath : E → Bool) (e : E) (h : isPath e = true) :
    textPathTarget isPath (some e) = some e := by simp [textPathTarget, Option.filter, h]

theorem missing_target_none {E : Type} (isPath : E → Bool) : textPathTarget isPath none = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs"
  let tp := ["text.TextPathElement"]
  [ ⟨``non_path_target_rejected, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs", "L487-L496",
      ["text.TextPathElement#6", "linking.processingIRI#20"], "A textPath whose target is not a path renders nothing (SVG 1.1 and Chrome)."⟩,
    ⟨``path_target_kept, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs", "L487-L496",
      ["text.TextPathElement#6", "linking.processingIRI#20"], "A path target is used."⟩,
    ⟨``missing_target_none, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part33.cs", "L487-L496",
      ["text.TextPathElement#6"], "A missing target renders nothing."⟩,
    ⟨``resolve_segment_vectors, .impl, s, f, "L356-L376", tp, "ResolvePathSegmentIndex prefers the cached segment."⟩,
    ⟨``binary_search_vectors, .impl, s, f, "L378-L399", tp, "BinarySearchPathSegmentIndex finds the segment containing a distance."⟩,
    ⟨``lower_bound_le, .impl, s, f, "L378-L399", tp, "The binary search stays within its high bound."⟩,
    ⟨``next_usable_spec, .impl, s, f, "L401-L412", tp, "FindNextUsablePathSegmentIndex skips subpath starts."⟩,
    ⟨``start_offset_percent, .impl, s, f, "L414-L431", ["attribute.startOffset"], "Percentage startOffset is a fraction of the path length."⟩,
    ⟨``start_offset_unset, .impl, s, f, "L414-L431", ["attribute.startOffset"], "A missing startOffset is 0."⟩,
    ⟨``resolve_ref_external, .impl, s, f, "L487-L496", ["attribute.xlink:href"], "External text-path references use the generic resolution."⟩,
    ⟨``resolve_ref_same_document, .impl, s, f, "L498-L515", ["attribute.xlink:href"], "Same-document #id references resolve by id."⟩,
    ⟨``next_usable_vectors, .impl, s, f, "L401-L412", tp, "Usable segment vectors."⟩,
    ⟨``uri_fragment_absolute, .impl, s, f, "L529-L538", ["attribute.xlink:href"], "Absolute URIs are not same-document fragments."⟩,
    ⟨``fragment_id_clean, .impl, s, f, "L540-L577", ["attribute.xlink:href"], "Fragment ids are non-empty without % or white space."⟩,
    ⟨``fragment_id_vectors, .impl, s, f, "L517-L527", ["attribute.xlink:href"], "Same-document fragment references need #id."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathSegments
