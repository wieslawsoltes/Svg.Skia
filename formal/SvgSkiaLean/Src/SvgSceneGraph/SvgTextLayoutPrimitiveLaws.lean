import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPrimitives.cs — layout value records.

  Effective sizes clamp at zero; `SvgTextIndexRange.Empty` is `(0, 0)`; and the legacy
  `white-space` keyword maps into the (collapse, wrap, trim) model and back.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPrimitiveLaws

open SvgSkiaLean.Core.Models.Rat

/-- `EffectiveInlineSize` / `EffectiveLineAdvance` = `Math.Max(0f, x)`. -/
def effective (x : Rat) : Rat := rmax 0 x

theorem effective_nonneg (x : Rat) : 0 ≤ effective x := le_rmax_left 0 x

theorem effective_identity_on_nonneg (x : Rat) (h : 0 ≤ x) : effective x = x := by
  unfold effective rmax; split <;> grind

theorem effective_idempotent (x : Rat) : effective (effective x) = effective x :=
  effective_identity_on_nonneg _ (effective_nonneg x)

structure IndexRange where
  start : Int
  length : Int

def IndexRange.empty : IndexRange := ⟨0, 0⟩
def IndexRange.stop (r : IndexRange) : Int := r.start + r.length
def IndexRange.isEmpty (r : IndexRange) : Bool := r.length ≤ 0

theorem empty_range_is_empty : IndexRange.empty.isEmpty = true ∧ IndexRange.empty.stop = 0 := by
  decide

theorem nonempty_range_end_after_start (r : IndexRange) (h : r.isEmpty = false) : r.start < r.stop := by
  simp [IndexRange.isEmpty, IndexRange.stop] at h ⊢; omega

inductive Legacy | normal | pre | noWrap | preWrap | breakSpaces | preLine
  deriving DecidableEq, Repr

inductive Collapse | collapse | preserve | preserveBreaks | breakSpaces | preserveSpaces | discard
  deriving DecidableEq, Repr

inductive Wrap | wrap | noWrap
  deriving DecidableEq, Repr

/-- `SvgTextWhiteSpaceModel`; `trim` is the `[Flags]` value (0 = `None`). -/
structure WsModel where
  collapse : Collapse
  wrap : Wrap
  trim : Nat
  deriving DecidableEq, Repr

def WsModel.normal : WsModel := ⟨.collapse, .wrap, 0⟩

def fromLegacy : Legacy → WsModel
  | .noWrap => { WsModel.normal with wrap := .noWrap }
  | .pre => ⟨.preserve, .noWrap, 0⟩
  | .preWrap => ⟨.preserve, .wrap, 0⟩
  | .preLine => ⟨.preserveBreaks, .wrap, 0⟩
  | .breakSpaces => ⟨.breakSpaces, .wrap, 0⟩
  | .normal => WsModel.normal

def tryGetLegacy (m : WsModel) : Option Legacy :=
  if m.trim ≠ 0 then none
  else match m.collapse, m.wrap with
    | .collapse, w => some (if w = .noWrap then .noWrap else .normal)
    | .preserve, w => some (if w = .noWrap then .pre else .preWrap)
    | .preserveBreaks, .wrap => some .preLine
    | .breakSpaces, .wrap => some .breakSpaces
    | _, _ => none

/-- Every legacy keyword round-trips through the structured model. -/
theorem legacy_round_trip (w : Legacy) : tryGetLegacy (fromLegacy w) = some w := by
  cases w <;> decide

/-- `fromLegacy` is injective: distinct keywords give distinct models. -/
theorem from_legacy_injective (a b : Legacy) (h : fromLegacy a = fromLegacy b) : a = b := by
  have := congrArg tryGetLegacy h
  simpa [legacy_round_trip] using this

/-- Models with any trim flag have no legacy keyword. -/
theorem trimmed_has_no_legacy (m : WsModel) (h : m.trim ≠ 0) : tryGetLegacy m = none := by
  simp [tryGetLegacy, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPrimitives"
  let f := "src/Svg.SceneGraph/SvgTextLayoutPrimitives.cs"
  [
    ⟨``effective_nonneg, .impl, s, f, "L54-L56", ["text.TextLayout"],
      "Effective inline size and line advance are non-negative."⟩,
    ⟨``effective_identity_on_nonneg, .impl, s, f, "L54-L56", ["text.TextLayout"],
      "Effective sizes keep non-negative inputs."⟩,
    ⟨``effective_idempotent, .impl, s, f, "L54-L56", [],
      "Clamping effective sizes is idempotent."⟩,
    ⟨``empty_range_is_empty, .impl, s, f, "L81-L88", [],
      "SvgTextIndexRange.Empty is empty and ends at zero."⟩,
    ⟨``nonempty_range_end_after_start, .impl, s, f, "L81-L88", [],
      "A non-empty index range ends after it starts."⟩,
    ⟨``legacy_round_trip, .impl, s, f, "L189-L245", ["text.WhiteSpace"],
      "Legacy white-space keywords round-trip through the structured model."⟩,
    ⟨``from_legacy_injective, .impl, s, f, "L189-L212", ["text.WhiteSpace"],
      "Distinct white-space keywords map to distinct models."⟩,
    ⟨``trimmed_has_no_legacy, .impl, s, f, "L214-L220", ["text.WhiteSpace"],
      "Trimmed white-space models have no legacy keyword."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPrimitiveLaws
