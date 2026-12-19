import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgElementAddressKeyCache.cs — quantified laws

  The cached child-index texts are transparent: looking a child index up in the table gives the
  same text as formatting it directly, for every index and every table size.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgElementAddressKeyCacheDepth

/-- `CreateCachedChildIndexTexts`: the fill loop `values[i] = i.ToString()` for `i < n`. -/
def fill (toText : Nat → String) (n : Nat) : Nat → List String → List String
  | 0, acc => acc
  | k + 1, acc => fill toText n k (acc ++ [toText (n - (k + 1))])

def createCached (toText : Nat → String) (n : Nat) : List String := fill toText n n []

theorem fill_eq (toText : Nat → String) (n k : Nat) (acc : List String) (hk : k ≤ n) :
    fill toText n k acc = acc ++ (List.range' (n - k) k).map toText := by
  induction k generalizing acc with
  | zero => simp [fill]
  | succ k ih =>
    rw [fill, ih _ (by omega), List.append_assoc]
    congr 1
    have e : n - k = n - (k + 1) + 1 := by omega
    rw [e, List.range'_succ]
    simp

/-- The cache has exactly `n` entries and entry `i` is the invariant text of `i`. -/
theorem create_cached_entries (toText : Nat → String) (n i : Nat) (hi : i < n) :
    (createCached toText n).length = n ∧ (createCached toText n)[i]? = some (toText i) := by
  unfold createCached
  rw [fill_eq _ _ _ _ (Nat.le_refl n)]
  simp [hi]

/-- `GetChildIndexText`: the `(uint)` comparison sends negative and large indexes to `ToString`. -/
def childIndexText (toText : Int → String) (n : Nat) (i : Int) : String :=
  if 0 ≤ i ∧ i < n then ((List.range n).map (fun k : Nat => toText (k : Int))).getD i.toNat "" else toText i

/-- Using the table never changes the text: every index (negative, cached or beyond the table)
    yields exactly its invariant formatting. -/
theorem child_index_text_transparent (toText : Int → String) (n : Nat) (i : Int) :
    childIndexText toText n i = toText i := by
  unfold childIndexText
  split
  · rename_i h
    have hn : i.toNat < n := by omega
    rw [List.getD_eq_getElem?_getD, List.getElem?_map, List.getElem?_range hn]
    simp only [Option.map_some, Option.getD_some]
    congr 1
    omega
  · rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgElementAddressKeyCache"
  let f := "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs"
  [ ⟨``child_index_text_transparent, .impl, s, f, "L146-L151", [], "Cached child-index text equals direct formatting for every index."⟩,
    ⟨``create_cached_entries, .impl, s, f, "L153-L162", [], "The child-index text cache has n entries, entry i being the text of i."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgElementAddressKeyCacheDepth
