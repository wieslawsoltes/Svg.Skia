import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `TryResolveTextReferenceContent`,
  `TryAppendReferencedElementContent` (`tref`)

  SVG 1.1 §10.6: `tref` renders the character data of the referenced element, including the
  character data enclosed in additional markup.

  `TryResolveTextReferenceContent` resolves a same-document reference with
  `GetReference<SvgElement>`; `TryAppendReferencedElementContent` walks the content nodes in
  document order, appending every text node and recursing into child elements. It fails (the
  `tref` renders nothing) on an unknown/non-SVG element, a nested `tref`, or a reference cycle.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextReference

inductive Kind | svg | tref | foreign
  deriving DecidableEq, Repr

/-- Content nodes: character data or an element with children. -/
inductive Node | text (s : List Char) | elem (k : Kind) (children : List Node)

mutual
/-- `TryAppendReferencedElementContent` (cycles cannot occur in a finite tree). -/
def append : Node → Option (List Char)
  | .text s => some s
  | .elem .svg cs => appendAll cs
  | .elem _ _ => none
def appendAll : List Node → Option (List Char)
  | [] => some []
  | .elem .tref _ :: _ => none
  | n :: ns => do let a ← append n; let b ← appendAll ns; pure (a ++ b)
end

mutual
/-- All character data of a node, in document order. -/
def charData : Node → List Char
  | .text s => s
  | .elem _ cs => charDataAll cs
def charDataAll : List Node → List Char
  | [] => []
  | n :: ns => charData n ++ charDataAll ns
end

mutual
/-- Only SVG markup (no nested `tref`, no foreign element) below this node. -/
def plain : Node → Bool
  | .text _ => true
  | .elem .svg cs => plainAll cs
  | .elem _ _ => false
def plainAll : List Node → Bool
  | [] => true
  | n :: ns => plain n && plainAll ns
end

mutual
/-- `tref` uses all character data of the referenced element, including text inside nested
    markup, in document order. -/
theorem append_is_char_data : ∀ n : Node, plain n = true → append n = some (charData n)
  | .text s, _ => rfl
  | .elem .svg cs, h => by
    simp only [plain] at h
    simp only [append, charData]
    exact append_all_is_char_data cs h
  | .elem .tref _, h => by simp [plain] at h
  | .elem .foreign _, h => by simp [plain] at h
theorem append_all_is_char_data : ∀ ns : List Node, plainAll ns = true →
    appendAll ns = some (charDataAll ns)
  | [], _ => rfl
  | .text s :: ns, h => by
    simp only [plainAll, Bool.and_eq_true] at h
    simp [appendAll, append, charDataAll, charData, append_all_is_char_data ns h.2]
  | .elem .svg cs :: ns, h => by
    simp only [plainAll, Bool.and_eq_true] at h
    simp [appendAll, append_is_char_data _ h.1, append_all_is_char_data ns h.2, charDataAll]
  | .elem .tref _ :: _, h => by simp [plainAll, plain] at h
  | .elem .foreign _ :: _, h => by simp [plainAll, plain] at h
end

/-- Example: `<text id="t">ab<tspan>cd</tspan>e</text>` gives `abcde`. -/
theorem nested_markup_vector :
    append (.elem .svg [.text ['a', 'b'], .elem .svg [.text ['c', 'd']], .text ['e']]) =
      some ['a', 'b', 'c', 'd', 'e'] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``append_is_char_data, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part44.cs", "L69-L111", ["text.TRefElement#1", "element.tref"],
      "tref renders all character data of the referenced element, including nested markup."⟩,
    ⟨``nested_markup_vector, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part44.cs", "L69-L111", ["text.TRefElement#1"],
      "tref to <text>ab<tspan>cd</tspan>e</text> renders abcde."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextReference
