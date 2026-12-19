import SvgSkiaLean.Src.SvgModel.Services.SvgServicePart02Depth

/-! # src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolverDepth

/-- Quote removal inside `url(...)`. -/
def unquote : List Char → List Char
  | q :: r => if (q = '"' ∨ q = '\'') ∧ r.getLast? = some q then r.dropLast else q :: r
  | [] => []

/-- `UnwrapUrlReference` given whether the trimmed value is `url(...)` and its inner text. -/
def unwrap (isUrl : Bool) (inner value : List Char) : List Char := if isUrl then unquote inner else value

theorem unwrap_quoted (x : List Char) (q : Char) (hq : q = '"' ∨ q = '\'') :
    unwrap true (q :: (x ++ [q])) [] = x := by
  have hl : (x ++ [q]).getLast? = some q := by simp
  simp [unwrap, unquote, hq, hl]

theorem unwrap_plain (inner v : List Char) : unwrap false inner v = v := rfl

/-- `ResolveRelativeUri`: split at the first `#`. -/
def splitFragment (s : List Char) : List Char × List Char := (s.takeWhile (· != '#'), s.dropWhile (· != '#'))

theorem split_fragment_spec (s : List Char) :
    (splitFragment s).1 ++ (splitFragment s).2 = s ∧ '#' ∉ (splitFragment s).1 := by
  refine ⟨List.takeWhile_append_dropWhile, ?_⟩
  simp only [splitFragment]
  induction s with
  | nil => simp
  | cons c r ih =>
    by_cases hc : c = '#'
    · simp [List.takeWhile, hc]
    · have hb : (c != '#') = true := by simp [hc]
      rw [List.takeWhile_cons_of_pos (p := fun x => x != '#') (l := r) hb]
      simp only [List.mem_cons, not_or]
      exact ⟨fun h => hc h.symm, ih⟩

/-- `IsDataUri`. -/
def isDataUri (absolute : Bool) (scheme : String) : Bool := absolute && scheme == "data"

theorem is_data_uri_spec (a : Bool) (s : String) : isDataUri a s = true ↔ a = true ∧ s = "data" := by
  simp [isDataUri]

/-- `IsSameDocumentResource` for relative references. -/
def relativeSameDocument (s : List Char) : Bool :=
  match s with
  | [] => true
  | c :: _ => c = '#'

theorem relative_same_document_spec (s : List Char) :
    relativeSameDocument s = true ↔ s = [] ∨ s.head? = some '#' := by
  cases s <;> simp [relativeSameDocument]

/-- `GetDocumentUri`: the fragment is removed from absolute URIs. -/
structure U where
  absolute : Bool
  base : String
  fragment : Option String
  deriving DecidableEq

def documentUri (u : U) : U := if u.absolute && u.fragment.isSome then { u with fragment := none } else u

theorem document_uri_idempotent (u : U) : documentUri (documentUri u) = documentUri u := by
  obtain ⟨a, b, f⟩ := u
  cases a <;> cases f <;> simp [documentUri]

open SvgSkiaLean.Src.SvgModel.Services.SvgServicePart02Depth in
/-- `IsFileResourceUnderBaseDirectory` shares the separator-terminated prefix rule. -/
theorem external_sibling_not_under (baseDir rest : List Char) (c : Char) (hc : c ≠ '/')
    (hb : baseDir.getLast? ≠ some '/') : under true true baseDir (baseDir ++ c :: rest) = false :=
  sibling_not_under baseDir rest c hc hb

open SvgSkiaLean.Src.SvgModel.Services.SvgServicePart02Depth in
theorem external_path_comparison (sep : Char) : pathComparison sep = .ordinalIgnoreCase ↔ sep = '\\' :=
  path_comparison_spec sep

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgExternalResourceResolver"
  let f := "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs"
  [ ⟨``unwrap_quoted, .impl, s, f, "L184-L205", [], "url(\"x\") and url('x') unwrap to x."⟩,
    ⟨``unwrap_plain, .impl, s, f, "L184-L205", [], "Values that are not url(...) are left as they are."⟩,
    ⟨``split_fragment_spec, .impl, s, f, "L207-L224", [], "Relative references split losslessly at the first '#'."⟩,
    ⟨``is_data_uri_spec, .impl, s, f, "L289-L293", [], "Data URIs are absolute with the data scheme."⟩,
    ⟨``relative_same_document_spec, .impl, s, f, "L295-L310", [], "Empty and '#'-only relative references stay in the same document."⟩,
    ⟨``document_uri_idempotent, .impl, s, f, "L351-L364", [], "Removing the fragment is idempotent."⟩,
    ⟨``external_sibling_not_under, .impl, s, f, "L366-L385", [], "Sibling directories sharing a name prefix are outside the base directory."⟩,
    ⟨``external_path_comparison, .impl, s, f, "L398-L403", [], "Paths compare case-insensitively exactly on backslash platforms."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolverDepth
