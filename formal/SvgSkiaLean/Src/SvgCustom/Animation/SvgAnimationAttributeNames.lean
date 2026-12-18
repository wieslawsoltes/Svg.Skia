import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Animation/SvgElement.AnimationRuntime.cs — `NormalizeAnimationAttributeName`,
  `TrySetAnimationValue`

  SVG 1.1 §19.2.5: the implementation matches `attributeName` to an attribute of the target
  element.

  `NormalizeAnimationAttributeName` strips a known `xlink:`/`xml:` prefix (or a prefix declared in
  scope) into a namespace and local name; `TrySetAnimationValue` then sets the target's property
  of that local name (`SetValue`), falling back to `SetPropertyValue` and finally to a custom
  attribute of that name.
-/

namespace SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationAttributeNames

inductive Ns | none | xlink | xml
  deriving DecidableEq, Repr

/-- `NormalizeAnimationAttributeName` for a name split at its first colon. -/
def normalize : Option String → String → Ns × String
  | some "xlink", ln => (.xlink, ln)
  | some "xml", ln => (.xml, ln)
  | none, name => (.none, name)
  | some p, ln => (.none, p ++ ":" ++ ln)

/-- An unprefixed `attributeName` addresses the target attribute of exactly that name. -/
theorem unprefixed_name_matched (name : String) : normalize none name = (.none, name) := rfl

/-- `xlink:href` addresses `href` in the XLink namespace. -/
theorem xlink_href_matched : normalize (some "xlink") "href" = (.xlink, "href") := rfl

/-- `TrySetAnimationValue`: the value lands on the first slot that accepts the name. -/
def setTarget (setValue setProperty : String → Bool) (name : String) : Nat :=
  if setValue name then 0 else if setProperty name then 1 else 2

theorem known_attribute_set_directly (setValue setProperty : String → Bool) (name : String)
    (h : setValue name = true) : setTarget setValue setProperty name = 0 := by
  simp [setTarget, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElement.AnimationRuntime"
  let file := "src/Svg.Custom/Animation/SvgElement.AnimationRuntime.cs"
  [ ⟨``unprefixed_name_matched, .impl, s, file, "L134-L180",
      ["animate.TargetAttributes#3", "attribute.attributeName"],
      "An unprefixed attributeName addresses the target attribute of that name."⟩,
    ⟨``xlink_href_matched, .impl, s, file, "L134-L180", ["animate.TargetAttributes#3"],
      "xlink:href addresses href in the XLink namespace."⟩,
    ⟨``known_attribute_set_directly, .impl, s, file, "L45-L91", ["animate.TargetAttributes#3"],
      "The animated value is written to the target attribute of the matched name."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationAttributeNames
