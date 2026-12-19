import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.SceneGraph.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgSceneGraphDepth

/-- `TryGetRetainedSceneNode(element)`: null elements are rejected; elements without an address
    are looked up under the empty key. -/
def lookupKey (element : Option (Option String)) : Except Unit String :=
  match element with
  | none => .error ()
  | some addr => .ok (addr.getD "")

theorem lookup_key_spec (e : Option (Option String)) (k : String) :
    lookupKey e = .ok k ↔ ∃ a, e = some a ∧ a.getD "" = k := by
  cases e <;> simp [lookupKey]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``lookup_key_spec, .impl, "Svg.Skia/SKSvg.SceneGraph", "src/Svg.Skia/SKSvg.SceneGraph.cs", "L101-L109", [],
      "Retained node lookup rejects null and keys by the element address (empty when none)."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgSceneGraphDepth
