import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `ExpandRotateValues`, `RotationState.Consume`

  SVG 1.1 §10.5: if there are more characters than numbers in a `rotate` list (of the element or
  of the ancestor that supplies it), the last number is used for every extra character.

  * `ExpandRotateValues(values, n)`: character `i` gets `values[i]` while `i < values.Length`,
    and the last value read afterwards.
  * `RotationState` (an inherited `rotate` list): `Consume(count)` hands out the next `count`
    values, keeping the last value once the list is exhausted, so descendants without their own
    `rotate` continue the ancestor's list.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextRotate

/-- Value at index `i` of the expanded list: `values[i]`, else the last value. -/
def valueAt (v0 : Rat) (vs : List Rat) (i : Nat) : Rat :=
  if h : i < vs.length then vs[i] else (vs.getLast?.getD v0)

/-- `ExpandRotateValues` (`values[0] = v0`, `vs` = the whole list). -/
def expand (v0 : Rat) (vs : List Rat) (n : Nat) : List Rat :=
  (List.range n).map (valueAt v0 vs)

/-- Extra characters get the last rotation value of the element's own list. -/
theorem extra_characters_use_last (v : Rat) (vs : List Rat) (n i : Nat)
    (hi : (v :: vs).length ≤ i) (hn : i < n) :
    (expand v (v :: vs) n)[i]? = some ((v :: vs).getLast (by simp)) := by
  have hne : ¬ i < (v :: vs).length := by omega
  have h1 : (expand v (v :: vs) n)[i]? = some (valueAt v (v :: vs) i) := by simp [expand, hn]
  rw [h1, valueAt, dite_eq_right_iff.mpr (fun h => absurd h hne), List.getLast?_eq_some_getLast (by simp)]
  rfl

/-- Characters covered by the list get their own value. -/
theorem covered_characters_use_own (v : Rat) (vs : List Rat) (n i : Nat)
    (hi : i < (v :: vs).length) (hn : i < n) :
    (expand v (v :: vs) n)[i]? = some ((v :: vs)[i]) := by
  have h1 : (expand v (v :: vs) n)[i]? = some (valueAt v (v :: vs) i) := by simp [expand, hn]
  have hlt : i < vs.length + 1 := by simpa using hi
  rw [h1, valueAt]; simp [hlt]

/-- `RotationState`: values, next index and current value. `Consume` from index `k`. -/
def consume (v0 : Rat) (vs : List Rat) (k count : Nat) : List Rat :=
  (List.range count).map (fun j => valueAt v0 vs (k + j))

/-- Consuming an inherited list in pieces (one per descendant) gives exactly the expanded list:
    descendants continue the ancestor's values and, past its end, repeat its last value. -/
theorem consume_split (v0 : Rat) (vs : List Rat) (k a b : Nat) :
    consume v0 vs k a ++ consume v0 vs (k + a) b = consume v0 vs k (a + b) := by
  simp only [consume, List.range_add, List.map_append, List.map_map]
  congr 1
  apply List.map_congr_left
  intro j _
  simp [Nat.add_assoc]

theorem consume_from_start (v0 : Rat) (vs : List Rat) (n : Nat) :
    consume v0 vs 0 n = expand v0 vs n := by
  simp [consume, expand]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``extra_characters_use_last, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part14.cs", "L105-L121",
      ["text.TSpanElement#1", "text.TSpanElement#5", "attribute.rotate"],
      "Characters beyond the rotate list use its last value."⟩,
    ⟨``covered_characters_use_own, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part14.cs", "L105-L121", ["attribute.rotate"],
      "Characters covered by the rotate list use their own value."⟩,
    ⟨``consume_split, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part02.cs", "L177-L211", ["text.TSpanElement#2"],
      "Descendants continue an ancestor's rotate list and repeat its last value past the end."⟩,
    ⟨``consume_from_start, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part02.cs", "L177-L211", ["text.TSpanElement#2"],
      "RotationState.Consume from the start equals ExpandRotateValues."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextRotate
