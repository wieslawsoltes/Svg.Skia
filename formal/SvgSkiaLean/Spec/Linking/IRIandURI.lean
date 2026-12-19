import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §17.1.1 IRIs and URIs: the XLink escaping procedure

  Earlier SVG versions (following XLink) defined an IRI reference as a URI, or as a character
  sequence that yields one after escaping: every character outside the URI repertoire is
  replaced by `%XX` hexadecimal escapes of its bytes. Escaping only produces URI characters,
  and leaves sequences that are already URIs unchanged.
-/

namespace SvgSkiaLean.Spec.Linking.IRIandURI

/-- URI repertoire (printable ASCII except space, `"`, `<`, `>`, `\`, `^`, backtick, `{`, `|`,
  `}`), on byte values. -/
def uriChar (b : Nat) : Bool :=
  33 ≤ b && b ≤ 126 && !([34, 60, 62, 92, 94, 96, 123, 124, 125].contains b)

def hexDigit (d : Nat) : Nat := if d < 10 then 48 + d else 55 + d

def escapeByte (b : Nat) : List Nat :=
  if uriChar b then [b] else [37, hexDigit (b / 16 % 16), hexDigit (b % 16)]

def escape (bs : List Nat) : List Nat := bs.flatMap escapeByte

theorem hex_digit_uri (d : Nat) (h : d < 16) : uriChar (hexDigit d) = true := by
  have : d < 10 ∨ 10 ≤ d := by omega
  rcases this with h1 | h1
  · simp only [hexDigit, h1, ite_true]
    revert d; decide
  · simp only [hexDigit, show ¬d < 10 by omega, ite_false]
    revert d h1; decide

theorem escape_yields_uri (bs : List Nat) : ∀ b ∈ escape bs, uriChar b = true := by
  intro b hb
  simp only [escape, List.mem_flatMap] at hb
  obtain ⟨x, -, hx⟩ := hb
  unfold escapeByte at hx
  split at hx
  · simp at hx; subst hx; assumption
  · simp at hx
    rcases hx with rfl | rfl | rfl
    · decide
    · exact hex_digit_uri _ (Nat.mod_lt _ (by decide))
    · exact hex_digit_uri _ (Nat.mod_lt _ (by decide))

theorem uri_unchanged (bs : List Nat) (h : ∀ b ∈ bs, uriChar b = true) : escape bs = bs := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
    simp only [escape, List.flatMap_cons] at ih ⊢
    rw [ih (fun x hx => h x (by simp [hx]))]
    simp [escapeByte, h b (by simp)]

theorem escape_example : escape [97, 32, 233] = [97, 37, 50, 48, 37, 69, 57] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:linking.html#IRIandURI"
  [ ⟨``escape_yields_uri, .spec, "Spec/Linking", a, "-", ["linking.IRIandURI#1"],
      "The escaping procedure always yields a URI character sequence."⟩,
    ⟨``uri_unchanged, .spec, "Spec/Linking", a, "-", ["linking.IRIandURI#1"],
      "Character sequences that already are URIs are unchanged by escaping."⟩,
    ⟨``escape_example, .spec, "Spec/Linking", a, "-", ["linking.IRIandURI#1"],
      "Space and non-ASCII bytes become %XX escapes."⟩ ]

end SvgSkiaLean.Spec.Linking.IRIandURI
