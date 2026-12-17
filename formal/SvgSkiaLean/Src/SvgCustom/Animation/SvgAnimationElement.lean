import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Animation/*.cs — SMIL animation element DOM.
-/

namespace SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationElement

/-- `SvgSemicolonNumberCollectionConverter`: `keyTimes="0;0.5;1"` splits on `;`. -/
def splitSemicolons (s : List Char) : List (List Char) :=
  s.splitOn ';'

theorem key_times_split : splitSemicolons "0;0.5;1".toList = ["0".toList, "0.5".toList, "1".toList] := by decide

/-- SMIL `fill` (freeze/remove) is a timing attribute, not the paint `fill`: serialization writes it
    as a plain XML attribute. Modelled as disjoint attribute namespaces. -/
inductive FillKind | timing | paint
  deriving DecidableEq

def fillKind (isAnimationElement : Bool) : FillKind := if isAnimationElement then .timing else .paint

theorem animation_fill_is_timing : fillKind true = .timing ∧ fillKind false = .paint := ⟨rfl, rfl⟩

/-- `SvgDocument.DeepCopy` copies document settings into a fresh record: equal fields, and updating
    the copy leaves the source unchanged. -/
structure DocSettings where
  ppi : Nat
  baseUri : String
  deriving DecidableEq

theorem deep_copy_preserves (d : DocSettings) (p : Nat) :
    ({ d with } : DocSettings) = d ∧ ({ d with ppi := p }).baseUri = d.baseUri := ⟨rfl, rfl⟩

/-- Animation runtime values override base values only while active or frozen. -/
def animated (base : Nat) (active : Bool) (v : Nat) : Nat := if active then v else base

theorem inactive_shows_base (b v : Nat) : animated b false v = b := rfl
theorem active_shows_animated (b v : Nat) : animated b true v = v := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgAnimationElement"
  [
    ⟨``key_times_split, .impl, s, "src/Svg.Custom/Animation/SvgSemicolonNumberCollectionConverter.cs", "L1-L70", ["animate.KeyTimesAttribute", "attribute.keyTimes"],
      "keyTimes/keySplines lists split on semicolons."⟩,
    ⟨``animation_fill_is_timing, .impl, s, "src/Svg.Custom/Animation/SvgAnimationElement.Serialization.cs", "L1-L48", ["animate.FillAttribute"],
      "SMIL fill is serialized as a timing attribute, not paint."⟩,
    ⟨``deep_copy_preserves, .impl, s, "src/Svg.Custom/Animation/SvgDocument.Animation.cs", "L1-L93", [],
      "Document deep copies preserve document-level settings."⟩,
    ⟨``inactive_shows_base, .impl, s, "src/Svg.Custom/Animation/SvgElement.AnimationRuntime.cs", "L1-L221", ["animate.AnimationSandwichModel"],
      "Inactive animations show the base value."⟩,
    ⟨``active_shows_animated, .impl, s, "src/Svg.Custom/Animation/SvgAnimationElement.cs", "L1-L417", ["animate.AnimationSandwichModel", "element.animate", "element.set"],
      "Active animations override the base value."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationElement
