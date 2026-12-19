import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part19.cs — quantified laws

  Single inline-size `textPath` detection, nested `textPath` search, plain-text line direction
  and the visual-run cursor.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart19Depth

/-- Text content nodes: `ok` is `CanRenderTextSubtree`, `explicit` is explicit positioning, and
    `text blank` a character-data node. -/
inductive CNode
  | textPath (ok : Bool) (ch : List CNode)
  | anchor (ok : Bool) (ch : List CNode)
  | tspan (ok explicit : Bool) (ch : List CNode)
  | text (blank : Bool)
  | otherBase (ch : List CNode)

mutual
/-- `TryGetSingleInlineSizeTextPathChild(contentNodes, ref textPath)`: `some n` on success with
    `n` text paths found so far, `none` on rejection. -/
def singleList (acc : Nat) : List CNode → Option Nat
  | [] => some acc
  | n :: rest =>
    match singleNode acc n with
    | some a => singleList a rest
    | none => none
def singleNode (acc : Nat) : CNode → Option Nat
  | .textPath ok _ => if !ok || acc ≥ 1 then none else some (acc + 1)
  | .anchor ok ch => if !ok then none else singleList acc ch
  | .tspan ok ex ch => if !ok || ex then none else singleList acc ch
  | .text blank => if blank then some acc else none
  | .otherBase _ => none
end

mutual
theorem single_list_bound : (acc : Nat) → (ns : List CNode) → ∀ n, acc ≤ 1 → singleList acc ns = some n → acc ≤ n ∧ n ≤ 1
  | acc, [], n, ha, h => by simp [singleList] at h; omega
  | acc, x :: rest, n, ha, h => by
    simp only [singleList] at h
    split at h
    · rename_i a ha'
      have h1 := single_node_bound acc x a ha ha'
      have h2 := single_list_bound a rest n h1.2 h
      omega
    · simp at h
theorem single_node_bound : (acc : Nat) → (x : CNode) → ∀ n, acc ≤ 1 → singleNode acc x = some n → acc ≤ n ∧ n ≤ 1
  | acc, .textPath ok _, n, ha, h => by
    simp only [singleNode] at h
    split at h
    · simp at h
    · rename_i hc; simp only [Option.some.injEq] at h; simp at hc; omega
  | acc, .anchor ok ch, n, ha, h => by
    simp only [singleNode] at h
    split at h
    · simp at h
    · exact single_list_bound acc ch n ha h
  | acc, .tspan ok ex ch, n, ha, h => by
    simp only [singleNode] at h
    split at h
    · simp at h
    · exact single_list_bound acc ch n ha h
  | acc, .text blank, n, ha, h => by
    simp only [singleNode] at h
    split at h
    · simp only [Option.some.injEq] at h; omega
    · simp at h
  | acc, .otherBase _, n, ha, h => by simp [singleNode] at h
end

/-- The content scan never accepts more than one `textPath` and never forgets one it found. -/
theorem single_text_path_scan_bound (ns : List CNode) (acc n : Nat) (ha : acc ≤ 1)
    (h : singleList acc ns = some n) : acc ≤ n ∧ n ≤ 1 := single_list_bound acc ns n ha h

/-- `TryGetSingleInlineSizeTextPathChild(svgTextBase, out textPath)`: succeeds exactly when the
    scan accepts the content and found a text path, which is then the only one. -/
def singleTextPath (ns : List CNode) : Bool := singleList 0 ns == some 1

theorem single_text_path_exactly_one (ns : List CNode) :
    singleTextPath ns = true ↔ singleList 0 ns = some 1 := by
  simp [singleTextPath]

mutual
/-- `HasNestedTextPathContent`. -/
def hasNested : List CNode → Bool
  | [] => false
  | n :: rest => hasNestedNode n || hasNested rest
def hasNestedNode : CNode → Bool
  | .textPath _ _ => true
  | .anchor _ ch => hasNested ch
  | .tspan _ _ ch => hasNested ch
  | .text _ => false
  | .otherBase ch => hasNested ch
end

mutual
/-- Text paths reachable through text-content elements. -/
def tpCount : List CNode → Nat
  | [] => 0
  | n :: rest => tpCountNode n + tpCount rest
def tpCountNode : CNode → Nat
  | .textPath _ _ => 1
  | .anchor _ ch => tpCount ch
  | .tspan _ _ ch => tpCount ch
  | .text _ => 0
  | .otherBase ch => tpCount ch
end

mutual
theorem has_nested_iff : (ns : List CNode) → (hasNested ns = true ↔ 0 < tpCount ns)
  | [] => by simp [hasNested, tpCount]
  | n :: rest => by
    have h1 := has_nested_node_iff n
    have h2 := has_nested_iff rest
    simp only [hasNested, tpCount, Bool.or_eq_true, h1, h2]; omega
theorem has_nested_node_iff : (n : CNode) → (hasNestedNode n = true ↔ 0 < tpCountNode n)
  | .textPath _ _ => by simp [hasNestedNode, tpCountNode]
  | .anchor _ ch => by simp only [hasNestedNode, tpCountNode]; exact has_nested_iff ch
  | .tspan _ _ ch => by simp only [hasNestedNode, tpCountNode]; exact has_nested_iff ch
  | .text _ => by simp [hasNestedNode, tpCountNode]
  | .otherBase ch => by simp only [hasNestedNode, tpCountNode]; exact has_nested_iff ch
end

/-- First non-neutral strong direction (`-1` RTL, `1` LTR, `0` neutral). -/
def firstStrong : List Int → Option Int
  | [] => none
  | d :: ds => if d ≠ 0 then some d else firstStrong ds

/-- The nested run/codepoint loop of `ShouldPlacePlainTextInlineSizeLineRightToLeft`. -/
def runsLoop : List (List Int) → Option Int
  | [] => none
  | r :: rs => match firstStrong r with
    | some d => some d
    | none => runsLoop rs

def placeRightToLeft (vertical plainText : Bool) (runs : List (List Int)) : Bool :=
  if vertical || !plainText then false else
  match runsLoop runs with
  | some d => decide (d < 0)
  | none => false

theorem first_strong_append (a b : List Int) :
    firstStrong (a ++ b) = match firstStrong a with | some d => some d | none => firstStrong b := by
  induction a with
  | nil => rfl
  | cons x xs ih => by_cases h : x ≠ 0 <;> simp [firstStrong, h, ih]

/-- Scanning run by run equals scanning the whole line, and lines are placed right-to-left
    exactly for horizontal `plaintext` lines whose first strong character is RTL. -/
theorem place_right_to_left_first_strong (vertical plainText : Bool) (runs : List (List Int)) :
    runsLoop runs = firstStrong runs.flatten ∧
    (placeRightToLeft vertical plainText runs = true ↔
      vertical = false ∧ plainText = true ∧ ∃ d, firstStrong runs.flatten = some d ∧ d < 0) := by
  have h : runsLoop runs = firstStrong runs.flatten := by
    induction runs with
    | nil => rfl
    | cons r rs ih => simp only [runsLoop, List.flatten_cons, first_strong_append, ih]
  refine ⟨h, ?_⟩
  unfold placeRightToLeft
  rw [h]
  cases vertical <;> cases plainText <;> simp
  cases firstStrong runs.flatten <;> simp

/-- `GetInlineSizeVisualRunCursorX`. -/
def visualRunCursorX (rtl : Bool) (startX : Int) (advances : List Int) : Int :=
  if rtl then startX + advances.sum else startX

theorem visual_run_cursor_x_cases (rtl : Bool) (startX : Int) (advances : List Int) :
    visualRunCursorX rtl startX advances - startX = (if rtl then advances.sum else 0) := by
  cases rtl <;> simp [visualRunCursorX] <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part19"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part19.cs"
  [ ⟨``single_text_path_exactly_one, .impl, s, f, "L103-L107", [], "Inline-size text-path detection succeeds only when the scan finds exactly one text path."⟩,
    ⟨``single_text_path_scan_bound, .impl, s, f, "L109-L159", [], "The inline-size content scan never accepts a second text path."⟩,
    ⟨``has_nested_iff, .impl, s, f, "L177-L191", [], "Nested text-path content exists exactly when a text path is reachable through text elements."⟩,
    ⟨``place_right_to_left_first_strong, .impl, s, f, "L411-L442", [], "Plain-text inline-size lines run RTL exactly when their first strong character is RTL."⟩,
    ⟨``visual_run_cursor_x_cases, .impl, s, f, "L444-L449", [], "RTL visual runs start at the line end; LTR runs at the line start."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart19Depth
