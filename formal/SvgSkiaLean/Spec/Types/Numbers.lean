import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.2–4.3 — `<integer>`, `<number>`, list syntax, real number precision

  Executable recognisers for the attribute-syntax EBNF of `types.html#BasicDataTypes`:

  ```
  integer ::= [+-]? [0-9]+
  number  ::= integer ([Ee] integer)? | [+-]? [0-9]* "." [0-9]+ ([Ee] integer)?
  list-of-Ts ::= T | T comma-wsp list-of-Ts
  comma-wsp  ::= (wsp+ ","? wsp*) | ("," wsp*)
  ```

  Numbers are decoded to an exact decimal `m × 10^e` (`Dec`) so conformance vectors can be
  replayed without any floating point. Also provides shared `Rat` helper lemmas used across
  the `Spec` tree (`sq_nonneg`).
-/

namespace SvgSkiaLean.Spec.Types.Numbers

/-- `0 ≤ a * a` over `Rat` (core has no `mul_self_nonneg`). -/
theorem sq_nonneg (a : Rat) : 0 ≤ a * a := by
  by_cases h : 0 ≤ a
  · exact Rat.mul_nonneg h h
  · have h' : 0 ≤ -a := by grind
    have := Rat.mul_nonneg h' h'
    grind

/-- Sum of squares is nonnegative. -/
theorem sum_sq_nonneg (a b : Rat) : 0 ≤ a * a + b * b := by
  have := sq_nonneg a; have := sq_nonneg b; grind

/-- `0 ≤ a / b` for `0 ≤ a`, `0 < b`. -/
theorem div_nonneg_rat {a b : Rat} (ha : 0 ≤ a) (hb : 0 < b) : 0 ≤ a / b := by
  rw [Rat.div_def]; exact Rat.mul_nonneg ha (Rat.le_of_lt (Rat.inv_pos.mpr hb))

/-- `0 < a / b` for `0 < a`, `0 < b`. -/
theorem div_pos_rat {a b : Rat} (ha : 0 < a) (hb : 0 < b) : 0 < a / b := by
  rw [Rat.div_def]; exact Rat.mul_pos ha (Rat.inv_pos.mpr hb)

/-- Product of two nonnegative and a nonpositive factor ordering helper:
    `a ≤ b`, `0 ≤ c` gives `a * c ≤ b * c`. -/
theorem mul_le_mul_right_rat {a b c : Rat} (h : a ≤ b) (hc : 0 ≤ c) : a * c ≤ b * c :=
  Rat.mul_le_mul_of_nonneg_right h hc

/-- Non-deprecated `if_pos` for rewriting. -/
theorem ite_pos_of {α : Type} {c : Prop} [Decidable c] (h : c) {a b : α} :
    (if c then a else b) = a := by simp [h]

/-- Non-deprecated `if_neg` for rewriting. -/
theorem ite_neg_of {α : Type} {c : Prop} [Decidable c] (h : ¬c) {a b : α} :
    (if c then a else b) = b := by simp [h]

def isDigit (c : Char) : Bool := '0' ≤ c && c ≤ '9'

/-- Consume a maximal run of ASCII digits; returns the digits and the rest. -/
def scanDigits : List Char → List Char × List Char
  | [] => ([], [])
  | c :: cs => if isDigit c then let (d, r) := scanDigits cs; (c :: d, r) else ([], c :: cs)

/-- Drop an optional leading sign; returns `true` when the sign was `-`. -/
def dropSign : List Char → Bool × List Char
  | '+' :: cs => (false, cs)
  | '-' :: cs => (true, cs)
  | cs => (false, cs)

/-- Body of `integer` after the optional sign: one or more digits and nothing else. -/
def intBody (r : List Char) : Bool := !(scanDigits r).1.isEmpty && (scanDigits r).2.isEmpty

/-- `integer ::= [+-]? [0-9]+`. -/
def isInteger (cs : List Char) : Bool := intBody (dropSign cs).2

/-- Optional exponent tail `([Ee] integer)?`. -/
def expOk : List Char → Bool
  | [] => true
  | e :: r => (e == 'e' || e == 'E') && isInteger r

/-- Body of `number` (attribute syntax) after the optional sign. -/
def numBody (r : List Char) : Bool :=
  match (scanDigits r).2 with
  | '.' :: r2 => !(scanDigits r2).1.isEmpty && expOk (scanDigits r2).2
  | r1 => !(scanDigits r).1.isEmpty && expOk r1

/-- `number` in SVG attribute syntax (scientific notation allowed). -/
def isNumber (cs : List Char) : Bool := numBody (dropSign cs).2

/-- Body of `number` in CSS (style sheet) syntax: no exponent. -/
def cssBody (r : List Char) : Bool :=
  match (scanDigits r).2 with
  | '.' :: r2 => !(scanDigits r2).1.isEmpty && (scanDigits r2).2.isEmpty
  | r1 => !(scanDigits r).1.isEmpty && r1.isEmpty

/-- `number` in CSS syntax. -/
def isCssNumber (cs : List Char) : Bool := cssBody (dropSign cs).2

theorem scan_digits_append (cs : List Char) : (scanDigits cs).1 ++ (scanDigits cs).2 = cs := by
  induction cs with
  | nil => rfl
  | cons c cs ih => simp only [scanDigits]; split <;> simp_all

theorem scan_digits_all (cs : List Char) : ∀ c ∈ (scanDigits cs).1, isDigit c = true := by
  induction cs with
  | nil => simp [scanDigits]
  | cons c cs ih => simp only [scanDigits]; split <;> simp_all

/-- Every `<integer>` is a `<number>` (the first production of `number`). -/
theorem integer_is_number (cs : List Char) (h : isInteger cs = true) : isNumber cs = true := by
  unfold isInteger intBody at h
  unfold isNumber numBody
  cases h2 : (scanDigits (dropSign cs).2).2 with
  | nil => simp_all [expOk]
  | cons c t => simp_all

/-- Every CSS number is an attribute number (attribute syntax only *adds* exponents). -/
theorem css_number_is_number (cs : List Char) (h : isCssNumber cs = true) :
    isNumber cs = true := by
  unfold isCssNumber cssBody at h
  unfold isNumber numBody
  repeat' split <;> simp_all [expOk]

/-- Grammar corner cases: `1.` and `.` are not numbers, `.5`, `-1e5`, `1.5E-3` are;
    scientific notation is rejected by the CSS grammar. -/
theorem number_grammar_examples :
    isNumber "1.".toList = false ∧ isNumber ".".toList = false ∧
    isNumber ".5".toList = true ∧ isNumber "-1e5".toList = true ∧
    isNumber "1.5E-3".toList = true ∧ isNumber "e5".toList = false ∧
    isNumber "+-1".toList = false ∧ isNumber "1e".toList = false ∧
    isCssNumber "1e5".toList = false ∧ isCssNumber "-.25".toList = true ∧
    isInteger "+007".toList = true ∧ isInteger "1.0".toList = false := by decide

/-- Exact decimal `m × 10^e`. -/
structure Dec where
  m : Int
  e : Int
  deriving Repr, DecidableEq

def digitsVal (ds : List Char) : Nat := ds.foldl (fun acc c => acc * 10 + (c.toNat - '0'.toNat)) 0

def parseInt? (cs : List Char) : Option Int :=
  if isInteger cs then
    let (neg, r) := dropSign cs
    let v : Int := digitsVal r
    some (if neg then -v else v)
  else none

/-- Decode an attribute-syntax `<number>` to an exact decimal. -/
def parseNumber? (cs : List Char) : Option Dec :=
  if !isNumber cs then none else
  let (neg, r) := dropSign cs
  let (d1, r1) := scanDigits r
  let (d2, r3) := match r1 with
    | '.' :: r2 => scanDigits r2
    | _ => ([], r1)
  let ex : Int := match r3 with
    | _ :: r => (parseInt? r).getD 0
    | [] => 0
  let mag : Int := digitsVal (d1 ++ d2)
  some ⟨if neg then -mag else mag, ex - d2.length⟩

/-- Exact value of a decoded decimal. -/
def Dec.toRat (d : Dec) : Rat :=
  if 0 ≤ d.e then (d.m : Rat) * ((10 : Rat) ^ d.e.toNat) else (d.m : Rat) / ((10 : Rat) ^ (-d.e).toNat)

theorem parse_number_examples :
    parseNumber? "1.5E-3".toList = some ⟨15, -4⟩ ∧
    parseNumber? "-.25".toList = some ⟨-25, -2⟩ ∧
    parseNumber? "12e2".toList = some ⟨12, 2⟩ ∧
    parseNumber? "1.".toList = none := by decide

/-- Only syntactically valid numbers decode. -/
theorem parse_number_some_iff (cs : List Char) : (parseNumber? cs).isSome = isNumber cs := by
  unfold parseNumber?; cases isNumber cs <;> simp

/-- List-of-T separators (`wsp` plus `,`); form feed is included per the prose. -/
def isListSep (c : Char) : Bool :=
  c == ',' || c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\x0c'

def splitAux : List Char → List Char → List (List Char)
  | [], acc => if acc.isEmpty then [] else [acc.reverse]
  | c :: cs, acc =>
    if isListSep c then (if acc.isEmpty then splitAux cs [] else acc.reverse :: splitAux cs [])
    else splitAux cs (c :: acc)

/-- Tokenise a `<list-of-Ts>` (lenient: accepts `wsp` and/or commas between items). -/
def splitList (cs : List Char) : List (List Char) := splitAux cs []

theorem split_aux_tokens (cs acc : List Char) (hacc : ∀ c ∈ acc, isListSep c = false) :
    ∀ t ∈ splitAux cs acc, t ≠ [] ∧ ∀ c ∈ t, isListSep c = false := by
  induction cs generalizing acc with
  | nil =>
    intro t ht
    simp only [splitAux] at ht
    split at ht
    · simp at ht
    · simp only [List.mem_singleton] at ht; subst ht
      rename_i hne
      refine ⟨by simpa using hne, fun c hc => hacc c (by simpa using hc)⟩
  | cons c cs ih =>
    intro t ht
    simp only [splitAux] at ht
    split at ht
    · split at ht
      · exact ih [] (by simp) t ht
      · rename_i hne
        simp only [List.mem_cons] at ht
        rcases ht with rfl | ht
        · exact ⟨by simpa using hne, fun c hc => hacc c (by simpa using hc)⟩
        · exact ih [] (by simp) t ht
    · rename_i hc
      have hacc' : ∀ x ∈ c :: acc, isListSep x = false := by
        intro x hx
        simp only [List.mem_cons] at hx
        rcases hx with rfl | hx
        · simpa using hc
        · exact hacc x hx
      exact ih (c :: acc) hacc' t ht

/-- Every list item is non-empty and contains no separator character. -/
theorem split_list_tokens (cs : List Char) :
    ∀ t ∈ splitList cs, t ≠ [] ∧ ∀ c ∈ t, isListSep c = false :=
  split_aux_tokens cs [] (by simp)

/-- Comma and white-space separation are interchangeable. -/
theorem split_list_examples :
    splitList "1,2 3".toList = ["1".toList, "2".toList, "3".toList] ∧
    splitList " 10 , -5\n7 ".toList = ["10".toList, "-5".toList, "7".toList] ∧
    splitList "".toList = [] := by decide

/-- The single-precision range `±3.4e+38` required by §4.3 is inside IEEE-754 binary32
    (`(2^24-1)·2^104`), so `float` storage satisfies the minimum range; `<integer>`'s
    minimum range `[-2^31, 2^31-1]` is the 32-bit two's complement range. -/
theorem precision_range_fits_binary32 :
    34 * 10 ^ 37 < (2 ^ 24 - 1) * 2 ^ 104 ∧ (2147483647 : Nat) = 2 ^ 31 - 1 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Types"
  [ ⟨``integer_is_number, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.Chapter", "types.BasicDataTypes", "types.syntax"],
      "Every <integer> is a <number> under the attribute grammar."⟩,
    ⟨``css_number_is_number, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes"],
      "CSS-syntax numbers are a subset of attribute-syntax numbers (exponents only added)."⟩,
    ⟨``number_grammar_examples, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes", "types.syntax"],
      "Number grammar corner cases: '1.' rejected, '.5' and '1.5E-3' accepted, no exponent in CSS."⟩,
    ⟨``parse_number_examples, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes", "types.InterfaceSVGNumber"],
      "Exact decimal decoding of attribute numbers (mantissa, exponent)."⟩,
    ⟨``parse_number_some_iff, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes"],
      "parseNumber? succeeds exactly on grammatical numbers."⟩,
    ⟨``split_list_tokens, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes", "types.syntax"],
      "list-of-Ts tokenisation yields non-empty items free of comma-wsp characters."⟩,
    ⟨``split_list_examples, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes"],
      "Comma and white-space list separators are interchangeable."⟩,
    ⟨``precision_range_fits_binary32, .spec, s, "spec:types.html#Precision", "-",
      ["types.Precision"],
      "The minimum number range ±3.4e38 fits binary32; integer range is 32-bit."⟩,
    ⟨``sum_sq_nonneg, .spec, s, "spec:types.html#Precision", "-", [],
      "Helper: sums of squares are nonnegative over exact rationals."⟩ ]

end SvgSkiaLean.Spec.Types.Numbers
