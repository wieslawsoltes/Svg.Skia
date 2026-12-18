import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerReferenceBidiCaps

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part44.cs — references, bidi and attribute lookup,
  # general theorems

  `SvgSceneTextCompilerReferenceBidiCaps.lean` models these helpers with worked examples. These
  theorems hold for every input:

  * `IsSameDocumentTextReference`: an absolute URI is never same-document, every `#fragment` is,
    and a same-document reference always contains `#`;
  * `TryGetVisualBidiText`: `unicode-bidi` maps each keyword to its mode and everything else,
    including a missing value, to `normal`;
  * `IsRightToLeftCodepoint` never holds below U+0590 (Latin, Greek, Cyrillic, …);
  * `GetInheritedTextAttribute`: a non-blank cascaded value on the nearest element wins, and a chain
    of blank or missing values yields nothing;
  * `HasNonBaselineShift` holds exactly for a non-blank value other than `baseline`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerReferenceGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerReferenceBidiCaps

/-- An absolute URI is never a same-document reference. -/
theorem same_document_absolute (raw : List Char) : sameDocument true raw = false := by
  simp [sameDocument]

/-- Every `#fragment` is a same-document reference. -/
theorem same_document_fragment (s : List Char) : sameDocument false ('#' :: s) = true := by
  have hi : ('#' :: s).idxOf? '#' = some 0 := by rw [List.idxOf?_cons]; simp
  unfold sameDocument
  rw [hi]
  simp

/-- A same-document reference always contains `#`. -/
theorem same_document_has_hash (a : Bool) (raw : List Char) (h : sameDocument a raw = true) : '#' ∈ raw := by
  unfold sameDocument at h
  split at h
  · rename_i i hi
    exact List.isSome_idxOf?.mp (by rw [hi]; rfl)
  · simp at h

/-- Every `unicode-bidi` value other than the five keywords is `normal`. -/
theorem mode_other (v : Option String)
    (h : v ∉ [some "embed", some "isolate", some "bidi-override", some "isolate-override", some "plaintext"]) :
    mode v = .normal := by
  unfold mode
  split <;> simp_all

/-- Below U+0590 no code point is right-to-left. -/
theorem rtl_below_hebrew (s : Nat) (h : s < 0x0590) : rtlScalar s = false := by
  simp [rtlScalar]; omega

/-- A non-blank cascaded value on the nearest element wins. -/
theorem inherited_nearest_css (c : String) (a : Option String) (rest : List (Option String × Option String))
    (h : c.toList.all Char.isWhitespace = false) : inherited ((some c, a) :: rest) = some c := by
  have h' : ∃ x, x ∈ c.toList ∧ x.isWhitespace = false := by simpa using h
  simp [inherited, Option.filter, h']

/-- A chain of blank or missing values yields nothing. -/
theorem inherited_blank (chain : List (Option String × Option String))
    (h : ∀ e ∈ chain, (∀ s, e.1 = some s → s.toList.all Char.isWhitespace = true) ∧
                      (∀ s, e.2 = some s → s.toList.all Char.isWhitespace = true)) :
    inherited chain = none := by
  unfold inherited
  induction chain with
  | nil => rfl
  | cons e rest ih =>
    have he := h e (by simp)
    have hr := ih (fun x hx => h x (by simp [hx]))
    rw [List.findSome?_cons, hr]
    rcases e with ⟨c, a⟩
    cases c with
    | none =>
      cases a with
      | none => rfl
      | some s => simp [Option.filter, he.2 s rfl]
    | some t =>
      cases a with
      | none => simp [Option.filter, he.1 t rfl]
      | some s => simp [Option.filter, he.1 t rfl, he.2 s rfl]

/-- `HasNonBaselineShift` holds exactly for a non-blank value other than `baseline`. -/
theorem non_baseline_shift_iff (v : Option String) :
    nonBaselineShift v = true ↔ ∃ s, v = some s ∧ s.toList.all Char.isWhitespace = false ∧ s ≠ "baseline" := by
  cases v <;> simp [nonBaselineShift]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part44.cs"
  [ ⟨``same_document_absolute, .impl, s, f, "L47-L67", ["text.TRefElement#1"], "Absolute URIs are never same-document references."⟩,
    ⟨``same_document_fragment, .impl, s, f, "L47-L67", ["text.TRefElement#1"], "Every #fragment is a same-document reference."⟩,
    ⟨``same_document_has_hash, .impl, s, f, "L47-L67", ["text.TRefElement#1"], "Same-document references contain #."⟩,
    ⟨``mode_other, .impl, s, f, "L132-L147", ["property.unicode-bidi"], "Unknown unicode-bidi values are normal."⟩,
    ⟨``rtl_below_hebrew, .impl, s, f, "L283-L294", ["property.direction"], "No code point below U+0590 is right-to-left."⟩,
    ⟨``inherited_nearest_css, .impl, s, f, "L317-L340", ["property.direction"], "The nearest non-blank cascaded value wins."⟩,
    ⟨``inherited_blank, .impl, s, f, "L317-L340", ["property.direction"], "Blank or missing values inherit nothing."⟩,
    ⟨``non_baseline_shift_iff, .impl, s, f, "L497-L502", ["property.baseline-shift"],
      "A baseline shift applies exactly for a non-blank value other than baseline."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerReferenceGeneral
