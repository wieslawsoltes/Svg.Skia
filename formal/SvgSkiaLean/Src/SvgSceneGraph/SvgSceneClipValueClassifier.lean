import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneClipCompiler.cs — `clip-path` value classification.

  `IsCssWideClipPathValue` matches `none`/`inherit`/`initial`/`unset`; `IsUrlClipPathValue`
  matches a `url(` prefix or a leading `#`. Both classes are disjoint, so a value is never
  treated as both a keyword and a reference.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipValueClassifier

def kwNone : List Char := ['n', 'o', 'n', 'e']
def kwInherit : List Char := ['i', 'n', 'h', 'e', 'r', 'i', 't']
def kwInitial : List Char := ['i', 'n', 'i', 't', 'i', 'a', 'l']
def kwUnset : List Char := ['u', 'n', 's', 'e', 't']

def isCssWide (v : List Char) : Bool :=
  v == kwNone || v == kwInherit || v == kwInitial || v == kwUnset

def isUrl (v : List Char) : Bool := v.take 4 == ['u', 'r', 'l', '('] || v.head? == some '#'

theorem css_wide_not_url (v : List Char) (h : isCssWide v = true) : isUrl v = false := by
  simp only [isCssWide, Bool.or_eq_true, beq_iff_eq] at h
  rcases h with ((rfl | rfl) | rfl) | rfl <;> decide

theorem fragment_reference_is_url (rest : List Char) : isUrl ('#' :: rest) = true := by
  simp [isUrl]

theorem url_function_is_url (rest : List Char) : isUrl (['u', 'r', 'l', '('] ++ rest) = true := by
  simp [isUrl]

theorem none_is_css_wide : isCssWide kwNone = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneClipCompiler"
  [
    ⟨``css_wide_not_url, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.cs", "L222-L234", ["property.clip-path"],
      "CSS-wide clip-path keywords are never classified as references."⟩,
    ⟨``fragment_reference_is_url, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.cs", "L230-L234", ["property.clip-path"],
      "A leading # is a clip-path reference."⟩,
    ⟨``url_function_is_url, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.cs", "L230-L234", ["property.clip-path"],
      "url(...) is a clip-path reference."⟩,
    ⟨``none_is_css_wide, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.cs", "L222-L228", ["property.clip-path"],
      "clip-path:none is a keyword value."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneClipValueClassifier
