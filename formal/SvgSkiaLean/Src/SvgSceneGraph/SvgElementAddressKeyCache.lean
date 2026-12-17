import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgElementAddressKeyCache.cs — element address keys `i/j/k`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgElementAddressKeyCache

/-- `CreateChildAddressKey(parent, i)` = `parent + "/" + i` (or `i` at the root). -/
def childKey (parent : Option (List Char)) (idx : List Char) : List Char :=
  match parent with
  | none => idx
  | some p => p ++ ['/'] ++ idx

/-- Index texts are decimal digits (never contain `/`): checked for every cached index text. -/
def digits (n : Nat) : List Char := (toString n).toList

theorem cached_index_texts_no_slash : (List.range 64).all (fun n => !(digits n).contains '/') = true := by decide

/-- Cached index texts are pairwise distinct. -/
theorem cached_index_texts_distinct : ((List.range 64).map digits).Nodup := by decide

/-- Depth is recoverable from the key: one `/` per nesting level below the root. -/
theorem key_depth (p idx : List Char) (h : idx.count '/' = 0) :
    (childKey (some p) idx).count '/' = p.count '/' + 1 := by
  simp only [childKey, List.count_append, h]; simp

/-- Siblings with distinct index texts get distinct keys (keys extend the parent key injectively). -/
theorem sibling_keys_distinct (p a b : List Char) (h : a ≠ b) :
    childKey (some p) a ≠ childKey (some p) b := by
  intro heq; simp only [childKey, List.append_cancel_left_eq] at heq; exact h heq

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgElementAddressKeyCache"
  [
    ⟨``cached_index_texts_no_slash, .impl, s, "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L146-L162", [],
      "Cached child index texts never contain the separator."⟩,
    ⟨``cached_index_texts_distinct, .impl, s, "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L146-L162", [],
      "Cached child index texts are pairwise distinct."⟩,
    ⟨``key_depth, .impl, s, "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L138-L144", ["struct.Introduction"],
      "Address-key separator count equals nesting depth."⟩,
    ⟨``sibling_keys_distinct, .impl, s, "src/Svg.SceneGraph/SvgElementAddressKeyCache.cs", "L79-L144", [],
      "Sibling elements receive distinct address keys."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgElementAddressKeyCache
