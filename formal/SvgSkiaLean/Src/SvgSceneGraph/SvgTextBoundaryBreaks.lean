import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBoundaryResolver.cs — break opportunities and grapheme clusters

  `TryGetBreakOpportunity` (forced, invisible, whitespace, then soft breaks), both
  `AllowsSoftWrapOpportunity`, `StartsNewGraphemeCluster`, `GetGraphemeClusterStartCharIndexes`,
  `IsGraphemeClusterBoundary`, `IsGraphemeClusterExtender`, `IsCombiningOrJoiningCodepoint`,
  `IsBreakOpportunityWhitespace`, `IsInvisibleBreakOpportunity`, `AllowsClusterEmergencyBreak`,
  `GetCodepointScalar`, `IsTypographicBreakBoundary`, `IsEmergencyBreakSuppressed`,
  `IsHardNoBreakBoundary` and `IsHardNoBreakFormatCodepoint`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryBreaks

/-- `TryGetBreakOpportunity`: the kind of opportunity at a code point. -/
inductive Kind where
  | forced
  | invisible
  | whitespace
  | soft
  deriving DecidableEq

def opportunity (inRange newline invisible clusterAroundInvisible whitespace clusterAfter blocked soft emergency : Bool) : Option Kind :=
  if !inRange then none
  else if newline then some .forced
  else if invisible && clusterAroundInvisible then some .invisible
  else if whitespace then some .whitespace
  else if !clusterAfter || blocked then none
  else if soft || emergency then some .soft
  else none

theorem opportunity_newline (i c w a b s e : Bool) : opportunity true true i c w a b s e = some .forced := rfl

theorem opportunity_out_of_range (n i c w a b s e : Bool) : opportunity false n i c w a b s e = none := rfl

theorem opportunity_inside_bidi (s e : Bool) : opportunity true false false false false true true s e = none := rfl

/-- `AllowsSoftWrapOpportunity(run, …)`: a missing run throws. -/
def runOpportunity (run : Option (List String)) (allows : List String → Bool) : Except String Bool :=
  match run with
  | some r => .ok (allows r)
  | none => .error "ArgumentNullException"

theorem run_opportunity_null (a : List String → Bool) : runOpportunity none a = .error "ArgumentNullException" := rfl

/-- `AllowsSoftWrapOpportunity`: policy order. -/
inductive Policy where
  | anywhere
  | overflowAnywhere
  | breakAll
  | keepAll
  | normal
  deriving DecidableEq

def softWrap (lastIndex typographic hardNoBreak : Bool) (p : Policy) (suppressed prohibited keepAllClass rules : Bool) : Bool :=
  if lastIndex || !typographic || hardNoBreak then false
  else match p with
    | .anywhere => true
    | .overflowAnywhere => !suppressed
    | .breakAll => !suppressed && !prohibited
    | .keepAll => !keepAllClass && rules
    | .normal => rules

theorem soft_wrap_last (t h : Bool) (p : Policy) (a b c d : Bool) : softWrap true t h p a b c d = false := rfl

theorem soft_wrap_glue (p : Policy) (a b c d : Bool) : softWrap false true true p a b c d = false := rfl

theorem soft_wrap_anywhere (a b c d : Bool) : softWrap false true false .anywhere a b c d = true := rfl

/-- `StartsNewGraphemeCluster`. -/
def startsCluster (prevNewline curNewline zwj prepend extender hangul prevRi curRi : Bool) (run : Nat) : Bool :=
  if prevNewline || curNewline then true
  else if zwj || prepend || extender || hangul then false
  else if prevRi && curRi then run % 2 == 0
  else true

theorem starts_cluster_newline (a b c d e f g : Bool) (r : Nat) : startsCluster true a b c d e f g r = true := rfl

theorem starts_cluster_extender (r : Nat) : startsCluster false false false false true false false false r = false := rfl

theorem starts_cluster_third_flag : startsCluster false false false false false false true true 2 = true := rfl

/-- `GetGraphemeClusterStartCharIndexes`: regional indicators pair up (two per flag). -/
def flagStarts : List Bool → Nat → Nat → List Nat
  | [], _, _ => []
  | ri :: rest, i, run =>
    let starts := !ri || run % 2 == 0
    let run' := if ri then (if starts then 1 else run + 1) else 0
    (if starts then [i] else []) ++ flagStarts rest (i + 2) run'

theorem flag_starts_pairs : flagStarts [true, true, true, true] 0 0 = [0, 4] := rfl

theorem cluster_starts_empty : flagStarts [] 0 0 = [] := rfl

/-- `IsGraphemeClusterBoundary`: only adjacent indexes inside the list. -/
def boundaryArgs (before after count : Nat) : Bool := after == before + 1 && after < count

theorem boundary_non_adjacent (c : Nat) : boundaryArgs 0 2 c = false := by simp [boundaryArgs]

/-- `IsGraphemeClusterExtender` / `IsCombiningOrJoiningCodepoint` (marks are inputs). -/
def selector (s : Nat) : Bool := (0xFE00 ≤ s && s ≤ 0xFE0F) || (0xE0100 ≤ s && s ≤ 0xE01EF) || (0x1F3FB ≤ s && s ≤ 0x1F3FF) ||
  (0xE0020 ≤ s && s ≤ 0xE007F)

def extender (mark : Bool) (s : Nat) : Bool := selector s || mark

def combiningOrJoining (mark : Bool) (s : Nat) : Bool := s = 0x200C || s = 0x200D || s = 0x2060 || s = 0xFEFF || selector s || mark

theorem extender_variation_selector : extender false 0xFE0F = true ∧ extender false 0x1F3FB = true := by decide

theorem extender_implies_combining (m : Bool) (s : Nat) (h : extender m s = true) : combiningOrJoining m s = true := by
  simp [extender, combiningOrJoining] at *; rcases h with h | h <;> simp [h]

theorem combining_zwj : combiningOrJoining false 0x200D = true := by decide

/-- `IsBreakOpportunityWhitespace`: no-break spaces are not opportunities. -/
def breakWhitespace (ws bidi adjacentFormat : Bool) (s : Nat) : Bool :=
  ws && !bidi && !adjacentFormat && ![0xA0, 0x2007, 0x202F, 0x2060, 0xFEFF].contains s

theorem nbsp_not_break : breakWhitespace true false false 0xA0 = false := by decide

theorem space_break : breakWhitespace true false false 0x20 = true := by decide

/-- `IsInvisibleBreakOpportunity`: soft hyphen and zero-width space. -/
def invisible (bidi adjacentFormat : Bool) (s : Nat) : Bool := !bidi && !adjacentFormat && (s = 0xAD || s = 0x200B)

theorem invisible_vectors : invisible false false 0x200B = true ∧ invisible true false 0x200B = false := by decide

/-- `AllowsClusterEmergencyBreak`: after an extender, before a non-extender. -/
def emergency (charBreaks curExtender hardFormat nextExtender nextCombining : Bool) : Bool :=
  charBreaks && curExtender && !hardFormat && !nextExtender && !nextCombining

theorem emergency_disabled (a b c d : Bool) : emergency false a b c d = false := rfl

/-- `GetCodepointScalar`: empty code points are -1. -/
def scalarOf (s : List Char) : Int := match s with | c :: _ => c.toNat | [] => -1

theorem scalar_of_empty : scalarOf [] = -1 := rfl

/-- `IsTypographicBreakBoundary`. -/
def typographic (curCombining nextCombining : Bool) : Bool := !curCombining && !nextCombining

theorem typographic_combining (n : Bool) : typographic true n = false := rfl

/-- `IsEmergencyBreakSuppressed` / `IsHardNoBreakBoundary` / `IsHardNoBreakFormatCodepoint`. -/
inductive C where
  | combining
  | zwj
  | glue
  | wordJoiner
  | other
  deriving DecidableEq

def suppressed (a b : C) : Bool := a != .other || b != .other

theorem suppressed_glue : suppressed .glue .other = true := rfl

def hardNoBreak (a b : C) : Bool := a == .glue || a == .wordJoiner || b == .glue || b == .wordJoiner

theorem hard_no_break_combining : hardNoBreak .combining .other = false := rfl

def hardFormat (s : Nat) : Bool := s = 0x200C || s = 0x200D || s = 0x2060 || s = 0xFEFF

theorem hard_format_vector : hardFormat 0x2060 = true ∧ hardFormat 0x20 = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBoundaryResolver"
  let f := "src/Svg.SceneGraph/SvgTextBoundaryResolver.cs"
  let ws := ["text.WhiteSpace"]
  [ ⟨``opportunity_newline, .impl, s, f, "L110-L202", ws, "Newlines are forced breaks."⟩,
    ⟨``opportunity_out_of_range, .impl, s, f, "L110-L202", [], "Indexes outside the text have no break."⟩,
    ⟨``opportunity_inside_bidi, .impl, s, f, "L110-L202", ["property.unicode-bidi"], "No soft breaks inside bidi formatting."⟩,
    ⟨``run_opportunity_null, .impl, s, f, "L204-L221", [], "A missing run throws."⟩,
    ⟨``soft_wrap_last, .impl, s, f, "L223-L308", [], "No break after the last code point."⟩,
    ⟨``soft_wrap_glue, .impl, s, f, "L223-L308", [], "Glue never breaks."⟩,
    ⟨``soft_wrap_anywhere, .impl, s, f, "L223-L308", [], "line-break anywhere breaks everywhere else."⟩,
    ⟨``starts_cluster_newline, .impl, s, f, "L321-L346", ["text.CharactersAndGlyphs"], "Newlines always start a cluster."⟩,
    ⟨``starts_cluster_extender, .impl, s, f, "L321-L346", ["text.CharactersAndGlyphs"], "Extenders continue the cluster."⟩,
    ⟨``starts_cluster_third_flag, .impl, s, f, "L321-L346", ["text.CharactersAndGlyphs"], "A third regional indicator starts a new flag."⟩,
    ⟨``flag_starts_pairs, .impl, s, f, "L348-L379", ["text.CharactersAndGlyphs"], "Regional indicators pair into flags."⟩,
    ⟨``cluster_starts_empty, .impl, s, f, "L348-L379", [], "Empty text has no clusters."⟩,
    ⟨``boundary_non_adjacent, .impl, s, f, "L381-L412", [], "Boundaries are between adjacent code points."⟩,
    ⟨``extender_variation_selector, .impl, s, f, "L414-L425", ["text.CharactersAndGlyphs"], "Variation selectors and skin tones extend clusters."⟩,
    ⟨``extender_implies_combining, .impl, s, f, "L414-L425", [], "Extenders are combining or joining."⟩,
    ⟨``combining_zwj, .impl, s, f, "L427-L440", [], "ZWJ is joining."⟩,
    ⟨``nbsp_not_break, .impl, s, f, "L442-L457", ws, "No-break spaces are not break opportunities."⟩,
    ⟨``space_break, .impl, s, f, "L442-L457", ws, "Spaces are break opportunities."⟩,
    ⟨``invisible_vectors, .impl, s, f, "L459-L475", [], "Zero-width spaces break outside bidi formatting."⟩,
    ⟨``emergency_disabled, .impl, s, f, "L494-L519", [], "Without character breaks there are no emergency breaks."⟩,
    ⟨``scalar_of_empty, .impl, s, f, "L521-L524", [], "Empty code points have scalar -1."⟩,
    ⟨``typographic_combining, .impl, s, f, "L526-L532", [], "Combining marks are not typographic boundaries."⟩,
    ⟨``suppressed_glue, .impl, s, f, "L534-L544", [], "Glue suppresses emergency breaks."⟩,
    ⟨``hard_no_break_combining, .impl, s, f, "L546-L550", [], "Combining marks alone are not hard no-breaks."⟩,
    ⟨``hard_format_vector, .impl, s, f, "L552-L556", [], "Word joiners are hard no-break format characters."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryBreaks
