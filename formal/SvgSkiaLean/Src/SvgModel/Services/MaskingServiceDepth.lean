import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/MaskingService.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.MaskingServiceDepth

/-- `IsVisible`: ignoring visibility always renders, otherwise the element's own visibility. -/
def isVisible (ignoreVisibility visible : Bool) : Bool := ignoreVisibility || visible

/-- `IsDisplayRendered`: ignoring display always renders, otherwise `display` must not be `none`
    (compared case-insensitively; `folded` is the lower-cased value). -/
def isDisplayRendered (ignoreDisplay : Bool) (folded : String) : Bool := ignoreDisplay || folded != "none"

theorem visibility_and_display (ig v : Bool) (folded : String) :
    (isVisible ig v = true ↔ ig = true ∨ v = true) ∧
    (isDisplayRendered false folded = false ↔ folded = "none") ∧ isDisplayRendered true folded = true := by
  simp [isVisible, isDisplayRendered]

theorem display_ignore_dominates (folded : String) (v : Bool) :
    isDisplayRendered true folded = true ∧ isVisible true v = true := by
  simp [isDisplayRendered, isVisible]

inductive ClipRule | nonZero | evenOdd deriving DecidableEq

/-- `ParseExplicitClipRule` on the trimmed, lower-cased value. -/
def parseClipRule (folded : Option String) : Option ClipRule :=
  match folded with
  | some "nonzero" => some .nonZero
  | some "evenodd" => some .evenOdd
  | _ => none

theorem parse_clip_rule_spec (v : Option String) (r : ClipRule) :
    parseClipRule v = some r ↔ (v = some "nonzero" ∧ r = .nonZero) ∨ (v = some "evenodd" ∧ r = .evenOdd) := by
  unfold parseClipRule
  split <;> simp_all <;> cases r <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/MaskingService"
  let f := "src/Svg.Model/Services/MaskingService.cs"
  [ ⟨``display_ignore_dominates, .impl, s, f, "L18-L21", [], "Ignoring visibility always renders; otherwise the element's visibility decides."⟩,
    ⟨``visibility_and_display, .impl, s, f, "L23-L27", [], "display:none (any case) hides the element unless display is ignored."⟩,
    ⟨``parse_clip_rule_spec, .impl, s, f, "L46-L54", [], "Only nonzero and evenodd are explicit clip rules."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.MaskingServiceDepth
