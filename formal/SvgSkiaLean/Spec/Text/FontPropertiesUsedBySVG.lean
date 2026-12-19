import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.10 Font selection properties

  * In `font-family`, a family name that is not a CSS identifier (e.g. containing white space
    or starting with a digit) must be quoted; serialisation quotes exactly those names, and
    unquoted names are always identifiers.
  * Conforming viewers need not support the system-font keywords of `font` (caption, icon,
    menu, message-box, small-caption, status-bar); they may use a system font or a generic
    family instead — resolution always yields some font.
-/

namespace SvgSkiaLean.Spec.Text.FontPropertiesUsedBySVG

def identStart (c : Char) : Bool := c.isAlpha || c == '_' || c == '-'
def identChar (c : Char) : Bool := c.isAlphanum || c == '_' || c == '-'

def isIdent : List Char → Bool
  | [] => false
  | c :: cs => identStart c && cs.all identChar

def serializeFamily (name : List Char) : List Char :=
  if isIdent name then name else '"' :: name ++ ['"']

theorem family_quoting (name : List Char) :
    (isIdent name = false → serializeFamily name = '"' :: name ++ ['"']) ∧
    ((serializeFamily name).head? ≠ some '"' → isIdent (serializeFamily name) = true) := by
  constructor
  · intro h; simp [serializeFamily, h]
  · intro h
    unfold serializeFamily at h ⊢
    split
    · assumption
    · rename_i hn; simp [hn] at h

theorem quoting_examples :
    serializeFamily "Times New Roman".toList = "\"Times New Roman\"".toList ∧
    serializeFamily "serif".toList = "serif".toList ∧
    serializeFamily "3D".toList = "\"3D\"".toList := by decide

inductive SystemFont | caption | icon | menu | messageBox | smallCaption | statusBar
  deriving DecidableEq, Repr

inductive Generic | serif | sansSerif | monospace
  deriving DecidableEq, Repr

inductive ResolvedFont | system (k : SystemFont) | generic (g : Generic)
  deriving DecidableEq, Repr

def resolveSystemFont (supported : SystemFont → Bool) (fallback : Generic) (k : SystemFont) :
    ResolvedFont :=
  if supported k then .system k else .generic fallback

theorem system_fonts_optional (fallback : Generic) (k : SystemFont) :
    resolveSystemFont (fun _ => false) fallback k = .generic fallback ∧
    resolveSystemFont (fun _ => true) fallback k = .system k := by
  simp [resolveSystemFont]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:text.html#FontPropertiesUsedBySVG"
  [ ⟨``family_quoting, .spec, "Spec/Text", a, "-", ["text.FontPropertiesUsedBySVG#1", "property.font-family"],
      "Non-identifier family names are quoted; unquoted names are CSS identifiers."⟩,
    ⟨``quoting_examples, .spec, "Spec/Text", a, "-", ["text.FontPropertiesUsedBySVG#1"],
      "Times New Roman and 3D are quoted; serif is not."⟩,
    ⟨``system_fonts_optional, .spec, "Spec/Text", a, "-", ["text.FontPropertiesUsedBySVG#2"],
      "Unsupported system-font keywords fall back to a generic family."⟩ ]

end SvgSkiaLean.Spec.Text.FontPropertiesUsedBySVG
