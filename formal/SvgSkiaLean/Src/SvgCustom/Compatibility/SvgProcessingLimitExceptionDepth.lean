import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgProcessingLimitException.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgProcessingLimitExceptionDepth

inductive Kind | depth | referenceCount | executionStack | unknown deriving DecidableEq

inductive Msg | depthLimit | referenceLimit | stack deriving DecidableEq

/-- `CreateMessage`: each known limit kind has its own message; unknown kinds are rejected. -/
def message : Kind → Except Unit Msg
  | .depth => .ok .depthLimit
  | .referenceCount => .ok .referenceLimit
  | .executionStack => .ok .stack
  | .unknown => .error ()

theorem message_injective (a b : Kind) (m : Msg) (ha : message a = .ok m) (hb : message b = .ok m) : a = b := by
  cases a <;> cases b <;> simp [message] at ha hb <;> first | rfl | (subst ha; simp at hb)

theorem message_unknown : message .unknown = .error () := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgProcessingLimitException"
  let f := "src/Svg.Custom/Compatibility/SvgProcessingLimitException.cs"
  [ ⟨``message_injective, .impl, s, f, "L50-L59", [], "Each limit kind produces a distinct message."⟩,
    ⟨``message_unknown, .impl, s, f, "L50-L59", [], "Unknown limit kinds are rejected."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgProcessingLimitExceptionDepth
