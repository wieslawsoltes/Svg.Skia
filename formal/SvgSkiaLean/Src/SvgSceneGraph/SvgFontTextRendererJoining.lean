import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs — Arabic joining types for SVG fonts

  `CodepointInfo.Parse` walks UTF-16 code units, pairing a high surrogate with a following low
  surrogate; `GetJoiningType` classifies each scalar (ZWNJ non-joining; tatweel, U+0883–0885
  and ZWJ join-causing; marks/format transparent; then the dual- and right-joining tables of
  `IsDualJoiningCodepoint`/`IsRightJoiningCodepoint`; otherwise non-joining). The joining types
  drive SVG 1.1 §20.5 `arabic-form` glyph selection.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererJoining

def inRanges (rs : List (Nat × Nat)) (n : Nat) : Bool := rs.any (fun r => decide (r.1 ≤ n ∧ n ≤ r.2))

/-- `IsRightJoiningCodepoint` table. -/
def rightRanges : List (Nat × Nat) :=
  [(0x0622, 0x0625), (0x0627, 0x0627), (0x0629, 0x0629), (0x062F, 0x0632), (0x0648, 0x0648),
   (0x0671, 0x0673), (0x0675, 0x0677), (0x0688, 0x0699), (0x06C0, 0x06C0), (0x06C3, 0x06CB),
   (0x06CD, 0x06CD), (0x06CF, 0x06CF), (0x06D2, 0x06D3), (0x06D5, 0x06D5), (0x06EE, 0x06EF),
   (0x0759, 0x075B), (0x076B, 0x076C), (0x0771, 0x0771), (0x0773, 0x0774), (0x0778, 0x0779),
   (0x0870, 0x0882), (0x088E, 0x088E), (0x08AA, 0x08AC), (0x08AE, 0x08AE), (0x08B1, 0x08B2),
   (0x08B9, 0x08B9)]

/-- `IsDualJoiningCodepoint` table. -/
def dualRanges : List (Nat × Nat) :=
  [(0x0620, 0x0620), (0x0626, 0x0626), (0x0628, 0x0628), (0x062A, 0x062E), (0x0633, 0x063F),
   (0x0641, 0x0647), (0x0649, 0x064A), (0x066E, 0x066F), (0x0678, 0x0687), (0x069A, 0x06BF),
   (0x06C1, 0x06C2), (0x06CC, 0x06CC), (0x06CE, 0x06CE), (0x06D0, 0x06D1), (0x06FA, 0x06FC),
   (0x06FF, 0x06FF), (0x074E, 0x0758), (0x075C, 0x076A), (0x076D, 0x0770), (0x0772, 0x0772),
   (0x0775, 0x0777), (0x077A, 0x077F), (0x0860, 0x0860), (0x0862, 0x0865), (0x0868, 0x0868),
   (0x0886, 0x0886), (0x0889, 0x088D), (0x088F, 0x088F), (0x08A0, 0x08A9), (0x08AF, 0x08B0),
   (0x08B3, 0x08B8), (0x08BA, 0x08C8)]

/-- No code point is both dual- and right-joining (the two tables are disjoint). -/
theorem tables_disjoint : ((List.range 0x0900).filter (fun n => inRanges rightRanges n && inRanges dualRanges n)) = [] := by
  decide +kernel

/-- Every table range is well-formed and the tables stay inside the Arabic-script blocks. -/
theorem tables_well_formed :
    (rightRanges ++ dualRanges).all (fun r => decide (r.1 ≤ r.2 ∧ 0x0600 ≤ r.1 ∧ r.2 < 0x0900)) = true := by
  decide

inductive Joining | nonJoining | joinCausing | transparent | dual | right
  deriving DecidableEq, Repr

/-- `GetJoiningType` (`isMark` = the Unicode category is Mn/Mc/Me/Cf). -/
def joiningType (n : Nat) (isMark : Bool) : Joining :=
  if n = 0x200C then .nonJoining
  else if n = 0x0640 ∨ n = 0x0883 ∨ n = 0x0884 ∨ n = 0x0885 ∨ n = 0x200D then .joinCausing
  else if isMark then .transparent
  else if inRanges dualRanges n then .dual
  else if inRanges rightRanges n then .right
  else .nonJoining

/-- ZWNJ always breaks joining and ZWJ/tatweel always cause it, whatever their category. -/
theorem controls_override_category (m : Bool) :
    joiningType 0x200C m = .nonJoining ∧ joiningType 0x200D m = .joinCausing ∧ joiningType 0x0640 m = .joinCausing := by
  cases m <;> decide

/-- Marks are transparent unless they are one of the explicit controls. -/
theorem marks_transparent (n : Nat) (h1 : n ≠ 0x200C) (h2 : ¬ (n = 0x0640 ∨ n = 0x0883 ∨ n = 0x0884 ∨ n = 0x0885 ∨ n = 0x200D)) :
    joiningType n true = .transparent := by
  simp [joiningType, h1, h2]

/-- Dual-joining letters are classified as dual (the right table is consulted only after). -/
theorem dual_letters (n : Nat) (hd : inRanges dualRanges n = true) (hc : n < 0x0900) :
    joiningType n false = .dual := by
  have h1 : n ≠ 0x200C := by omega
  have h2 : ¬ (n = 0x0640 ∨ n = 0x0883 ∨ n = 0x0884 ∨ n = 0x0885 ∨ n = 0x200D) := by
    intro h; rcases h with rfl | rfl | rfl | rfl | rfl <;> revert hd <;> decide
  simp [joiningType, h1, h2, hd]

/-- UTF-16 code-unit kinds seen by `CodepointInfo.Parse`. -/
inductive Unit16 | high | low | other
  deriving DecidableEq, Repr

/-- `CodepointInfo.Parse`: the char length of each code point (2 for a surrogate pair). -/
def charLengths : List Unit16 → List Nat
  | .high :: .low :: rest => 2 :: charLengths rest
  | _ :: rest => 1 :: charLengths rest
  | [] => []

/-- The parsed code points partition the text: their lengths sum to the text length. -/
theorem char_lengths_partition (l : List Unit16) : (charLengths l).sum = l.length := by
  induction l using charLengths.induct <;> simp_all [charLengths] <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``char_lengths_partition, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs", "L19-L37",
      ["fonts.GlyphSelectionRules"], "CodepointInfo.Parse partitions the text into code points (surrogate pairs kept together)."⟩,
    ⟨``controls_override_category, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs", "L44-L74",
      ["fonts.GlyphSelectionRules"], "GetJoiningType: ZWNJ is non-joining; ZWJ and tatweel are join-causing."⟩,
    ⟨``marks_transparent, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs", "L44-L74",
      ["fonts.GlyphSelectionRules"], "GetJoiningType: combining marks and format characters are transparent."⟩,
    ⟨``tables_disjoint, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs", "L76-L106",
      ["fonts.GlyphSelectionRules"], "The right-joining table is disjoint from the dual-joining table."⟩,
    ⟨``dual_letters, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs", "L108-L144",
      ["fonts.GlyphSelectionRules"], "IsDualJoiningCodepoint letters are classified dual-joining."⟩,
    ⟨``tables_well_formed, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs", "L108-L144",
      [], "Joining tables are well-formed ranges inside U+0600–U+08FF."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererJoining
