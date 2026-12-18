import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs — class lookups and searches

  `GetRunDirection`, the context searches (`FindPreviousStrongOrNumberClass`,
  `FindNextStrongOrNumberClass`, `FindPreviousStrongClass`, `FindPreviousNonRemovedClass`,
  `FindNextNonRemovedClass`: same isolate depth only), `StrongOrNumberClass`,
  `ResolveFirstStrongIsolateDirection` (skips nested isolates, stops at the matching PDI),
  `GetNextEmbeddingLevel`, `ToStrongClass`, `StrongClassFromLevel`, `ReverseByCodepoint`,
  `TryGetPairedBracket`, `GetBidiClass` (explicit table, then the Unicode category), `Clamp` and
  `GetBidiClassFromUnicodeCategory`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiClassLookup

inductive BC where
  | L | R | AL | EN | ES | ET | AN | CS | NSM | BN | B | S | WS | ON
  | LRE | RLE | PDF | LRO | RLO | LRI | RLI | FSI | PDI
  deriving DecidableEq

/-- `GetRunDirection`: odd levels are RTL; even levels are RTL only for class R. -/
def runRtl (level : Nat) (c : BC) : Bool := level % 2 = 1 || c = .R

theorem run_direction_odd (c : BC) : runRtl 1 c = true := by simp [runRtl]

theorem run_direction_even_l : runRtl 2 .L = false := by decide

/-- `StrongOrNumberClass`: numbers act as R for neutrals. -/
def strongOrNumber (c : BC) : Option BC :=
  match c with
  | .L => some .L
  | .R | .AL | .EN | .AN => some .R
  | _ => none

theorem strong_or_number_vectors : strongOrNumber .EN = some .R ∧ strongOrNumber .WS = none := ⟨rfl, rfl⟩

/-- Searches skip other isolate depths. -/
def findPrev (f : BC → Option BC) (depth : Nat) : List (BC × Nat) → Option BC
  | [] => none
  | (c, d) :: rest => if d ≠ depth then findPrev f depth rest else match f c with
    | some x => some x
    | none => findPrev f depth rest

theorem find_prev_skips_isolates : findPrev strongOrNumber 0 [(.R, 1), (.WS, 0), (.L, 0)] = some .L := by decide

theorem find_next_strong_or_number : findPrev strongOrNumber 0 [(.EN, 0)] = some .R := by decide

def strong (c : BC) : Option BC :=
  match c with
  | .L => some .L
  | .R | .AL => some .R
  | _ => none

theorem find_prev_strong_ignores_numbers : findPrev strong 0 [(.EN, 0), (.AL, 0)] = some .R := by decide

def nonRemoved (c : BC) : Option BC := if c = .BN then none else some c

theorem find_prev_non_removed : findPrev nonRemoved 0 [(.BN, 0), (.ES, 0)] = some .ES := by decide

theorem find_next_non_removed_depth : findPrev nonRemoved 1 [(.EN, 0)] = none := by decide

/-- `ResolveFirstStrongIsolateDirection` (`true` = RTL). -/
def fsi : List BC → Nat → Bool → Bool
  | [], _, fallback => fallback
  | c :: cs, depth, fallback =>
    if c = .LRI || c = .RLI || c = .FSI then fsi cs (depth + 1) fallback
    else if c = .PDI then (if depth = 0 then fallback else fsi cs (depth - 1) fallback)
    else if 0 < depth then fsi cs depth fallback
    else if c = .L || c = .LRE || c = .LRO then false
    else if c = .R || c = .AL || c = .RLE || c = .RLO then true
    else fsi cs depth fallback

theorem fsi_vectors : fsi [.RLI, .R, .PDI, .L] 0 true = false ∧ fsi [.WS, .PDI, .R] 0 false = false := by decide

/-- `GetNextEmbeddingLevel`. -/
def nextLevel (level : Nat) (rtl : Bool) : Nat :=
  if rtl then (if (level + 1) % 2 = 0 then level + 2 else level + 1)
  else (if (level + 1) % 2 = 1 then level + 2 else level + 1)

theorem next_level_vectors : nextLevel 0 true = 1 ∧ nextLevel 0 false = 2 ∧ nextLevel 1 true = 3 := by decide

/-- `ToStrongClass` / `StrongClassFromLevel`. -/
def toStrong (rtl : Bool) : BC := if rtl then .R else .L

theorem to_strong_rtl : toStrong true = .R := rfl

def fromLevel (level : Nat) : BC := if level % 2 = 1 then .R else .L

theorem from_level_even : fromLevel 4 = .L ∧ fromLevel 3 = .R := by decide

/-- `ReverseByCodepoint`: reverses code points, not UTF-16 units. -/
def reverseByCodepoint (cps : List String) : String := String.join cps.reverse

theorem reverse_keeps_pairs : reverseByCodepoint ["a", "😀"] = "😀a" := by decide

/-- `TryGetPairedBracket`. -/
def pairedBracket (s : Nat) : Option Nat :=
  match s with
  | 0x28 => some 0x29
  | 0x5B => some 0x5D
  | 0x7B => some 0x7D
  | 0x2329 => some 0x232A
  | _ => none

theorem paired_bracket_vectors : pairedBracket 0x28 = some 0x29 ∧ pairedBracket 0x29 = none := by decide

/-- `GetBidiClass` (explicit table; letters and other scalars fall back to the category). -/
def bidiClass (fallback : BC) (s : Nat) : BC :=
  if s = 0x0A ∨ s = 0x0D ∨ s = 0x85 ∨ s = 0x2029 then .B
  else if s = 0x09 ∨ s = 0x0B ∨ s = 0x1F then .S
  else if s = 0x20 ∨ s = 0xA0 ∨ (0x2000 ≤ s ∧ s ≤ 0x200A) then .WS
  else if s = 0x200E then .L
  else if s = 0x200F then .R
  else if s = 0x2066 then .LRI
  else if s = 0x2069 then .PDI
  else if 0x30 ≤ s ∧ s ≤ 0x39 then .EN
  else if 0x660 ≤ s ∧ s ≤ 0x669 then .AN
  else if s = 0x2B ∨ s = 0x2D then .ES
  else if s = 0x2C ∨ s = 0x2E ∨ s = 0x2F ∨ s = 0x3A then .CS
  else if 0x590 ≤ s ∧ s ≤ 0x5FF then .R
  else if 0x600 ≤ s ∧ s ≤ 0x8FF then .AL
  else fallback

theorem bidi_class_vectors : bidiClass .ON 0x5D0 = .R ∧ bidiClass .ON 0x627 = .AL ∧ bidiClass .ON 0x663 = .AN ∧
    bidiClass .ON 0x35 = .EN ∧ bidiClass .L 0x41 = .L := by decide

/-- `Clamp`. -/
def clamp (v lo hi : Int) : Int := if v < lo then lo else if hi < v then hi else v

theorem clamp_in_range (v lo hi : Int) (h : lo ≤ hi) : lo ≤ clamp v lo hi ∧ clamp v lo hi ≤ hi := by
  unfold clamp; split
  · omega
  · split <;> omega

/-- `GetBidiClassFromUnicodeCategory`. -/
inductive Cat where
  | mark
  | format
  | digit
  | letter
  | other

def fromCategory : Cat → BC
  | .mark => .NSM
  | .format => .BN
  | .digit => .EN
  | .letter => .L
  | .other => .ON

theorem from_category_letter : fromCategory .letter = .L ∧ fromCategory .mark = .NSM := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.Part02.cs"
  let bidi := ["text.RelationshipWithBiDirectionality"]
  [ ⟨``run_direction_odd, .impl, s, f, "L13-L23", bidi, "Odd levels are right-to-left."⟩,
    ⟨``run_direction_even_l, .impl, s, f, "L13-L23", bidi, "Even-level letters are left-to-right."⟩,
    ⟨``find_prev_skips_isolates, .impl, s, f, "L25-L42", bidi, "Searches skip other isolates."⟩,
    ⟨``find_next_strong_or_number, .impl, s, f, "L44-L61", bidi, "Numbers count as right-to-left context."⟩,
    ⟨``strong_or_number_vectors, .impl, s, f, "L63-L72", bidi, "Numbers are R for neutral resolution."⟩,
    ⟨``find_prev_strong_ignores_numbers, .impl, s, f, "L74-L91", bidi, "Strong searches ignore numbers."⟩,
    ⟨``find_prev_non_removed, .impl, s, f, "L93-L107", bidi, "Removed characters are skipped."⟩,
    ⟨``find_next_non_removed_depth, .impl, s, f, "L109-L123", bidi, "Other isolate depths are skipped."⟩,
    ⟨``fsi_vectors, .impl, s, f, "L135-L171", ["property.unicode-bidi"], "FSI takes the first strong outside nested isolates."⟩,
    ⟨``next_level_vectors, .impl, s, f, "L173-L186", bidi, "Embedding levels follow parity."⟩,
    ⟨``to_strong_rtl, .impl, s, f, "L188-L191", ["property.direction"], "rtl overrides to R."⟩,
    ⟨``from_level_even, .impl, s, f, "L193-L196", bidi, "Level parity gives the strong class."⟩,
    ⟨``reverse_keeps_pairs, .impl, s, f, "L214-L225", ["property.unicode-bidi"], "Overrides reverse whole code points."⟩,
    ⟨``paired_bracket_vectors, .impl, s, f, "L227-L367", bidi, "Opening brackets know their pair."⟩,
    ⟨``bidi_class_vectors, .impl, s, f, "L369-L403", bidi, "Bidi classes follow the table."⟩,
    ⟨``clamp_in_range, .impl, s, f, "L405-L413", [], "Clamping stays in range."⟩,
    ⟨``from_category_letter, .impl, s, f, "L415-L432", bidi, "Letters default to L, marks to NSM."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiClassLookup
