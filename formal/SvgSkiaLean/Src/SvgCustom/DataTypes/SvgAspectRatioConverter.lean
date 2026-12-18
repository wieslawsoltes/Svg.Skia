import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/DataTypes/SvgAspectRatioConverter.cs — `TryParseAlign`

  SVG 1.1 §7.8: the `<align>` parameter of `preserveAspectRatio` must be one of `none` and the
  nine `x{Min,Mid,Max}Y{Min,Mid,Max}` keywords. `TryParseAlign` is an exact, case-sensitive
  keyword switch (it replaced `Enum.TryParse`, which also accepted `"3"` or `"xMinYMin,xMaxYMax"`).
-/

namespace SvgSkiaLean.Src.SvgCustom.DataTypes.SvgAspectRatioConverter

inductive Align | none | xMinYMin | xMidYMin | xMaxYMin | xMinYMid | xMidYMid | xMaxYMid
  | xMinYMax | xMidYMax | xMaxYMax
  deriving DecidableEq, Repr

def keywords : List (String × Align) :=
  [("none", .none), ("xMinYMin", .xMinYMin), ("xMidYMin", .xMidYMin), ("xMaxYMin", .xMaxYMin),
   ("xMinYMid", .xMinYMid), ("xMidYMid", .xMidYMid), ("xMaxYMid", .xMaxYMid),
   ("xMinYMax", .xMinYMax), ("xMidYMax", .xMidYMax), ("xMaxYMax", .xMaxYMax)]

/-- `TryParseAlign`. -/
def tryParseAlign (s : String) : Option Align := (keywords.find? (·.1 == s)).map (·.2)

/-- Only the SVG keywords are accepted. -/
theorem accepted_only_keywords (s : String) (a : Align) (h : tryParseAlign s = some a) :
    (s, a) ∈ keywords := by
  unfold tryParseAlign at h
  cases hf : keywords.find? (·.1 == s) with
  | none => simp [hf] at h
  | some p =>
    simp [hf] at h
    have hm := List.mem_of_find?_eq_some hf
    have hp := List.find?_some hf
    simp at hp
    obtain ⟨k, v⟩ := p
    simp at hp h; subst hp; subst h; exact hm

/-- Every keyword is accepted and denotes its alignment (the parse is total on the keywords). -/
theorem keywords_accepted : ∀ p ∈ keywords, tryParseAlign p.1 = some p.2 := by decide

/-- Numeric strings, flag combinations and wrong case are rejected. -/
theorem non_keywords_rejected :
    tryParseAlign "3" = none ∧ tryParseAlign "xMinYMin,xMaxYMax" = none ∧
    tryParseAlign "xminymin" = none ∧ tryParseAlign "" = none := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgAspectRatioConverter"
  let file := "src/Svg.Custom/DataTypes/SvgAspectRatioConverter.cs"
  [ ⟨``accepted_only_keywords, .impl, s, file, "L40-L84", ["coords.PreserveAspectRatioAttribute#4", "attribute.preserveAspectRatio"],
      "TryParseAlign accepts only the ten SVG align keywords."⟩,
    ⟨``keywords_accepted, .impl, s, file, "L68-L84", ["coords.PreserveAspectRatioAttribute#4"],
      "Every SVG align keyword parses to its alignment."⟩,
    ⟨``non_keywords_rejected, .impl, s, file, "L68-L84", ["coords.PreserveAspectRatioAttribute#4"],
      "Numeric, comma-combined and wrongly-cased align values are rejected."⟩ ]

end SvgSkiaLean.Src.SvgCustom.DataTypes.SvgAspectRatioConverter
