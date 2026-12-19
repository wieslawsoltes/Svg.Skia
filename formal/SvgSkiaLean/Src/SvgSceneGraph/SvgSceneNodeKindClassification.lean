import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneNodeKind.cs — `FromElement` classification.

  The C# `switch` tests element types in order; `SvgTextBase` covers text, tspan, textPath and
  tref, and the six basic shapes share `Shape`. Everything else is `Unknown`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeKindClassification

inductive Element
  | fragment | group | anchor | use | switch | image | text | tspan | textPath | tref | marker | path
  | circle | ellipse | rect | line | polyline | polygon | mask | other
  deriving DecidableEq, Repr

inductive Kind
  | fragment | group | anchor | use | switch | image | text | marker | path | shape | mask | unknown
  deriving DecidableEq, Repr

def fromElement : Element → Kind
  | .fragment => .fragment | .group => .group | .anchor => .anchor | .use => .use
  | .switch => .switch | .image => .image
  | .text | .tspan | .textPath | .tref => .text
  | .marker => .marker | .path => .path
  | .circle | .ellipse | .rect | .line | .polyline | .polygon => .shape
  | .mask => .mask | .other => .unknown

def isBasicShape : Element → Bool
  | .circle | .ellipse | .rect | .line | .polyline | .polygon => true
  | _ => false

theorem basic_shapes_are_shape_kind (e : Element) : isBasicShape e = true ↔ fromElement e = .shape := by
  cases e <;> decide

def isTextContent : Element → Bool
  | .text | .tspan | .textPath | .tref => true
  | _ => false

theorem text_content_is_text_kind (e : Element) : isTextContent e = true ↔ fromElement e = .text := by
  cases e <;> decide

theorem only_other_is_unknown (e : Element) : fromElement e = .unknown ↔ e = .other := by
  cases e <;> decide

/-- Structural containers keep their own kind (they are never merged with shapes or text). -/
theorem containers_distinct :
    [Element.fragment, .group, .anchor, .use, .switch].map fromElement = [.fragment, .group, .anchor, .use, .switch] :=
  rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneNodeKind"
  let f := "src/Svg.SceneGraph/SvgSceneNodeKind.cs"
  [
    ⟨``basic_shapes_are_shape_kind, .impl, s, f, "L24-L41", ["shapes.Chapter"],
      "Exactly the six basic shapes classify as Shape."⟩,
    ⟨``text_content_is_text_kind, .impl, s, f, "L24-L41", ["text.TextLayout"],
      "Exactly the text content elements classify as Text."⟩,
    ⟨``only_other_is_unknown, .impl, s, f, "L24-L41", [],
      "Only unsupported elements classify as Unknown."⟩,
    ⟨``containers_distinct, .impl, s, f, "L24-L41", ["struct.Groups"],
      "Structural containers keep their own scene kinds."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeKindClassification
