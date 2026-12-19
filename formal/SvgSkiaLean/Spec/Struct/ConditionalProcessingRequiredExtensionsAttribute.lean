import SvgSkiaLean.Spec.Struct.Conditional

/-!
  # SVG 1.1 §5.8.4 The `requiredExtensions` attribute: escaping and versioning

  The value is a white-space separated list of IRI references, so white space inside an IRI
  must be escaped (`%20`, …): an escaped IRI is then read back as exactly one list item,
  whereas an unescaped one would be split. Extension IRIs should carry versioning information,
  so that different versions of an extension are different IRIs and the test distinguishes
  them.
-/

namespace SvgSkiaLean.Spec.Struct.ConditionalProcessingRequiredExtensionsAttribute

open SvgSkiaLean.Spec.Struct.Conditional

def isWs (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r'

def hexOf (c : Char) : List Char :=
  if c = ' ' then ['2', '0'] else if c = '\t' then ['0', '9'] else if c = '\n' then ['0', 'A']
  else ['0', 'D']

/-- Percent-escape white space inside an IRI. -/
def escapeWs (cs : List Char) : List Char := cs.flatMap fun c => if isWs c then '%' :: hexOf c else [c]

theorem escape_ws_free (cs : List Char) : ∀ c ∈ escapeWs cs, isWs c = false := by
  intro c hc
  simp only [escapeWs, List.mem_flatMap] at hc
  obtain ⟨x, -, hx⟩ := hc
  split at hx
  · simp only [hexOf] at hx
    split at hx <;> (try split at hx) <;> (try split at hx) <;> simp at hx <;>
      rcases hx with rfl | rfl | rfl <;> decide
  · rename_i hw; simp at hx; subst hx; simpa using hw

theorem tokens_of_ws_free : ∀ (cs acc : List Char), (∀ c ∈ cs, isWs c = false) →
    wsTokens cs acc = if (acc.reverse ++ cs).isEmpty then [] else [acc.reverse ++ cs]
  | [], acc, _ => by simp [wsTokens]
  | c :: cs, acc, h => by
    have hc : isWs c = false := h c (by simp)
    simp only [isWs] at hc
    simp only [wsTokens, hc, Bool.false_eq_true, ite_false]
    rw [tokens_of_ws_free cs (c :: acc) (fun x hx => h x (by simp [hx]))]
    simp

theorem escaped_iri_single_item (iri : List Char) (h : iri ≠ []) :
    wsTokens (escapeWs iri) [] = [escapeWs iri] ∧
    wsTokens "http://ex.org/my ext".toList [] ≠ ["http://ex.org/my ext".toList] := by
  refine ⟨?_, by decide⟩
  rw [tokens_of_ws_free _ [] (escape_ws_free iri)]
  have : escapeWs iri ≠ [] := by
    obtain ⟨c, cs, rfl⟩ := List.exists_cons_of_ne_nil h
    simp only [escapeWs, List.flatMap_cons]
    split <;> simp
  simp [this]

/-- A versioned extension IRI. -/
def versioned (base version : List Char) : List Char := base ++ '/' :: version

/-- A user agent supporting exactly version `v1` of the extension `base`. -/
def supportsOnly (base v1 : List Char) (x : List Char) : Bool := x == versioned base v1

theorem versions_distinguishable (base v1 v2 : List Char) (hv : v1 ≠ v2) :
    versioned base v1 ≠ versioned base v2 ∧ supportsOnly base v1 (versioned base v1) = true ∧
    supportsOnly base v1 (versioned base v2) = false := by
  have hne : versioned base v1 ≠ versioned base v2 := by
    intro h; simp [versioned] at h; exact hv h
  refine ⟨hne, by simp [supportsOnly], ?_⟩
  simp only [supportsOnly, beq_eq_false_iff_ne]; exact Ne.symm hne

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  let a := "spec:struct.html#ConditionalProcessingRequiredExtensionsAttribute"
  [ ⟨``escaped_iri_single_item, .spec, s, a, "-",
      ["struct.ConditionalProcessingRequiredExtensionsAttribute#3", "attribute.requiredExtensions"],
      "Escaped white space keeps an IRI a single list item; unescaped white space splits it."⟩,
    ⟨``escape_ws_free, .spec, s, a, "-", ["struct.ConditionalProcessingRequiredExtensionsAttribute#3"],
      "Escaping removes all white space from an IRI."⟩,
    ⟨``versions_distinguishable, .spec, s, a, "-",
      ["struct.ConditionalProcessingRequiredExtensionsAttribute#4"],
      "Versioned extension IRIs differ per version, so the test tells versions apart."⟩ ]

end SvgSkiaLean.Spec.Struct.ConditionalProcessingRequiredExtensionsAttribute
