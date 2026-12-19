import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.cs — quantified laws (codepoints and directions)

  ASCII fast paths, strong directions, explicit controls and codepoint enumeration.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverDepthB

/-- `IsAsciiText` over UTF-16 code units (empty text is ASCII). -/
def isAscii (text : List Nat) : Bool := text.all (· ≤ 0x7F)

theorem is_ascii_iff (text : List Nat) (c : Nat) :
    (isAscii text = true ↔ ∀ u ∈ text, u ≤ 0x7F) ∧ isAscii [] = true ∧
    (0x7F < c → isAscii (c :: text) = false) := by
  refine ⟨by simp [isAscii], rfl, fun h => ?_⟩
  simp [isAscii]; omega

inductive Dir | ltr | rtl
  deriving DecidableEq

/-- `ContainsRightToLeftStrongDirection` with the ASCII shortcut (codepoints as scalars). -/
def containsRtl (strong : Nat → Option Dir) (text : List Nat) : Bool :=
  if isAscii text then false else text.any (fun c => strong c == some .rtl)

/-- The ASCII shortcut never changes the answer as long as no ASCII character is strongly
    right-to-left: the result is whether some codepoint is. -/
theorem contains_rtl_shortcut_sound (strong : Nat → Option Dir) (text : List Nat)
    (hascii : ∀ c, c ≤ 0x7F → strong c ≠ some .rtl) :
    containsRtl strong text = text.any (fun c => strong c == some .rtl) := by
  unfold containsRtl
  split
  · rename_i h
    symm
    simp only [isAscii, List.all_eq_true, decide_eq_true_eq] at h
    simp only [List.any_eq_false, beq_iff_eq]
    intro c hc
    exact hascii c (h c hc)
  · rfl

/-- `IsExplicitBidiControlCodepoint`. -/
def isExplicitControl (explicit : Nat → Bool) (cp : List Nat) : Bool :=
  match cp with
  | c :: _ => explicit c
  | [] => false

theorem is_explicit_control_iff (explicit : Nat → Bool) (cp : List Nat) :
    isExplicitControl explicit cp = true ↔ ∃ c rest, cp = c :: rest ∧ explicit c = true := by
  cases cp <;> simp [isExplicitControl]

/-- `GetStrongDirection(string)`: 1 for LTR, −1 for RTL, 0 otherwise or for empty text. -/
def strongDirection (strong : Nat → Option Dir) (cp : List Nat) : Int :=
  match cp with
  | c :: _ => (match strong c with | some .ltr => 1 | some .rtl => -1 | none => 0)
  | [] => 0

theorem strong_direction_sign (strong : Nat → Option Dir) (cp : List Nat) :
    (strongDirection strong cp = 1 ∨ strongDirection strong cp = -1 ∨ strongDirection strong cp = 0) ∧
    (strongDirection strong cp = -1 ↔ ∃ c rest, cp = c :: rest ∧ strong c = some .rtl) ∧
    (cp = [] → strongDirection strong cp = 0) := by
  cases cp with
  | nil => simp [strongDirection]
  | cons c rest =>
    simp only [strongDirection]
    cases h : strong c with
    | none => simp [h]
    | some d => cases d <;> simp [h]

/-- `CreateCodepoints`: `(scalar, start char index)`; supplementary scalars take two units. -/
def width (s : Nat) : Nat := if s > 0xFFFF then 2 else 1

def createCodepoints : List Nat → Nat → List (Nat × Nat)
  | [], _ => []
  | s :: ss, i => (s, i) :: createCodepoints ss (i + width s)

/-- One entry per scalar, in order, with start indexes that advance by each scalar's UTF-16
    width, so every start lies inside the text. -/
theorem create_codepoints_offsets (ss : List Nat) (i : Nat) :
    (createCodepoints ss i).map (·.1) = ss ∧
    ∀ p ∈ createCodepoints ss i, i ≤ p.2 ∧ p.2 < i + (ss.map width).sum := by
  induction ss generalizing i with
  | nil => simp [createCodepoints]
  | cons s ss ih =>
    obtain ⟨h1, h2⟩ := ih (i + width s)
    refine ⟨by simp [createCodepoints, h1], ?_⟩
    intro p hp
    simp only [createCodepoints, List.mem_cons] at hp
    have hw : 1 ≤ width s := by unfold width; split <;> omega
    rcases hp with rfl | hp
    · simp only [List.map_cons, List.sum_cons]; omega
    · have := h2 p hp; simp only [List.map_cons, List.sum_cons]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.cs"
  [ ⟨``contains_rtl_shortcut_sound, .impl, s, f, "L337-L353", [], "The ASCII shortcut for RTL detection agrees with scanning every codepoint."⟩,
    ⟨``is_ascii_iff, .impl, s, f, "L373-L389", [], "Text is ASCII exactly when every code unit is at most U+007F."⟩,
    ⟨``is_explicit_control_iff, .impl, s, f, "L391-L395", [], "A codepoint is an explicit bidi control when its first scalar has an explicit class."⟩,
    ⟨``strong_direction_sign, .impl, s, f, "L397-L410", [], "Strong directions are 1, -1 or 0, with -1 exactly for RTL codepoints."⟩,
    ⟨``create_codepoints_offsets, .impl, s, f, "L484-L497", [], "Codepoints are listed in order with start indexes advancing by their UTF-16 width."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiResolverDepthB
